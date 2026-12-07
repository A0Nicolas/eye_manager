import 'dart:math';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';
import 'package:flutter_test/flutter_test.dart';

const r = DuochromeAnswer.red, g = DuochromeAnswer.green;
const e = DuochromeAnswer.equal;

void main() {
  group('tamaños físicos', () {
    test('arcmin y mm a 40 cm', () {
      // 1 arcmin ≈ 0,116 mm a 40 cm (investigación, equivalencias).
      expect(arcminToMm(1), closeTo(0.1164, 1e-4));
      expect(arcminToMm(dialLineArcmin), closeTo(0.291, 1e-3));
      expect(mmToArcmin(arcminToMm(7.3)), closeTo(7.3, 1e-9));
      expect(mmToPx(25.4, 300), 300);
    });

    test('grosor de línea del dial en píxeles enteros', () {
      // Samsung SM A075M, unos 262 dpi: 0,29 mm ≈ 3 px.
      for (final (dpi, px) in [
        (100.0, 1),
        (160.0, 2),
        (262.0, 3),
        (300.0, 3),
        (420.0, 5),
        (560.0, 6),
      ]) {
        expect(dialLineWidthPx(dpi), px, reason: '$dpi');
        // El redondeo deja el grosor entre 2 y 3 arcmin desde 260 dpi.
        if (dpi >= 260) {
          expect(drawnDialLineArcmin(dpi), inInclusiveRange(2.0, 3.0));
        }
      }
    });

    test('constantes del diseño', () {
      expect(refractionStimulusVersion, 2);
      expect(dialDiameterMm, 60);
      expect(dialCenterFraction, inExclusiveRange(0, 0.5));
      expect(duoRowsCenti, [30, 20]);
    });
  });

  group('meridiano de la línea', () {
    test('sin girar: convención clínica 1..180', () {
      expect(
        {for (final h in dialHours) dialLineLabel(h): dialMeridianDeg(h, 0)},
        {
          '1-7': 60,
          '2-8': 30,
          '3-9': 180,
          '4-10': 150,
          '5-11': 120,
          '6-12': 90,
        },
      );
    });

    test('girar en sentido horario resta grados', () {
      expect(dialMeridianDeg(6, 10), 80);
      expect(dialMeridianDeg(6, 20), 70);
      expect(dialMeridianDeg(3, 10), 170);
      expect(dialMeridianDeg(2, 20), 10);
      // 30 - 30 = 0 → 180.
      expect(dialMeridianDeg(1, 30), 30);
      expect(dialMeridianDeg(2, 30), 180);
    });

    test('siempre entre 1 y 180', () {
      for (final h in dialHours) {
        for (var rot = 0; rot < 180; rot++) {
          expect(dialMeridianDeg(h, rot), inInclusiveRange(1, 180));
        }
      }
    });

    test('horas fuera de 1..6', () {
      expect(() => dialMeridianDeg(0, 0), throwsArgumentError);
      expect(() => dialMeridianDeg(7, 0), throwsArgumentError);
    });
  });

  group('distancia y media de meridianos', () {
    test('0° = 180°', () {
      expect(meridianDistance(175, 5), 10);
      expect(meridianDistance(5, 175), 10);
      expect(meridianDistance(180, 1), 1);
      expect(meridianDistance(90, 90), 0);
      expect(meridianDistance(0, 90), 90);
      expect(meridianDistance(30, 150), 60);
    });

    test('media que cruza 180', () {
      expect(meanMeridian([175, 5]), 180);
      expect(meanMeridian([170, 180]), 175);
      expect(meanMeridian([178, 8]), 3);
      expect(meanMeridian([80, 90, 100]), 90);
      expect(meanMeridian([60]), 60);
    });
  });

  group('dial: 2 de 3 a ±15°', () {
    // (respuestas, eje esperado, consistencia).
    for (final (answers, axis, consistency) in <(List<int?>, Object?, int)>[
      ([90, 90, 90], 90, 3),
      ([90, 85, 80], 85, 3),
      // 90 y 70 distan 20°: solo 2 coinciden entre sí.
      ([90, 80, 70], anyOf(85, 75), 2),
      // Límite exacto: 15° coincide, 16° no.
      ([90, 104, 30], 97, 2),
      ([90, 105, 30], isNotNull, 2),
      ([90, 106, 30], null, 1),
      // Cruce de 180: 175 y 5 están a 10°.
      ([175, 5, 90], 180, 2),
      ([170, 10, 90], null, 1),
      ([180, 170, 60], 175, 2),
      // "Todas iguales" no da eje, pero cuenta como coincidencia.
      ([null, null, null], null, 3),
      ([null, null, 90], null, 2),
      ([null, 90, 90], 90, 2),
      ([null, 90, 30], null, 1),
      ([], null, 0),
      ([60], null, 1),
    ]) {
      test('$answers', () {
        final a = analyzeDial(answers);
        expect(a.axisDeg, axis);
        expect(a.consistency, consistency);
      });
    }

    test('tres respuestas en cadena: el grupo mayor', () {
      // 60 y 75 coinciden, 75 y 90 también, 60 y 90 no.
      final a = analyzeDial([60, 75, 90]);
      expect(a.consistency, 2);
      // Empate entre {60, 75} y {75, 90}: gana el primero encontrado.
      expect(a.axisDeg, anyOf(68, 83));
      expect(analyzeDial([60, 90, 120]).consistency, 1);
      expect(analyzeDial([60, 90, 120]).axisDeg, isNull);
    });
  });

  group('duocromática: 3 de 4', () {
    for (final (answers, signal, consistency)
        in <(List<DuochromeAnswer>, DuochromeAnswer?, int)>[
          ([r, r, r, r], r, 4),
          ([r, r, r, g], r, 3),
          ([g, e, g, g], g, 3),
          ([r, r, g, g], null, 2),
          ([r, r, e, e], null, 2),
          ([r, g, e, r], null, 2),
          // Iguales no es una señal.
          ([e, e, e, e], null, 4),
          ([e, e, e, r], null, 3),
          ([], null, 0),
          ([r], null, 1),
        ]) {
      test('$answers', () {
        final a = analyzeDuochrome(answers);
        expect((a.signal, a.consistency), (signal, consistency));
      });
    }
  });

  group('orden', () {
    test('las 3 rotaciones, en orden al azar', () {
      final orders = <String>{};
      for (var s = 0; s < 50; s++) {
        final o = dialOrder(Random(s));
        expect(o.toSet(), dialRotationsDeg.toSet());
        expect(o, hasLength(3));
        orders.add(o.join(','));
      }
      expect(orders.length, 6);
    });

    test('el rojo alterna de lado, empezando al azar', () {
      final firsts = <bool>{};
      for (var s = 0; s < 20; s++) {
        final sides = duoRedOnLeft(Random(s));
        expect(sides, hasLength(duoPresentations));
        for (var i = 1; i < sides.length; i++) {
          expect(sides[i], !sides[i - 1]);
        }
        firsts.add(sides.first);
      }
      expect(firsts, {true, false});
    });
  });

  test('resultado de un ojo: crudo y análisis', () {
    final res = refractionResult(
      Eye.right,
      dialMeridians: [30, 40, null],
      duochromeAnswers: [g, g, g, e],
    );
    expect(res.eye, Eye.right);
    expect(res.dialMeridians, [30, 40, null]);
    expect(res.axisDeg, 35);
    expect(res.dialConsistency, 2);
    expect(res.duochromeAnswers, [g, g, g, e]);
    expect(res.duochrome, g);
    expect(res.duoConsistency, 3);
  });
}
