import 'dart:math';

import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:eye_manager/features/acuity/domain/acuity_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// dpi del teléfono de prueba del repositorio (abertura de 1,19 px en 0,0).
const phoneDpi = 260.11;

/// dpi tan alto que todos los niveles usan 8 orientaciones.
const sharpDpi = 2000.0;

/// Respuesta equivocada pero válida entre las opciones del ensayo.
LandoltOrientation wrong(AcuityPresentation p) =>
    LandoltOrientation.options(p.choices).firstWhere((o) => o != p.orientation);

/// Responde con [decide] hasta terminar. Devuelve el motor.
AcuityEngine run(AcuityEngine e, bool Function(AcuityPresentation p) decide) {
  for (var guard = 0; !e.finished; guard++) {
    expect(guard, lessThan(200), reason: 'la prueba no termina');
    if (e.needsReexplain) e.explained();
    final p = e.current;
    e.answer(decide(p) ? p.orientation : wrong(p));
  }
  return e;
}

/// Respuestas fijas en las líneas, por línea (en centésimas). Los controles
/// y la práctica se aciertan.
AcuityEngine runLines(int start, Map<int, int> hitsPerLine) {
  final e = AcuityEngine.fromLine(
    dpi: sharpDpi,
    startCenti: start,
    random: Random(1),
  );
  final given = <int, int>{};
  return run(e, (p) {
    if (p.kind != AcuityTrialKind.line) return true;
    final k = given[p.levelCenti] = (given[p.levelCenti] ?? 0) + 1;
    return k <= hitsPerLine[p.levelCenti]!;
  });
}

/// Acierta si el nivel es igual o mayor que [threshold]; si no, adivina entre
/// las opciones. [threshold] null = siempre adivina.
bool Function(AcuityPresentation) observer(int? threshold, Random r) =>
    (p) =>
        (threshold != null && p.levelCenti >= threshold) ||
        r.nextInt(p.choices) == 0;

double meanScore(int? threshold, double dpi, {int runs = 500}) {
  final r = Random(42);
  var sum = 0;
  for (var i = 0; i < runs; i++) {
    final e = run(
      AcuityEngine(dpi: dpi, random: Random(i)),
      observer(threshold, r),
    );
    sum += e.score.logMarCenti ?? 110;
  }
  return sum / runs / 100;
}

