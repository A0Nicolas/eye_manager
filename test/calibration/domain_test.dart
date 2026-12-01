import 'dart:typed_data';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/calibration/data/frame.dart';
import 'package:eye_manager/features/calibration/domain/distance_estimator.dart';
import 'package:eye_manager/features/calibration/domain/lux_filter.dart';
import 'package:flutter_test/flutter_test.dart';

const _ratio = 2.76 / 3.65;

FaceSample _px(
  double px, {
  double? yaw = 0,
  double? pitch = 0,
  double? roll = 0,
  double side = 1280,
}) => FaceSample(
  eyeDistancePx: px,
  longSidePx: side,
  yaw: yaw,
  pitch: pitch,
  roll: roll,
);

double _pxAt(double cm) => _ratio * 1280 * 6.3 / cm;

DistanceEstimator _filled(List<double> px, {double? ratio = _ratio}) {
  final e = DistanceEstimator(focalRatio: ratio);
  for (final (i, p) in px.indexed) {
    e.add(_px(p), Duration(milliseconds: 150 * i));
  }
  return e;
}

CameraFrame _frame(List<int> bytes, int stride) => CameraFrame(
  bytes: Uint8List.fromList(bytes),
  width: 4,
  height: 2,
  bytesPerRow: stride,
  rotation: 270,
);

