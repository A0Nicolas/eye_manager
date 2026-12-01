import 'dart:math' as math;

import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';

List<Vec3> labs(Plate p, DotGroup g, Vision v) => [
  for (final d in p.dots)
    if (d.group == g) toLab(simulate(argbToLinear(d.argb), v)),
];

Vec3 _mean(List<Vec3> c) {
  var (l, a, b) = (0.0, 0.0, 0.0);
  for (final x in c) {
    l += x.$1 / c.length;
    a += x.$2 / c.length;
    b += x.$3 / c.length;
  }
  return (l, a, b);
}

/// Distancia L*a*b* entre la media de la figura y la del fondo.
double separation(Plate p, Vision v, [DotGroup g = DotGroup.first]) {
  final f = _mean(labs(p, g, v));
  final b = _mean(labs(p, DotGroup.background, v));
  return math.sqrt(
    math.pow(f.$1 - b.$1, 2) +
        math.pow(f.$2 - b.$2, 2) +
        math.pow(f.$3 - b.$3, 2),
  );
}

/// Mejor exactitud equilibrada (0,5 = azar) de un umbral sobre un valor.
double bestThreshold(List<double> figure, List<double> background) {
  final all = [
    for (final x in figure) (x, 1 / figure.length),
    for (final x in background) (x, -1 / background.length),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  var sum = 0.0;
  var best = 0.0;
  for (final (i, (x, w)) in all.indexed) {
    sum += w;
    if (i + 1 < all.length && all[i + 1].$1 == x) continue;
    best = math.max(best, sum.abs());
  }
  return 0.5 + best / 2;
}

double luminanceAccuracy(Plate p, Vision v, [DotGroup g = DotGroup.first]) =>
    bestThreshold(
      [for (final c in labs(p, g, v)) c.$1],
      [for (final c in labs(p, DotGroup.background, v)) c.$1],
    );

/// Mejor umbral entre 216 proyecciones lineales de L*a*b*.
double colorAccuracy(Plate p, Vision v, [DotGroup g = DotGroup.first]) {
  final f = labs(p, g, v);
  final b = labs(p, DotGroup.background, v);
  var best = 0.0;
  for (var i = 0; i < 18; i++) {
    for (var j = 0; j < 12; j++) {
      final t = math.pi * i / 18;
      final u = math.pi * (j / 12 - 0.5);
      double project(Vec3 c) =>
          c.$1 * math.sin(u) +
          math.cos(u) * (c.$2 * math.cos(t) + c.$3 * math.sin(t));
      best = math.max(
        best,
        bestThreshold(f.map(project).toList(), b.map(project).toList()),
      );
    }
  }
  return best;
}