void main() {
  group('puntuación letra a letra', () {
    test('ejemplo a mano: 0,4 (5/5), 0,3 (4/5), 0,2 (1/5) → 0,30', () {
      final e = runLines(40, {40: 5, 30: 4, 20: 1});
      expect(e.score.logMarCenti, 30);
      expect(
        scoreLines({
          40: [for (var i = 0; i < 5; i++) true],
          30: [true, true, true, true, false],
          20: [true, false, false, false, false],
        }),
        30,
      );
    });

    test('todos los aciertos desde 0,5 → 0,00 con límite de pantalla', () {
      final e = runLines(50, {for (var c = 0; c <= 50; c += 10) c: 5});
      expect(e.score.logMarCenti, 0);
      expect(e.score.screenLimited, isTrue);
      expect(e.score.ciLowCenti, 0);
      expect(e.score.ciHighCenti, 0);
    });

    test('termina en la línea con 4 fallos', () {
      final e = runLines(60, {60: 5, 50: 5, 40: 2, 30: 1});
      expect(e.trials.where((t) => !t.control).map((t) => t.level).toSet(), {
        60,
        50,
        40,
        30,
      });
      // 0,7 − 0,02 × 13.
      expect(e.score.logMarCenti, 70 - 26);
      expect(e.score.screenLimited, isFalse);
    });

    test('primera línea con 3/5 sube una línea y no la repite al bajar', () {
      final e = runLines(40, {40: 3, 50: 4, 30: 1});
      final levels = [
        for (final t in e.trials)
          if (!t.control) t.level,
      ];
      expect(levels, [
        for (final c in [40, 50, 30]) ...List.filled(5, c),
      ]);
      // S = 0,5: 0,6 − 0,02 × 8.
      expect(e.score.logMarCenti, 60 - 16);
    });

    test('sube hasta 1,0 y, si tampoco llega a 4, sigue bajando', () {
      final e = runLines(80, {80: 3, 90: 2, 100: 3, 70: 0});
      expect(e.score.logMarCenti, 110 - 2 * 8);
      expect(e.trials.where((t) => t.level == 70 && !t.control), hasLength(5));
    });

    test('1,0 con 0 aciertos → 1,10', () {
      final e = runLines(100, {100: 0});
      expect(e.score.logMarCenti, 110);
      expect(e.score.ciLowCenti, 110);
      expect(e.score.ciHighCenti, 110);
    });

    test('los controles no cambian N y cuentan sus fallos', () {
      final base = runLines(40, {40: 5, 30: 4, 20: 1});
      for (final failControls in [false, true]) {
        final e = AcuityEngine.fromLine(
          dpi: sharpDpi,
          startCenti: 40,
          random: Random(1),
        );
        final given = <int, int>{};
        run(e, (p) {
          if (p.kind == AcuityTrialKind.control) return !failControls;
          final k = given[p.levelCenti] = (given[p.levelCenti] ?? 0) + 1;
          return k <= {40: 5, 30: 4, 20: 1}[p.levelCenti]!;
        });
        expect(e.score.logMarCenti, base.score.logMarCenti);
        expect(e.score.catchFailed, failControls ? 2 : 0);
        final controls = e.trials.where((t) => t.control).toList();
        expect(controls, hasLength(controlTrials));
        expect(controls.every((t) => t.level == controlCenti), isTrue);
      }
    });

    test('controles en posiciones al azar, también si termina pronto', () {
      final positions = <List<int>>{};
      for (var seed = 0; seed < 30; seed++) {
        final e = AcuityEngine.fromLine(
          dpi: sharpDpi,
          startCenti: 100,
          random: Random(seed),
        );
        // Termina tras una sola línea: los controles quedan al final.
        run(e, (p) => p.kind == AcuityTrialKind.control);
        expect(e.trials.where((t) => t.control), hasLength(2));
        positions.add([
          for (final (i, t) in e.trials.indexed)
            if (t.control) i,
        ]);
      }
      expect(positions.length, greaterThan(3));
    });

    test('intervalo: ancho > 0 salvo líneas todas 5/5 o 0/5', () {
      final mixed = runLines(40, {40: 5, 30: 4, 20: 1});
      expect(
        mixed.score.ciHighCenti! - mixed.score.ciLowCenti!,
        greaterThan(0),
      );
      expect(mixed.score.ciLowCenti, lessThanOrEqualTo(30));
      expect(mixed.score.ciHighCenti, greaterThanOrEqualTo(30));
      // Valores pares: cada optotipo vale 0,02.
      expect(mixed.score.ciLowCenti!.isEven, isTrue);
    });

    test('intervalo reproducible con la misma semilla', () {
      final lines = {
        40: [true, true, true, false, true],
        30: [true, false, true, false, false],
      };
      expect(bootstrapCi(lines, Random(9)), bootstrapCi(lines, Random(9)));
    });
  });

  group('práctica y localización', () {
    test('práctica: 2 a 1,0 sin puntuar', () {
      final e = AcuityEngine(dpi: sharpDpi, random: Random(1));
      for (var i = 0; i < 2; i++) {
        expect(e.current.kind, AcuityTrialKind.practice);
        expect(e.current.levelCenti, 100);
        e.answer(i == 0 ? wrong(e.current) : e.current.orientation);
      }
      expect(e.needsReexplain, isFalse);
      expect(e.current.kind, AcuityTrialKind.locate);
      expect(e.current.levelCenti, 50);
    });

    test('falla la práctica dos veces → peor que 1,0', () {
      final e = AcuityEngine(dpi: sharpDpi, random: Random(1));
      e
        ..answer(null)
        ..answer(null);
      expect(e.needsReexplain, isTrue);
      expect(() => e.answer(null), throwsStateError);
      e.explained();
      e
        ..answer(null)
        ..answer(null);
      expect(e.finished, isTrue);
      expect(e.score.logMarCenti, isNull);
      expect(e.score.ciLowCenti, isNull);
      expect(e.trials.every((t) => t.practice), isTrue);
    });

    test('tras repetir la explicación, un acierto basta', () {
      final e = AcuityEngine(dpi: sharpDpi, random: Random(1));
      e
        ..answer(null)
        ..answer(null)
        ..explained();
      e
        ..answer(null)
        ..answer(e.current.orientation);
      expect(e.current.kind, AcuityTrialKind.locate);
    });

    for (final (name, answers, start) in [
      ('acierta 0,5 0,3 0,1 → S = 0,2', [true, true, true], 20),
      ('acierta 0,5, falla 0,3 → S = 0,6', [true, false], 60),
      ('falla 0,5, acierta 0,7 → S = 0,8', [false, true], 80),
      ('falla 0,5 y 0,7, acierta 0,9 → S = 1,0', [false, false, true], 100),
      ('falla todo → S = 1,0', [false, false, false], 100),
    ]) {
      test('localización: $name', () {
        final e = AcuityEngine(dpi: sharpDpi, random: Random(1));
        e
          ..answer(e.current.orientation)
          ..answer(e.current.orientation);
        final levels = <int>[];
        for (final ok in answers) {
          expect(e.current.kind, AcuityTrialKind.locate);
          levels.add(e.current.levelCenti);
          e.answer(ok ? e.current.orientation : null);
        }
        expect(e.current.kind, isNot(AcuityTrialKind.locate));
        // El primer optotipo de líneas (o un control) ya es de la fase 3.
        final lineLevels = <int>[];
        while (lineLevels.isEmpty) {
          if (e.current.kind == AcuityTrialKind.line) {
            lineLevels.add(e.current.levelCenti);
          } else {
            e.answer(e.current.orientation);
          }
        }
        expect(lineLevels.single, start);
        expect(levels, [
          50,
          if (answers.first) ...[30, 10].take(answers.length - 1),
          if (!answers.first) ...[70, 90].take(answers.length - 1),
        ]);
      });
    }

    test('respuesta fuera de las opciones: error', () {
      final e = AcuityEngine(dpi: phoneDpi, random: Random(1));
      e
        ..answer(e.current.orientation)
        ..answer(e.current.orientation);
      // A 260 dpi, 0,5 ya tiene abertura de más de 3 px: 8 opciones.
      expect(e.current.choices, 8);
      final engine = AcuityEngine.fromLine(
        dpi: phoneDpi,
        startCenti: 0,
        random: Random(1),
        controls: false,
      );
      expect(engine.current.choices, 4);
      expect(
        () => engine.answer(LandoltOrientation.upRight),
        throwsArgumentError,
      );
    });
  });

  group('orientaciones', () {
    test('4 u 8 según la abertura en píxeles físicos', () {
      final e = AcuityEngine(dpi: phoneDpi, random: Random(1));
      // 260 dpi: 0,4 mide 2,99 px → 4; 0,5 mide 3,77 px → 8.
      expect(gapPx(40, phoneDpi), closeTo(2.99, 0.01));
      expect(e.choicesFor(40), 4);
      expect(e.choicesFor(50), 8);
      expect(e.choicesFor(100), 8);
      final sharp = AcuityEngine(dpi: 600, random: Random(1));
      expect(sharp.choicesFor(10), 8);
      expect(sharp.choicesFor(0), 4);
    });

    test('con 4 opciones solo se muestran direcciones principales', () {
      final q = OrientationSequence(Random(5));
      for (var i = 0; i < 200; i++) {
        expect(q.next(4).diagonal, isFalse);
      }
    });

    test('con 8: todas, y nunca tres iguales seguidas', () {
      for (var seed = 0; seed < 20; seed++) {
        final q = OrientationSequence(Random(seed));
        final l = [for (var i = 0; i < 800; i++) q.next(8)];
        for (final o in LandoltOrientation.values) {
          expect(l.where((x) => x == o).length, inInclusiveRange(60, 140));
        }
        for (var i = 2; i < l.length; i++) {
          expect(l[i] == l[i - 1] && l[i] == l[i - 2], isFalse);
        }
      }
    });

    test('cada ensayo guarda sus opciones y la respuesta', () {
      final e = run(
        AcuityEngine(dpi: phoneDpi, random: Random(3)),
        observer(30, Random(1)),
      );
      for (final t in e.trials) {
        expect(t.choices, e.choicesFor(t.level));
        expect(t.correct, t.response == t.stimulus);
      }
    });
  });

  group('respondedores simulados', () {
    test('al azar: la media de 500 corridas queda peor que 0,7', () {
      for (final dpi in [phoneDpi, sharpDpi]) {
        expect(meanScore(null, dpi), greaterThan(0.7));
      }
    });

    // docs/contexto/04 pide 0,32 ± 0,06. A 260 dpi (4 opciones desde 0,4) se
    // cumple. Con 8 opciones en todos los niveles da ≈ 0,386: un observador
    // en escalón con umbral 0,32 falla 0,3 y acierta 0,4, así que para la
    // carta es igual que uno con umbral 0,40. Ver el plan, problema #5.
    test('ideal con umbral 0,32 a 260 dpi: 0,32 ± 0,06', () {
      expect(meanScore(32, phoneDpi), closeTo(0.32, 0.06));
    });

    test('ideal con umbral 0,32 y 8 opciones: sesgo documentado ≈ 0,386', () {
      expect(meanScore(32, sharpDpi), closeTo(0.386, 0.01));
    });

    test('ideal en una línea exacta converge a esa línea', () {
      for (final thr in [0, 20, 50]) {
        expect(meanScore(thr, sharpDpi, runs: 200), closeTo(thr / 100, 0.02));
      }
    });

    test('número de optotipos razonable (≈ 20 a 30)', () {
      final e = run(
        AcuityEngine(dpi: sharpDpi, random: Random(4)),
        observer(30, Random(4)),
      );
      final scored = e.trials.where((t) => !t.practice && !t.control).length;
      expect(scored, inInclusiveRange(15, 35));
      expect(e.scoredAnswered, scored);
    });
  });

  test('reshow: mismo ensayo con otra orientación, sin registrar', () {
    final e = AcuityEngine(dpi: sharpDpi, random: Random(2));
    final seen = {e.current.orientation};
    for (var i = 0; i < 20; i++) {
      final before = e.current;
      e.reshow();
      expect(e.current.levelCenti, before.levelCenti);
      expect(e.current.kind, before.kind);
      seen.add(e.current.orientation);
    }
    expect(seen.length, greaterThan(4));
    expect(e.trials, isEmpty);
  });

  test('responder tras terminar: error', () {
    final e = runLines(100, {100: 0});
    expect(() => e.current, throwsStateError);
    expect(() => e.answer(null), throwsStateError);
  });
}
