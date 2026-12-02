import 'dart:math';

import 'package:eye_manager/features/acuity/domain/acuity.dart';
import 'package:flutter_test/flutter_test.dart';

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
