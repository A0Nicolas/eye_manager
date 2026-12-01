import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/interpretation/domain/interpretation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_fixture.dart';

void main() {
  group('matriz', () {
    // Esperados escritos a mano: duocromática → sospecha.
    const duoSigns = {
      DuochromeAnswer.equal: <Suspicion>{},
      DuochromeAnswer.red: {Suspicion.myopia},
      DuochromeAnswer.green: {Suspicion.hyperopia},
    };
    const reduced = {0: false, 1: false, 2: true, 10: true, null: true};
    for (final eye in Eye.values) {
      for (final MapEntry(key: tenths, value: isReduced) in reduced.entries) {
        for (final MapEntry(key: duo, value: duoSign) in duoSigns.entries) {
          for (final dial in [null, 1, 2, 3, 4, 5, 6]) {
            test('$eye logmar=$tenths ${duo.name} dial=$dial', () {
              final sg = {...duoSign, if (dial != null) Suspicion.astigmatism};
              final i = interpret(
                session(eye: eye, tenths: tenths, duo: duo, dial: dial),
              );
              final f = i.eyes[eye]!;
              expect(
                f.acuity,
                isReduced ? AcuityStatus.reduced : AcuityStatus.normal,
              );
              expect(f.suspicions, isReduced ? sg : isEmpty);
              expect(f.causeUndetermined, isReduced && sg.isEmpty);
              expect(f.isolated, !isReduced && sg.isNotEmpty);
              expect(
                i.recommendation,
                isReduced
                    ? Recommendation.refer
                    : sg.isEmpty
                    ? Recommendation.noFindings
                    : Recommendation.repeat,
              );
              expect(i.valid, isTrue);
              final other = i.eyes.values.firstWhere((e) => e.eye != eye);
              expect(other.needsReferral || other.isolated, isFalse);
            });
          }
        }
      }
    }
  });

  for (final (n, outcome, rec) in [
    (0, ColorOutcome.redGreenSuspect, Recommendation.refer),
    (13, ColorOutcome.redGreenSuspect, Recommendation.refer),
    (14, ColorOutcome.repeat, Recommendation.repeat),
    (16, ColorOutcome.repeat, Recommendation.repeat),
    (17, ColorOutcome.normal, Recommendation.noFindings),
    (21, ColorOutcome.normal, Recommendation.noFindings),
  ]) {
    for (final type in [null, ...ColorType.values]) {
      test('color $n tipo $type', () {
        final i = interpret(session(correct: n, type: type));
        expect(i.color!.outcome, outcome);
        expect(i.recommendation, rec);
        expect(
          i.color!.type,
          outcome == ColorOutcome.redGreenSuspect
              ? type ?? ColorType.undetermined
              : null,
        );
      });
    }
  }

  test('precedencia derivar > repetir', () {
    for (final s in [
      session(tenths: 2, correct: 15),
      session(dial: 3, correct: 13),
    ]) {
      expect(interpret(s).recommendation, Recommendation.refer);
    }
  });

  for (final (c, reasons) in [
    (
      const CalibrationResult(
        distanceCm: 40,
        lux: 300,
        brightness: 1,
        demo: true,
      ),
      [InvalidReason.demo],
    ),
    (
      const CalibrationResult(distanceCm: 34.9, lux: 300, brightness: 1),
      [InvalidReason.distance],
    ),
    (
      const CalibrationResult(distanceCm: 45.1, lux: 300, brightness: 1),
      [InvalidReason.distance],
    ),
    (
      const CalibrationResult(distanceCm: 40, lux: 149.9, brightness: 1),
      [InvalidReason.light],
    ),
    (
      const CalibrationResult(distanceCm: 40, lux: 450.1, brightness: 1),
      [InvalidReason.light],
    ),
    (
      const CalibrationResult(distanceCm: 40, lux: 300, brightness: 0.98),
      [InvalidReason.brightness],
    ),
    (
      const CalibrationResult(),
      [InvalidReason.distance, InvalidReason.light, InvalidReason.brightness],
    ),
  ]) {
    test('no válida: $reasons ${c.distanceCm} ${c.lux}', () {
      final i = interpret(session(calibration: c));
      expect(i.invalidReasons, reasons);
      expect(i.headline, 'Resultado no válido');
      expect(i.recommendation, Recommendation.repeat);
      // Los hallazgos se conservan, pero no cambian el titular.
      final refer = interpret(session(calibration: c, tenths: 5));
      expect(refer.eyes[Eye.right]!.causeUndetermined, isTrue);
      expect(refer.headline, 'Resultado no válido');
    });
  }

  for (final cm in [35.0, 45.0]) {
    for (final lux in [150.0, 450.0]) {
      test('límites incluidos $cm cm $lux lx', () {
        final c = CalibrationResult(distanceCm: cm, lux: lux, brightness: 0.99);
        expect(interpret(session(calibration: c)).valid, isTrue);
      });
    }
  }

  final removals = <String, void Function(SessionResult)>{
    'todo': (s) {
      s.acuity.clear();
      s.refraction.clear();
      s.calibration = null;
      s.color = null;
    },
    'calibración': (s) => s.calibration = null,
    'color': (s) => s.color = null,
    for (final e in Eye.values) ...{
      'agudeza $e': (s) => s.acuity.remove(e),
      'refracción $e': (s) => s.refraction.remove(e),
    },
  };
  for (final MapEntry(:key, :value) in removals.entries) {
    test('incompleta sin $key', () {
      final s = session();
      value(s);
      final i = interpret(s);
      expect(i.invalidReasons, [InvalidReason.incomplete]);
      expect(i.recommendation, Recommendation.repeat);
      expect(i.headline, 'Resultado no válido');
      expect(s.valid, isFalse);
    });
  }

  test('reducida sin refracción: no se afirma causa no determinada', () {
    final s = session(tenths: 5)..refraction.remove(Eye.right);
    final i = interpret(s);
    expect(i.eyes[Eye.right]!.causeUndetermined, isFalse);
    expect(i.eyes[Eye.right]!.suspicions, isEmpty);
    expect(i.recommendation, Recommendation.refer);
  });

  test('refracción sin agudeza no genera sospecha', () {
    final s = session(dial: 3, duo: DuochromeAnswer.red)
      ..acuity.remove(Eye.right);
    final f = interpret(s).eyes[Eye.right]!;
    expect(f.acuity, AcuityStatus.notMeasured);
    expect(f.suspicions, isEmpty);
    expect(f.isolated, isFalse);
  });

  test('faceLost y pausas son advertencias, no invalidan', () {
    final i = interpret(session(faceLost: true, pauses: 2));
    expect(i.valid, isTrue);
    expect(i.warnings, hasLength(2));
    expect(i.warnings, everyElement(startsWith('Ojo derecho')));
    expect(i.recommendation, Recommendation.noFindings);
    expect(interpret(session()).warnings, isEmpty);
  });

  test('limitaciones', () {
    expect(interpret(session()).limitations, hasLength(6));
    expect(interpret(session(dial: 2)).limitations, hasLength(7));
    final text = interpret(session()).limitations.join(' ');
    expect(text, contains('la distancia y la luz solo se comprueban al'));
    expect(text, contains('pero no se mide'));
    expect(text, contains('puede favorecer las líneas horizontales'));
    final noDemo = interpret(
      session(dial: 2, calibration: const CalibrationResult()),
    );
    expect(noDemo.limitations, hasLength(6));
    expect(noDemo.showsClassification, isFalse);
  });
}
