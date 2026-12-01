import 'dart:async';
import 'dart:typed_data';

import 'package:eye_manager/core/distance.dart';
import 'package:eye_manager/features/calibration/data/camera_distance_monitor.dart';
import 'package:eye_manager/features/calibration/data/frame.dart';
import 'package:eye_manager/features/calibration/domain/distance_estimator.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';

class _Rig {
  _Rig(this.tester, {FakeDevice? device}) : device = device ?? FakeDevice() {
    monitor = CameraDistanceMonitor(
      device: this.device,
      source: () => _Source(this),
      detector: () => _Detector(this),
      clock: () => now,
    );
  }
  final WidgetTester tester;
  final FakeDevice device;
  late final CameraDistanceMonitor monitor;
  Duration now = Duration.zero;

  int opens = 0, opened = 0, closes = 0, detectorsMade = 0, detectorsClosed = 0;
  int maxOpen = 0;
  Object? openError;
  Completer<void>? openGate;
  void Function(CameraFrame)? onFrame;
  void Function()? onError;

  int detections = 0, parallel = 0, maxParallel = 0;
  bool closedWhileDetecting = false;
  Completer<void>? detectGate;
  Object? detectError;
  FaceSample? face = faceAt(40);

  static FaceSample faceAt(double cm, {double yaw = 0}) => FaceSample(
    eyeDistancePx: 2.76 / 3.65 * 1280 * 6.3 / cm,
    longSidePx: 1280,
    yaw: yaw,
    pitch: 0,
    roll: 0,
  );

  Future<void> wait(int ms) async {
    now += Duration(milliseconds: ms);
    await tester.pump(Duration(milliseconds: ms));
  }

  Future<void> frames(int n, {int ms = 160}) async {
    for (var i = 0; i < n; i++) {
      onFrame?.call(
        CameraFrame(
          bytes: Uint8List(0),
          width: 1280,
          height: 720,
          bytesPerRow: 1280,
          rotation: 270,
        ),
      );
      await wait(ms);
    }
  }

  Future<void> lifecycle(AppLifecycleState s) async {
    monitor.didChangeAppLifecycleState(s);
    await wait(1);
  }

  /// Cierra al final y comprueba que nada quedó abierto.
  Future<void> finish() async {
    monitor.dispose();
    await wait(1);
    await wait(2500);
    expect(opened, 0, reason: 'cámara abierta');
    expect(detectorsClosed, detectorsMade, reason: 'detector abierto');
    expect(maxOpen, lessThanOrEqualTo(1));
    expect(maxParallel, lessThanOrEqualTo(1));
  }
}

class _Source implements FrameSource {
  _Source(this.rig);
  final _Rig rig;
  bool isOpen = false;

  @override
  Future<void> open({
    required void Function(CameraFrame) onFrame,
    required void Function() onError,
  }) async {
    rig.opens++;
    await rig.openGate?.future;
    if (rig.openError != null) throw rig.openError!;
    isOpen = true;
    rig.opened++;
    if (rig.opened > rig.maxOpen) rig.maxOpen = rig.opened;
    rig.onFrame = onFrame;
    rig.onError = onError;
  }

  @override
  Future<void> close() async {
    rig.closes++;
    if (isOpen) rig.opened--;
    isOpen = false;
  }
}

class _Detector implements EyeDetector {
  _Detector(this.rig) {
    rig.detectorsMade++;
  }
  final _Rig rig;

  @override
  Future<FaceSample?> detect(CameraFrame f) async {
    rig.detections++;
    rig.parallel++;
    if (rig.parallel > rig.maxParallel) rig.maxParallel = rig.parallel;
    try {
      await rig.detectGate?.future;
      if (rig.detectError != null) throw rig.detectError!;
      return rig.face;
    } finally {
      rig.parallel--;
    }
  }

  @override
  Future<void> close() async {
    if (rig.parallel > 0) rig.closedWhileDetecting = true;
    rig.detectorsClosed++;
  }
}

