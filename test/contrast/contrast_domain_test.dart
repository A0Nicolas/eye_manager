import 'dart:math';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:eye_manager/features/contrast/domain/contrast.dart';
import 'package:flutter_test/flutter_test.dart';

/// Responde la prueba con [respond] hasta terminar.
ContrastTest run(
  ContrastTest t,
  LandoltOrientation? Function(ContrastPresentation c) respond,
) {
  var guard = 0;
  while (!t.finished) {
    if (t.needsReexplain) t.explained();
    t.answer(respond(t.current));
    if (++guard > 500) fail('la prueba no termina');
  }
  return t;
}

/// Observador ideal: acierta si el nivel ≤ [threshold]; si no, adivina.
LandoltOrientation? Function(ContrastPresentation) ideal(
  int threshold,
  Random guess,
) =>
    (c) => c.levelCenti <= threshold
    ? c.orientation
    : LandoltOrientation.cardinal[guess.nextInt(4)];

LandoltOrientation? Function(ContrastPresentation) randomResponder(
  Random guess,
) =>
    (_) => LandoltOrientation.cardinal[guess.nextInt(4)];

LandoltOrientation wrong(LandoltOrientation o) =>
    LandoltOrientation.cardinal.firstWhere((x) => x != o);

void main() {
  group('tamaño', () {
    test('2,85° a 40 cm ≈ 19,9 mm', () {
      expect(contrastDiameterMm, closeTo(19.9, 0.05));
      // 254 dpi = 10 px/mm.
      expect(contrastDiameterPx(254), closeTo(199, 0.5));
      expect(
        contrastDiameterPx(508),
        closeTo(2 * contrastDiameterPx(254), 1e-9),
      );
    });
  });

  group('luminancia sRGB', () {
    test('valores escritos a mano', () {
      expect(relativeLuminance(255, 255, 255), closeTo(1, 1e-12));
      expect(relativeLuminance(0, 0, 0), 0);
      // Escalones de gris de investigacion_contraste.md.
      expect(1 - relativeLuminance(254, 254, 254), closeTo(0.0089, 0.0001));
      expect(1 - relativeLuminance(253, 253, 253), closeTo(0.0177, 0.0001));
      expect(1 - relativeLuminance(251, 251, 251), closeTo(0.0353, 0.0001));
      // Tramo lineal de la curva.
      expect(srgbToLinear(10), closeTo(10 / 255 / 12.92, 1e-12));
    });
  });

  group('contrastStimulus', () {
    test('niveles de la escala: 0,00..1,95 cada 0,15', () {
      expect(contrastLevelsCenti.first, 0);
      expect(contrastLevelsCenti.last, 195);
      expect(contrastLevelsCenti, hasLength(14));
    });

    test('0,00 es la C negra', () {
      final s = contrastStimulus(0);
      expect((s.r, s.g, s.b), (0, 0, 0));
      expect(s.argb, 0xFF000000);
      expect(s.weberReal, 1);
      expect(s.logCsReal, closeTo(0, 1e-12));
    });

    test('logCS real a ≤ 0,05 del nivel hasta el techo, techo ≥ 1,80', () {
      expect(contrastCeilingCenti, greaterThanOrEqualTo(180));
      for (final level in contrastLevelsCenti) {
        if (level > contrastCeilingCenti) break;
        final s = contrastStimulus(level);
        expect(
          (s.logCsReal - level / 100).abs(),
          lessThanOrEqualTo(ContrastProtocol.maxLevelErrorLog),
          reason: 'nivel $level',
        );
        expect(s.representable, isTrue);
        // Casi gris: los canales difieren a lo sumo en un nivel.
        final ch = [s.r, s.g, s.b];
        expect(ch.reduce(max) - ch.reduce(min), lessThanOrEqualTo(1));
        // El Weber registrado es el del color elegido.
        expect(
          s.weberReal,
          closeTo(1 - relativeLuminance(s.r, s.g, s.b), 1e-12),
        );
        expect(s.argb, 0xFF000000 | s.r << 16 | s.g << 8 | s.b);
      }
    });

    test('el bit-stealing mejora a los grises puros en 1,50..1,95', () {
      double grayErr(int level) {
        var best = double.infinity;
        for (var v = 0; v < 255; v++) {
          final w = 1 - relativeLuminance(v, v, v);
          best = min(best, (-log(w) / ln10 - level / 100).abs());
        }
        return best;
      }

      for (final level in [150, 165, 180, 195]) {
        final s = contrastStimulus(level);
        expect(
          (s.logCsReal - level / 100).abs(),
          lessThanOrEqualTo(grayErr(level) + 1e-12),
        );
      }
      // Con grises puros, 1,95 queda a más de 0,05 (254 → 2,05, 253 → 1,75).
      expect(grayErr(195), greaterThan(0.05));
      expect(contrastStimulus(195).representable, isTrue);
    });

    test('contraste decreciente con el nivel', () {
      for (var i = 1; i < contrastLevelsCenti.length; i++) {
        expect(
          contrastStimulus(contrastLevelsCenti[i]).weberReal,
          lessThan(contrastStimulus(contrastLevelsCenti[i - 1]).weberReal),
        );
      }
    });

    test('un nivel fuera de la pantalla no es representable', () {
      // 4,00 pediría un Weber de 0,0001: menos que bajar un nivel de azul.
      expect(contrastStimulus(400).representable, isFalse);
    });
  });

  group('procedimiento', () {
    test('práctica a 0,00 que no puntúa, luego empieza en 0,60', () {
      final t = ContrastTest(random: Random(1));
      for (var i = 0; i < 2; i++) {
        expect(t.current.practice, isTrue);
        expect(t.current.levelCenti, 0);
        t.answer(t.current.orientation);
      }
      expect(t.current.practice, isFalse);
      expect(t.current.levelCenti, 60);
      expect(t.trials.where((x) => x.practice), hasLength(2));
      expect(t.scoredAnswered, 0);
    });

    test('la práctica no puntúa: aciertos de práctica no cuentan en 0,00', () {
      // Acierta la práctica y luego todo "No la veo": baja hasta 0,00 y
      // lo falla, así que el puntaje es null pese a la práctica acertada.
      final t = ContrastTest(random: Random(2));
      run(t, (c) => c.practice ? c.orientation : null);
      expect(t.scoreCenti, isNull);
      final scored = t.trials.where((x) => !x.practice).toList();
      expect(scored.map((x) => x.level).toSet(), {60, 45, 30, 15, 0});
      expect(scored.every((x) => x.response == null && !x.correct), isTrue);
    });

    test('falla la práctica: explicación y una repetición', () {
      final t = ContrastTest(random: Random(3));
      t.answer(wrong(t.current.orientation));
      t.answer(t.current.orientation);
      expect(t.needsReexplain, isTrue);
      expect(() => t.answer(t.current.orientation), throwsStateError);
      t.explained();
      expect(t.current.practice, isTrue);
      t.answer(t.current.orientation);
      t.answer(t.current.orientation);
      expect(t.current.practice, isFalse);
      expect(t.trials.where((x) => x.practice), hasLength(4));
    });

    test('falla la práctica dos veces: termina sin puntaje', () {
      final t = ContrastTest(random: Random(4));
      t.answer(null);
      t.answer(null);
      t.explained();
      t.answer(t.current.orientation);
      t.answer(null);
      expect(t.finished, isTrue);
      expect(t.scoreCenti, isNull);
      expect(t.atCeiling, isFalse);
    });

    test('"No la veo" siempre → null', () {
      final t = run(ContrastTest(random: Random(5)), (_) => null);
      expect(t.scoreCenti, isNull);
      expect(t.trials.every((x) => x.response == null), isTrue);
    });

    test('4 C por nivel; 3 de 4 aprueba; 2 fallos terminan el nivel', () {
      final t = ContrastTest(random: Random(6));
      t.answer(t.current.orientation);
      t.answer(t.current.orientation);
      // 0,60: acierto, fallo, acierto, acierto → aprobado (4 C).
      for (final ok in [true, false, true, true]) {
        expect(t.current.levelCenti, 60);
        t.answer(ok ? t.current.orientation : wrong(t.current.orientation));
      }
      // 0,75: fallo, fallo → termina en 2 C.
      expect(t.current.levelCenti, 75);
      t.answer(null);
      t.answer(wrong(t.current.orientation));
      expect(t.finished, isTrue);
      expect(t.scoreCenti, 60);
      expect(t.trials.where((x) => x.level == 75), hasLength(2));
      expect(t.trials.where((x) => x.level == 60), hasLength(4));
    });

    test('falla 0,60: baja hasta aprobar', () {
      for (final (pass, expected) in [(45, 45), (30, 30), (15, 15), (0, 0)]) {
        final t = run(
          ContrastTest(random: Random(pass)),
          (c) => c.levelCenti <= pass ? c.orientation : null,
        );
        expect(t.scoreCenti, expected);
        expect(t.atCeiling, isFalse);
        expect(t.trials.where((x) => !x.practice).last.level, expected);
      }
    });

    test('aprueba el techo: atCeiling', () {
      final t = run(ContrastTest(random: Random(7)), (c) => c.orientation);
      expect(t.scoreCenti, contrastCeilingCenti);
      expect(t.atCeiling, isTrue);
      final r = t.result(Eye.left, distancePauses: 2, durationMs: 9);
      expect(r.eye, Eye.left);
      expect(r.logCsCenti, contrastCeilingCenti);
      expect(r.ceilingLogCsCenti, contrastCeilingCenti);
      expect(r.atCeiling, isTrue);
      expect(r.distancePauses, 2);
      expect(r.durationMs, 9);
      expect(r.trials, hasLength(t.trials.length));
    });

    test('techo más bajo inyectado: se detiene ahí', () {
      final t = run(
        ContrastTest(random: Random(8), ceilingCenti: 120),
        (c) => c.orientation,
      );
      expect(t.scoreCenti, 120);
      expect(t.atCeiling, isTrue);
      expect(t.trials.map((x) => x.level).reduce(max), 120);
    });

    test('ensayos: nivel en centésimas, orientación y respuesta', () {
      final t = ContrastTest(random: Random(9));
      final o = t.current.orientation;
      t.answer(o, rtMs: 812, afterPause: true);
      final trial = t.trials.single;
      expect(trial.level, 0);
      expect(trial.stimulus, o.name);
      expect(trial.response, o.name);
      expect(trial.correct, isTrue);
      expect(trial.rtMs, 812);
      expect(trial.choices, 4);
      expect(trial.practice, isTrue);
      expect(trial.afterPause, isTrue);
    });

    test('reshow cambia la orientación sin registrar', () {
      final t = ContrastTest(random: Random(10));
      final level = t.current.levelCenti;
      final seen = <LandoltOrientation>{};
      for (var i = 0; i < 20; i++) {
        t.reshow();
        seen.add(t.current.orientation);
      }
      expect(seen.length, greaterThan(1));
      expect(t.current.levelCenti, level);
      expect(t.trials, isEmpty);
    });

    test('solo orientaciones de 4 opciones', () {
      final t = ContrastTest(random: Random(11));
      expect(() => t.answer(LandoltOrientation.upRight), throwsArgumentError);
      for (var i = 0; i < 50; i++) {
        expect(LandoltOrientation.cardinal, contains(t.current.orientation));
        t.reshow();
      }
    });
  });

  group('simulaciones (200 semillas)', () {
    // Umbrales de 0,45 en adelante: por debajo, una C adivinada en 0,60
    // (5,1 %) ya se aparta más de 0,15 (ver informe).
    for (final threshold in [45, 60, 90, 100, 120, 150, 165, 180]) {
      test('observador ideal con umbral $threshold: ±15 en ≥ 95 %', () {
        var ok = 0;
        for (var seed = 0; seed < 200; seed++) {
          final t = run(
            ContrastTest(random: Random(seed)),
            ideal(threshold, Random(seed + 1000)),
          );
          final expected = threshold - threshold % 15;
          if (t.scoreCenti != null && (t.scoreCenti! - expected).abs() <= 15) {
            ok++;
          }
        }
        expect(ok, greaterThanOrEqualTo(190));
      });
    }

    test('respondedor al azar: ≤ 0,15 (o null) en ≥ 95 %', () {
      var ok = 0;
      for (var seed = 0; seed < 200; seed++) {
        final t = run(
          ContrastTest(random: Random(seed)),
          randomResponder(Random(seed + 5000)),
        );
        if ((t.scoreCenti ?? 0) <= 15) ok++;
      }
      expect(ok, greaterThanOrEqualTo(190));
    });
  });
}
