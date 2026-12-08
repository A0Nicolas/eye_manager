import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/interpretation/domain/interpretation.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:flutter_test/flutter_test.dart';

import 'session_fixture.dart';

void main() {
  group('matriz', () {
    // Esperados escritos a mano: duocromática → señal orientativa.
    const duoSigns = {
      DuochromeAnswer.equal: <RefractionSign>{},
      DuochromeAnswer.red: {RefractionSign.duochromeRed},
      DuochromeAnswer.green: {RefractionSign.duochromeGreen},
    };
    // Centésimas de LogMAR: fronteras 0,10/0,12 y 0,30/0,32.
    const statuses = {
      0: AcuityStatus.normal,
      10: AcuityStatus.normal,
      12: AcuityStatus.borderline,
      20: AcuityStatus.borderline,
      30: AcuityStatus.borderline,
      32: AcuityStatus.reduced,
      40: AcuityStatus.reduced,
      100: AcuityStatus.reduced,
      104: AcuityStatus.reduced,
      null: AcuityStatus.reduced,
    };
    for (final eye in Eye.values) {
      for (final MapEntry(key: centi, value: status) in statuses.entries) {
        // Otro ojo igual (sin diferencia) o en 0,0.
        for (final other in {0, centi ?? 100}) {
          for (final MapEntry(key: duo, value: duoSign) in duoSigns.entries) {
            for (final dial in [null, 1, 2, 3, 4, 5, 6]) {
              test('$eye logmar=$centi otro=$other ${duo.name} dial=$dial', () {
                final sg = {
                  ...duoSign,
                  if (dial != null) RefractionSign.dialLine,
                };
                final i = interpret(
                  session(
                    eye: eye,
                    centi: centi,
                    other: other,
                    duo: duo,
                    dial: dial,
                  ),
                );
                final f = i.eyes[eye]!;
                expect(f.acuity, status);
                // Las señales se registran siempre, como dato.
                expect(f.signs, sg);
                expect(f.needsReferral, status == AcuityStatus.reduced);
                expect(f.borderlineNote, status == AcuityStatus.borderline);
                final diff = ((centi ?? 110) - other).abs();
                expect(i.interocularCenti, diff);
                final otherFindings = i.eyes.values.firstWhere(
                  (e) => e.eye != eye,
                );
                final refer =
                    status == AcuityStatus.reduced ||
                    otherFindings.needsReferral ||
                    diff >= Protocol.interocularCenti;
                // Nunca hay "repetir": ni el tramo 0,2–0,3 ni el dial o
                // la duocromática lo piden.
                expect(
                  i.recommendation,
                  refer ? Recommendation.refer : Recommendation.noFindings,
                );
                // El dial y la duocromática no cambian la recomendación.
                final plain = interpret(
                  session(eye: eye, centi: centi, other: other),
                );
                expect(i.recommendation, plain.recommendation);
                expect(i.valid, isTrue);
                expect(otherFindings.signs, isEmpty);
              });
            }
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
      session(centi: 40, correct: 15),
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
      const CalibrationResult(distanceCm: 40, lux: 300, brightness: 0.98),
      [InvalidReason.brightness],
    ),
    (
      const CalibrationResult(),
      [InvalidReason.distance, InvalidReason.brightness],
    ),
  ]) {
    test('no válida: $reasons ${c.distanceCm} ${c.lux}', () {
      final i = interpret(session(calibration: c));
      expect(i.invalidReasons, reasons);
      expect(i.headline, 'Resultado no válido');
      expect(i.recommendation, Recommendation.repeat);
      // Los hallazgos se conservan, pero no cambian el titular.
      final refer = interpret(session(calibration: c, centi: 50));
      expect(refer.eyes[Eye.right]!.needsReferral, isTrue);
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
      s.contrast.clear();
      s.calibration = null;
      s.color = null;
    },
    'calibración': (s) => s.calibration = null,
    'color': (s) => s.color = null,
    for (final e in Eye.values) ...{
      'agudeza $e': (s) => s.acuity.remove(e),
      'contraste $e': (s) => s.contrast.remove(e),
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

  test('reducida sin refracción: deriva sin señales', () {
    final s = session(centi: 50)..refraction.remove(Eye.right);
    final i = interpret(s);
    expect(i.eyes[Eye.right]!.signs, isEmpty);
    expect(i.recommendation, Recommendation.refer);
  });

  test('refracción sin agudeza: señal como dato, sin derivar', () {
    final s = session(dial: 3, duo: DuochromeAnswer.red)
      ..acuity.remove(Eye.right);
    final f = interpret(s).eyes[Eye.right]!;
    expect(f.acuity, AcuityStatus.notMeasured);
    expect(f.needsReferral, isFalse);
    expect(f.signs, {RefractionSign.duochromeRed, RefractionSign.dialLine});
  });

  test('respuestas inconsistentes: sin señal ni efecto', () {
    for (final centi in [0, 30, 40]) {
      final base = session(centi: centi);
      final s = session(centi: centi)
        ..refraction[Eye.right] = refractionResult(
          Eye.right,
          dialMeridians: const [30, 90, 150],
          duochromeAnswers: const [
            DuochromeAnswer.red,
            DuochromeAnswer.red,
            DuochromeAnswer.green,
            DuochromeAnswer.equal,
          ],
        );
      final i = interpret(s);
      expect(i.eyes[Eye.right]!.signs, isEmpty);
      expect(i.recommendation, interpret(base).recommendation);
    }
  });

  test('faceLost y pausas son advertencias, no invalidan', () {
    final i = interpret(session(faceLost: true, pauses: 2));
    expect(i.valid, isTrue);
    expect(i.warnings, hasLength(2));
    expect(i.warnings, everyElement(startsWith('Ojo derecho')));
    expect(i.recommendation, Recommendation.noFindings);
    expect(interpret(session()).warnings, isEmpty);
  });

  test('el CVS-Q nunca cambia la recomendación', () {
    for (final centi in [0, 30, 40]) {
      for (final dark in [false, true]) {
        final cal = dark
            ? const CalibrationResult(distanceCm: 40, lux: 5, brightness: 1)
            : const CalibrationResult(distanceCm: 40, lux: 300, brightness: 1);
        final base = interpret(session(centi: centi, calibration: cal));
        for (final symptoms in [0, 3, 16]) {
          final i = interpret(
            session(centi: centi, calibration: cal, symptoms: symptoms),
          );
          expect(i.recommendation, base.recommendation);
          expect(i.valid, base.valid);
          expect(i.reliability, base.reliability);
        }
      }
    }
  });

  test('sin cuestionario: incompleta en sesiones nuevas', () {
    final s = session()..questionnaire = null;
    expect(s.complete, isFalse);
    expect(interpret(s).invalidReasons, contains(InvalidReason.incomplete));
  });

  test('limitaciones', () {
    // La sesión de prueba tiene refracción antigua, contraste y luz medida.
    expect(interpret(session()).limitations, hasLength(11));
    // Una señal orientativa no añade ni quita limitaciones.
    expect(interpret(session(dial: 2)).limitations, hasLength(11));
    final text = interpret(session()).limitations.join(' ');
    expect(text, contains('la distancia y la luz solo se comprueban al'));
    expect(text, contains('pero no se mide'));
    expect(text, contains('puede favorecer las líneas horizontales'));
    expect(text, contains('traducción propia de los ítems'));
    expect(text, contains('no cambian la recomendación'));
    expect(text, contains('Pelli-Robson'));
    final noDemo = interpret(
      session(dial: 2, calibration: const CalibrationResult()),
    );
    // Sin luz medida: texto de la luz no medida en lugar del de la luz.
    expect(noDemo.limitations, hasLength(12));
    expect(
      noDemo.limitations.join(' '),
      contains('La luz del lugar no se mide'),
    );
    expect(noDemo.showsClassification, isFalse);
  });

  test('limitaciones de una sesión de la fase 3: sin dial ni anillos', () {
    final s = session(
      calibration: const CalibrationResult(distanceCm: 40, brightness: 1),
    );
    s.refraction.clear();
    final text = interpret(s).limitations.join(' ');
    expect(text, isNot(contains('dial')));
    expect(text, isNot(contains('anillos')));
    expect(text, contains('La luz del lugar no se mide'));
    expect(text, contains('la distancia solo se comprueba al empezar'));
  });

  for (final (cs, status, refer) in [
    (null, ContrastStatus.noScore, false),
    (0, ContrastStatus.reduced, true),
    (135, ContrastStatus.reduced, true),
    (150, ContrastStatus.doubtful, false),
    (164, ContrastStatus.doubtful, false),
    (165, ContrastStatus.normal, false),
    (195, ContrastStatus.normal, false),
  ]) {
    test('contraste $cs → $status', () {
      final s = session();
      s.contrast[Eye.left] = ContrastResult(
        eye: Eye.left,
        logCsCenti: cs,
        ceilingLogCsCenti: 195,
      );
      final i = interpret(s);
      expect(i.eyes[Eye.left]!.contrast, status);
      expect(i.eyes[Eye.left]!.needsReferral, refer);
      expect(
        i.recommendation,
        refer
            ? Recommendation.refer
            : status == ContrastStatus.noScore
            ? Recommendation.repeat
            : Recommendation.noFindings,
      );
    });
  }

  test('0,2–0,3 en ambos ojos: sin hallazgos con nota (RACGP)', () {
    for (final t in [12, 20, 30]) {
      final i = interpret(session(centi: t, other: t));
      expect(i.eyes[Eye.right]!.acuity, AcuityStatus.borderline);
      expect(i.eyes[Eye.right]!.borderlineNote, isTrue);
      expect(i.interocularCenti, 0);
      expect(i.recommendation, Recommendation.noFindings);
    }
  });

  test('aceptación T0: 0,3 con dial marcado no deriva', () {
    for (final duo in DuochromeAnswer.values) {
      final i = interpret(session(centi: 30, other: 30, dial: 2, duo: duo));
      expect(i.eyes[Eye.right]!.needsReferral, isFalse);
      expect(i.recommendation, Recommendation.noFindings);
    }
  });

  test('frontera 0,3 / 0,4', () {
    expect(
      interpret(session(centi: 30, other: 30)).recommendation,
      Recommendation.noFindings,
    );
    expect(
      interpret(session(centi: 40, other: 40)).recommendation,
      Recommendation.refer,
    );
  });

  test('agudeza normal con señales: sin hallazgos', () {
    for (final duo in DuochromeAnswer.values) {
      for (final dial in [null, 1, 6]) {
        expect(
          interpret(session(duo: duo, dial: dial)).recommendation,
          Recommendation.noFindings,
        );
      }
    }
  });

  test('0,3 y 0,0: deriva por la diferencia entre ojos, no por agudeza', () {
    final i = interpret(session(centi: 30, other: 0));
    expect(i.eyes.values.any((e) => e.needsReferral), isFalse);
    expect(i.interocularReferral, isTrue);
    expect(i.recommendation, Recommendation.refer);
  });

  test('diferencia entre ojos de 0,2 deriva aunque ambos sean normales', () {
    expect(
      interpret(session(centi: 10, other: 0)).recommendation,
      Recommendation.noFindings,
    );
    final i = interpret(session(centi: 20, other: 0));
    expect(i.interocularReferral, isTrue);
    expect(i.recommendation, Recommendation.refer);
  });

  test('diferencia entre ojos: 0,18 no deriva, 0,20 sí', () {
    final near = interpret(session(centi: 18, other: 0));
    expect(near.interocularCenti, 18);
    expect(near.recommendation, Recommendation.noFindings);
    expect(interpret(session(centi: 0, other: 20)).interocularReferral, isTrue);
  });

  test('peor que 1,0 cuenta como 1,1 en la diferencia', () {
    expect(interpret(session(centi: null, other: 100)).interocularCenti, 10);
    expect(interpret(session(centi: null, other: 0)).interocularCenti, 110);
  });

  group('confiabilidad', () {
    for (final (name, s, points, level) in [
      ('limpia', session(), 0, Reliability.high),
      ('rostro perdido', session(faceLost: true), 1, Reliability.high),
      (
        'rostro + 2 pausas',
        session(faceLost: true, pauses: 2),
        2,
        Reliability.medium,
      ),
      (
        '3 pausas + rostro',
        session(faceLost: true, pauses: 3),
        3,
        Reliability.medium,
      ),
      (
        '3 pausas + rostro + 6 sin respuesta',
        session(faceLost: true, pauses: 3, timeouts: 6),
        5,
        Reliability.low,
      ),
    ]) {
      test(name, () {
        expect(reliabilityPoints(s), points);
        expect(reliabilityOf(s), level);
        expect(interpret(s).reliability, level);
      });
    }

    test('baja convierte sin señales en repetir, pero no oculta derivar', () {
      final low = session(faceLost: true, pauses: 3, timeouts: 6);
      expect(interpret(low).recommendation, Recommendation.repeat);
      expect(interpret(low).warnings.last, startsWith('Confiabilidad baja'));
      final refer = session(faceLost: true, pauses: 3, timeouts: 6, centi: 50);
      expect(interpret(refer).recommendation, Recommendation.refer);
    });
  });

  // Luz desactivada: evaluación en aula (decisión 07/12/2026).
  for (final lux in [null, 5.0, 149.9, 450.1]) {
    test('la luz ya no invalida: $lux lx', () {
      final i = interpret(
        session(
          calibration: CalibrationResult(
            distanceCm: 40,
            lux: lux,
            brightness: 1,
          ),
        ),
      );
      expect(i.invalidReasons, isEmpty);
    });
  }
}