void main() {
  late _Rig rig;

  void rigTest(
    String name,
    Future<void> Function() body, {
    FakeDevice Function()? device,
  }) => testWidgets(name, (tester) async {
    rig = _Rig(tester, device: device?.call());
    await body();
    await rig.finish();
  });

  Future<void> start() async {
    rig.monitor.start().ignore();
    await rig.wait(1);
  }

  DistanceStatus status() => rig.monitor.status;

  rigTest('mide y clasifica', () async {
    await start();
    expect(status(), DistanceStatus.starting);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
    expect(rig.monitor.distanceCm, 40);
    expect(rig.monitor.eyes, isNotNull);
    for (final (cm, s) in [
      (34.9, DistanceStatus.tooClose),
      (35.0, DistanceStatus.ok),
      (45.0, DistanceStatus.ok),
      (45.1, DistanceStatus.tooFar),
    ]) {
      rig.face = _Rig.faceAt(cm);
      await rig.frames(5);
      expect(status(), s, reason: '$cm');
      expect(rig.monitor.distanceCm, cm);
    }
  });

  rigTest('limita la frecuencia y no procesa en paralelo', () async {
    await start();
    // 30 fotogramas en 1 s.
    await rig.frames(30, ms: 33);
    expect(rig.detections, inInclusiveRange(5, 8));
    rig.detectGate = Completer();
    final before = rig.detections;
    await rig.frames(10);
    expect(rig.detections, before + 1);
    rig.detectGate!.complete();
    rig.detectGate = null;
    await rig.wait(1);
    await rig.frames(1);
    expect(rig.detections, before + 2);
  });

  rigTest('rostro girado: sin medida y se recupera', () async {
    await start();
    await rig.frames(5);
    rig.face = _Rig.faceAt(40, yaw: 30);
    await rig.frames(1);
    expect(status(), DistanceStatus.faceTurned);
    expect(rig.monitor.distanceCm, isNull);
    expect(rig.monitor.eyes, isNull);
    rig.face = _Rig.faceAt(40);
    await rig.frames(1);
    expect(status(), DistanceStatus.faceTurned);
    await rig.frames(2);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('pérdida: un fallo suelto no borra; después caduca', () async {
    await start();
    await rig.frames(5);
    rig.face = null;
    await rig.frames(2);
    expect(status(), DistanceStatus.ok);
    await rig.frames(7);
    expect(status(), DistanceStatus.noFace);
    expect(rig.monitor.distanceCm, isNull);
    expect(rig.monitor.eyes, isNull);
  });

  rigTest('sin rostro desde el inicio', () async {
    rig.face = null;
    await start();
    await rig.frames(1);
    expect(status(), DistanceStatus.noFace);
  });

  rigTest('caduca también si dejan de llegar fotogramas', () async {
    await start();
    await rig.frames(5);
    await rig.wait(1300);
    expect(status(), DistanceStatus.noFace);
    expect(rig.monitor.distanceCm, isNull);
    await rig.wait(5000);
    expect(status(), DistanceStatus.error);
    // Reintentar reabre la cámara.
    await start();
    expect(rig.opens, 2);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('errores repetidos del detector y recuperación', () async {
    await start();
    rig.detectError = StateError('mlkit');
    await rig.frames(5);
    expect(status(), DistanceStatus.error);
    rig.detectError = null;
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('error de la cámara en marcha', () async {
    await start();
    await rig.frames(3);
    rig.onError!();
    expect(status(), DistanceStatus.error);
    expect(rig.monitor.distanceCm, isNull);
  });

  rigTest('start y stop idempotentes', () async {
    for (var i = 0; i < 3; i++) {
      rig.monitor.start().ignore();
    }
    await rig.wait(1);
    await start();
    expect(rig.opens, 1);
    await rig.frames(3);
    rig.monitor.stop().ignore();
    rig.monitor.stop().ignore();
    await rig.wait(1);
    expect(rig.opened, 0);
    expect(rig.closes, 1);
    expect(status(), DistanceStatus.starting);
    expect(rig.monitor.distanceCm, isNull);
  });

  rigTest('stop justo después de start no abre la cámara', () async {
    rig.monitor.start().ignore();
    rig.monitor.stop().ignore();
    await rig.wait(1);
    expect(rig.opens, 0);
  });

  rigTest('stop mientras abre: cierra al terminar', () async {
    rig.openGate = Completer();
    await start();
    rig.monitor.stop().ignore();
    await rig.wait(1);
    rig.openGate!.complete();
    await rig.wait(1);
    expect(rig.opened, 0);
    expect(status(), DistanceStatus.starting);
  });

  rigTest('stop y start seguidos dejan una sola cámara', () async {
    await start();
    rig.monitor.stop().ignore();
    await Future<void>.value();
    rig.monitor.start().ignore();
    await rig.wait(1);
    expect(rig.opened, 1);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('dispose mientras abre', () async {
    rig.openGate = Completer();
    await start();
    rig.monitor.dispose();
    rig.openGate!.complete();
    await rig.wait(1);
    expect(rig.opened, 0);
  });

  rigTest('cierra esperando a la detección en curso', () async {
    await start();
    rig.detectGate = Completer();
    await rig.frames(1);
    rig.monitor.stop().ignore();
    await rig.wait(1);
    expect(rig.detectorsClosed, 0);
    rig.detectGate!.complete();
    await rig.wait(1);
    expect(rig.detectorsClosed, 1);
    expect(rig.closedWhileDetecting, isFalse);
    expect(status(), DistanceStatus.starting);
  });

  rigTest('segundo plano cierra; al volver reabre', () async {
    await start();
    await rig.frames(3);
    await rig.lifecycle(AppLifecycleState.inactive);
    expect(rig.opened, 1);
    await rig.lifecycle(AppLifecycleState.hidden);
    expect(rig.opened, 0);
    expect(rig.monitor.distanceCm, isNull);
    await rig.lifecycle(AppLifecycleState.paused);
    await rig.lifecycle(AppLifecycleState.resumed);
    expect(rig.opened, 1);
    expect(status(), DistanceStatus.starting);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('detenido, volver a la app no abre la cámara', () async {
    await start();
    rig.monitor.stop().ignore();
    await rig.wait(1);
    await rig.lifecycle(AppLifecycleState.paused);
    await rig.lifecycle(AppLifecycleState.resumed);
    expect(rig.opens, 1);
  });

  rigTest('segundo plano y vuelta mientras abre', () async {
    rig.openGate = Completer();
    await start();
    await rig.lifecycle(AppLifecycleState.paused);
    await rig.lifecycle(AppLifecycleState.resumed);
    rig.openGate!.complete();
    rig.openGate = null;
    await rig.wait(1);
    expect(rig.opened, 1);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('permiso negado: no insiste y reintenta al volver', () async {
    rig.openError = const CameraPermissionDenied();
    await start();
    expect(status(), DistanceStatus.noPermission);
    // Cierre del propio diálogo de permiso.
    await rig.lifecycle(AppLifecycleState.inactive);
    await rig.lifecycle(AppLifecycleState.resumed);
    expect(rig.opens, 1);
    // Ida y vuelta a los ajustes.
    await rig.lifecycle(AppLifecycleState.paused);
    expect(status(), DistanceStatus.noPermission);
    rig.openError = null;
    await rig.lifecycle(AppLifecycleState.resumed);
    expect(rig.opens, 2);
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('permiso negado: start lo vuelve a pedir', () async {
    rig.openError = const CameraPermissionDenied();
    await start();
    await start();
    expect(rig.opens, 2);
    expect(status(), DistanceStatus.noPermission);
  });

  rigTest('fallo al abrir: error sin bucle y reintento', () async {
    rig.openError = StateError('ocupada');
    await start();
    expect(status(), DistanceStatus.error);
    expect(rig.opens, 1);
    rig.openError = null;
    await start();
    await rig.frames(3);
    expect(status(), DistanceStatus.ok);
  });

  rigTest('usa el ratio guardado', () async {
    rig.device.ratio = 2.76 / 3.65 * 1.1;
    await start();
    await rig.frames(3);
    expect(rig.monitor.distanceCm, closeTo(44, 0.01));
  });

  for (final ratio in [9.0, 1.21, 2.76 / 3.65 * 0.79]) {
    rigTest('un ratio guardado absurdo se ignora: $ratio', () async {
      rig.device.ratio = ratio;
      await start();
      await rig.frames(3);
      expect(rig.monitor.distanceCm, 40);
      expect(rig.monitor.rulerAdjusted, isFalse);
    });
  }

  rigTest('avisa del ajuste activo al abrir, sin esperar un rostro', () async {
    rig.device.ratio = 0.8;
    final seen = <bool>[];
    rig.monitor.addListener(() => seen.add(rig.monitor.rulerAdjusted));
    await start();
    expect(seen.last, isTrue);
  });

  rigTest('una óptica ilegible no invalida el ajuste', () async {
    rig.device.ratio = 1.2;
    await start();
    expect(rig.monitor.rulerAdjusted, isTrue);
  }, device: () => FakeDevice(optics: null));

  rigTest('guardar y restablecer el ajuste', () async {
    await start();
    await rig.frames(5);
    const factory = 2.76 / 3.65;
    expect(rig.monitor.rulerAdjusted, isFalse);
    expect(rig.monitor.acceptsFocalRatio(1.21), isFalse);
    expect(await rig.monitor.saveFocalRatio(1.21), isFalse);
    expect(rig.device.ratio, isNull);
    expect(await rig.monitor.saveFocalRatio(factory * 1.1), isTrue);
    expect(rig.monitor.rulerAdjusted, isTrue);
    expect(rig.monitor.distanceCm, closeTo(44, 0.01));
    expect(await rig.monitor.saveFocalRatio(7), isFalse);
    rig.device.saveThrows = true;
    expect(await rig.monitor.saveFocalRatio(factory), isFalse);
    expect(await rig.monitor.resetFocalRatio(), isFalse);
    expect(rig.monitor.distanceCm, closeTo(44, 0.01));
    rig.device.saveThrows = false;
    expect(await rig.monitor.resetFocalRatio(), isTrue);
    expect(rig.device.ratio, isNull);
    expect(rig.monitor.rulerAdjusted, isFalse);
    expect(rig.monitor.distanceCm, 40);
  });

  rigTest(
    'sin óptica ni ajuste: pide la regla y se arregla con ella',
    () async {
      await start();
      await rig.frames(5);
      expect(status(), DistanceStatus.error);
      expect(rig.monitor.needsCalibration, isTrue);
      expect(rig.monitor.distanceCm, isNull);
      final e = rig.monitor.eyes!;
      expect(e.stable, isTrue);
      await rig.monitor.saveFocalRatio(
        DistanceEstimator.ratioFromRuler(
          eyeDistancePx: e.eyeDistancePx,
          longSidePx: e.longSidePx,
        )!,
      );
      expect(status(), DistanceStatus.ok);
      expect(rig.monitor.distanceCm, 40);
    },
    device: () => FakeDevice(optics: null),
  );
}
