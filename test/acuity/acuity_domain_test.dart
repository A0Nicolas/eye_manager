import 'dart:math';

import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:flutter_test/flutter_test.dart';

AcuityStaircase _line(AcuityStaircase s, int hits) {
  for (var i = 0; i < 5; i++) {
    expect(s.finished, isFalse);
    expect(s.index, i);
    s = s.answer(correct: i >= 5 - hits);
  }
  return s;
}

void main() {
  test('tamaños en píxeles a 260,11 dpi', () {
    expect(optotypeDiameterPx(0, 260.11), closeTo(5.96, 0.005));
    expect(optotypeDiameterPx(10, 260.11), closeTo(59.6, 0.05));
    expect(optotypeDiameterPx(1, 260.11) / 5, closeTo(1.50, 0.005));
    expect(optotypeDiameterPx(2, 260.11) / 5, closeTo(1.89, 0.005));
    expect(optotypeDiameterPx(10, 25.4), closeTo(5.818, 0.001)); // mm
    expect(
      optotypeDiameterPx(5, 520.22),
      closeTo(2 * optotypeDiameterPx(5, 260.11), 1e-9),
    );
  });

  test('Snellen', () {
    expect(
      [for (var i = 0; i <= 10; i++) snellen(i)],
      [
        for (final x in [20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200])
          '20/$x',
      ],
    );
  });

  for (var hits = 0; hits <= 5; hits++) {
    test('línea con $hits/5', () {
      final s = _line(const AcuityStaircase(), hits);
      expect(s.finished, hits < 3);
      expect(s.resultTenths, hits < 3 ? isNull : 10);
      expect(s.lineTenths, hits < 3 ? 10 : 9);
      expect(s.hits, hits < 3 ? hits : 0);
    });
  }

  test('para al fallar y devuelve la última aprobada, de null a 0', () {
    for (var passed = 0; passed <= 10; passed++) {
      var s = const AcuityStaircase();
      for (var i = 0; i < passed; i++) {
        s = _line(s, 3);
      }
      s = _line(s, 2);
      expect(s.finished, isTrue);
      expect(s.resultTenths, passed == 0 ? null : 11 - passed);
      expect(() => s.answer(correct: true), throwsStateError);
    }
    var s = const AcuityStaircase();
    for (var i = 0; i < 11; i++) {
      s = _line(s, 3);
    }
    expect(s.finished, isTrue);
    expect(s.resultTenths, 0);
  });

  test('no se acorta aunque ya esté decidida', () {
    var s = const AcuityStaircase();
    for (var i = 0; i < 4; i++) {
      s = s.answer(correct: false);
      expect(s.finished, isFalse);
    }
  });

  test('orientaciones: las cuatro, y nunca tres iguales seguidas', () {
    for (var seed = 0; seed < 50; seed++) {
      final q = OrientationSequence(Random(seed));
      final l = [for (var i = 0; i < 400; i++) q.next()];
      for (final o in LandoltOrientation.cardinal) {
        expect(l.where((x) => x == o).length, inInclusiveRange(60, 140));
      }
      for (var i = 2; i < l.length; i++) {
        expect(l[i] == l[i - 1] && l[i] == l[i - 2], isFalse);
      }
    }
    final a = OrientationSequence(Random(7)),
        b = OrientationSequence(Random(7));
    for (var i = 0; i < 20; i++) {
      expect(a.next(), b.next());
    }
  });
}