void main() {
  group('distancia', () {
    test('óptica del teléfono: valor calculado a mano', () {
      // 0,75616 × 1280 × 6,3 / 152,44 ≈ 40,00 cm
      expect(_filled([152.44, 152.44, 152.44]).distanceCm, closeTo(40, 0.01));
    });

    for (final (cm, ok) in [
      (34.9, false),
      (35.0, true),
      (40.0, true),
      (45.0, true),
      (45.1, false),
    ]) {
      test('$cm cm ${ok ? 'cumple' : 'no cumple'}', () {
        final got = _filled(List.filled(5, _pxAt(cm))).distanceCm!;
        expect(got, cm);
        expect(Protocol.distanceOk(got), ok);
      });
    }

    test('mediana: ignora un valor aislado y exige 3 muestras', () {
      final p = _pxAt(40);
      expect(_filled([p, p]).distanceCm, isNull);
      expect(_filled([p, p, 20]).distanceCm, 40);
      expect(_filled([p, 600, p, 20, p]).distanceCm, 40);
    });

    test('ventana corta: los valores viejos salen', () {
      final e = _filled([
        ...List.filled(5, _pxAt(40)),
        ...List.filled(3, _pxAt(50)),
      ]);
      expect(e.distanceCm, 50);
    });

    test('caducan por tiempo', () {
      final e = _filled(List.filled(5, _pxAt(40)));
      e.add(_px(_pxAt(40)), const Duration(seconds: 10));
      expect(e.distanceCm, isNull);
    });

    test('cambio de resolución reinicia', () {
      final e = _filled(List.filled(5, _pxAt(40)));
      e.add(_px(80, side: 640), const Duration(milliseconds: 800));
      expect(e.eyes, isNull);
    });

    for (final (name, s) in [
      ('yaw', _px(150, yaw: 12.1)),
      ('yaw negativo', _px(150, yaw: -12.1)),
      ('pitch', _px(150, pitch: 25.1)),
      ('roll', _px(150, roll: -20.1)),
      ('yaw desconocido', _px(150, yaw: null)),
    ]) {
      test('rostro girado: $name', () {
        final e = _filled(List.filled(5, 150));
        expect(
          e.add(s, const Duration(milliseconds: 800)),
          SampleVerdict.turned,
        );
        expect(e.distanceCm, isNull);
      });
    }

    test('en el límite de giro se acepta', () {
      expect(
        DistanceEstimator().add(
          _px(150, yaw: 12, pitch: -25, roll: 20),
          Duration.zero,
        ),
        SampleVerdict.accepted,
      );
    });

    test('muestras inválidas', () {
      for (final p in [0.0, -1.0, double.nan, double.infinity, 1280.0]) {
        expect(
          DistanceEstimator().add(_px(p), Duration.zero),
          SampleVerdict.invalid,
        );
      }
    });

    test('sin ratio no hay distancia, pero sí píxeles', () {
      final e = _filled(List.filled(5, 150), ratio: null);
      expect(e.distanceCm, isNull);
      expect(e.eyes!.eyeDistancePx, 150);
    });
  });

  group('ajuste con regla', () {
    test('ratio = px×40/(6,3×lado) y deja la distancia en 40', () {
      final r = DistanceEstimator.ratioFromRuler(
        eyeDistancePx: 160,
        longSidePx: 1280,
      )!;
      expect(r, closeTo(160 * 40 / (6.3 * 1280), 1e-12));
      expect(_filled(List.filled(3, 160), ratio: r).distanceCm, 40);
    });

    test('rechaza absurdos', () {
      for (final (px, side) in [
        (0.0, 1280.0),
        (-5.0, 1280.0),
        (20.0, 1280.0),
        (500.0, 1280.0),
        (150.0, 0.0),
        (double.nan, 1280.0),
        (150.0, double.infinity),
      ]) {
        expect(
          DistanceEstimator.ratioFromRuler(eyeDistancePx: px, longSidePx: side),
          isNull,
          reason: '$px/$side',
        );
      }
      for (final r in [0.0, -1.0, 0.39, 1.61, double.nan, double.infinity]) {
        expect(DistanceEstimator(focalRatio: r).focalRatio, isNull);
      }
    });

    test('con óptica conocida, como máximo ±20 %', () {
      for (final (f, ok) in [
        (0.79, false),
        (0.8, true),
        (1.0, true),
        (1.2, true),
        (1.21, false),
      ]) {
        expect(
          DistanceEstimator.acceptableRatio(_ratio * f, optics: _ratio),
          ok,
          reason: '$f',
        );
      }
      // A 25 cm en vez de 40 el ratio sería 1,21.
      final wrong = DistanceEstimator.ratioFromRuler(
        eyeDistancePx: _pxAt(25),
        longSidePx: 1280,
      );
      expect(wrong, closeTo(1.21, 0.01));
      expect(DistanceEstimator.acceptableRatio(wrong, optics: _ratio), isFalse);
      // Sin óptica, o con una absurda, solo cuenta el rango general.
      expect(DistanceEstimator.acceptableRatio(1.2), isTrue);
      expect(DistanceEstimator.acceptableRatio(1.2, optics: 9), isTrue);
      expect(DistanceEstimator.acceptableRatio(null, optics: _ratio), isFalse);
    });

    test('estable: ventana llena y poca dispersión', () {
      expect(_filled([150, 150, 150, 150]).eyes!.stable, isFalse);
      expect(_filled([150, 151, 149, 150, 152]).eyes!.stable, isTrue);
      expect(_filled([150, 170, 149, 150, 152]).eyes!.stable, isFalse);
    });
  });

  group('luz', () {
    for (final (lx, ok) in [
      (149.0, false),
      (150.0, true),
      (450.0, true),
      (451.0, false),
    ]) {
      test('$lx lx ${ok ? 'cumple' : 'no cumple'}', () {
        final f = LuxFilter();
        for (var i = 0; i < 5; i++) {
          f.add(lx);
        }
        expect(f.lux, lx);
        expect(Protocol.luxOk(f.lux!), ok);
      });
    }

    test('mediana, mínimo de muestras y valores inválidos', () {
      final f = LuxFilter()
        ..add(300)
        ..add(double.nan)
        ..add(-1);
      expect(f.lux, isNull);
      f
        ..add(5000)
        ..add(310);
      expect(f.lux, 310);
      f
        ..clear()
        ..add(300);
      expect(f.lux, isNull);
    });
  });

  group('NV21', () {
    final tight = List.generate(12, (i) => i);
    test('contiguo, con sobrante y con relleno por fila', () {
      expect(packNv21(_frame(tight, 4)), tight);
      expect(packNv21(_frame([...tight, 0, 0, 0], 4)), tight);
      final padded = [
        for (var r = 0; r < 3; r++) ...[
          ...tight.sublist(r * 4, r * 4 + 4),
          99,
          99,
        ],
      ];
      expect(packNv21(_frame(padded, 6)), tight);
      expect(packNv21(_frame(padded.sublist(0, 16), 6)), tight);
    });

    test('incompleto', () {
      expect(
        () => packNv21(_frame(tight.sublist(1), 4)),
        throwsFormatException,
      );
      expect(() => packNv21(_frame(tight, 6)), throwsFormatException);
    });
  });
}
