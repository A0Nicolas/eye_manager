import 'dart:math' as math;

import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';

// Las métricas comparan dos clases exactas de puntos por su máscara de
// figuras: por defecto la figura principal (1) contra el fondo (0). En las
// láminas con dos figuras, cada clase se compara por separado (p. ej. solo
// la transformación "A" = 1, solo "B" = 2).

/// L*a*b* de los puntos de la clase [mask], vistos por [v].
List<Vec3> labs(Plate p, int mask, Vision v) => [
  for (final d in p.dots)
    if (d.mask == mask) toLab(simulate(argbToLinear(d.argb), v)),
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

/// Distancia L*a*b* entre la media de la figura y la del resto.
double separation(Plate p, Vision v, [int mask = 1, int other = 0]) {
  final f = _mean(labs(p, mask, v));
  final b = _mean(labs(p, other, v));
  return math.sqrt(
    math.pow(f.$1 - b.$1, 2) +
        math.pow(f.$2 - b.$2, 2) +
        math.pow(f.$3 - b.$3, 2),
  );
}

/// Δu′v′ entre la cromaticidad media de la figura y la del resto, vistas
/// por [v]: el "contraste" cromático en las unidades del CCT.
double uvContrast(Plate p, Vision v, [int mask = 1, int other = 0]) {
  Uv mean(int m) {
    var (u, w, n) = (0.0, 0.0, 0);
    for (final d in p.dots) {
      if (d.mask != m) continue;
      final (du, dv) = linearToUv(simulate(argbToLinear(d.argb), v));
      u += du;
      w += dv;
      n++;
    }
    return (u / n, w / n);
  }

  return uvDistance(mean(mask), mean(other));
}

/// Separación cromática (a*, b*) de la figura dividida por la dispersión
/// cromática dentro de cada clase: < 1 = la figura se pierde en el ruido.
double chromaticSalience(Plate p, Vision v, [int mask = 1, int other = 0]) {
  final f = labs(p, mask, v);
  final b = labs(p, other, v);
  final mf = _mean(f), mb = _mean(b);
  var spread = 0.0;
  for (final (c, m) in [
    for (final c in f) (c, mf),
    for (final c in b) (c, mb),
  ]) {
    spread += math.pow(c.$2 - m.$2, 2) + math.pow(c.$3 - m.$3, 2);
  }
  final sd = math.sqrt(spread / (f.length + b.length));
  final gap = math.sqrt(
    math.pow(mf.$2 - mb.$2, 2) + math.pow(mf.$3 - mb.$3, 2),
  );
  return gap / math.max(sd, 1e-6);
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

/// Mejor umbral sobre L*, redondeado a 0,5 (por debajo de una diferencia
/// apenas perceptible): así no cuentan diferencias de redondeo entre niveles
/// de ruido idénticos.
double luminanceAccuracy(Plate p, Vision v, [int mask = 1, int other = 0]) {
  double l(Vec3 c) => (c.$1 * 2).round() / 2;
  return bestThreshold(
    [for (final c in labs(p, mask, v)) l(c)],
    [for (final c in labs(p, other, v)) l(c)],
  );
}

/// Mejor umbral entre 216 proyecciones lineales de L*a*b*, redondeadas a 0,5
/// como en [luminanceAccuracy].
double colorAccuracy(Plate p, Vision v, [int mask = 1, int other = 0]) {
  final f = labs(p, mask, v);
  final b = labs(p, other, v);
  var best = 0.0;
  for (var i = 0; i < 18; i++) {
    for (var j = 0; j < 12; j++) {
      final t = math.pi * i / 18;
      final u = math.pi * (j / 12 - 0.5);
      double project(Vec3 c) =>
          ((c.$1 * math.sin(u) +
                      math.cos(u) * (c.$2 * math.cos(t) + c.$3 * math.sin(t))) *
                  2)
              .round() /
          2;
      best = math.max(
        best,
        bestThreshold(f.map(project).toList(), b.map(project).toList()),
      );
    }
  }
  return best;
}

/// Como [uvContrast], con una percepción cualquiera ([see]: RGB lineal →
/// RGB lineal percibido), p. ej. la de un anómalo de Machado 2009.
double uvContrastWith(
  Plate p,
  Vec3 Function(Vec3) see, [
  int mask = 1,
  int other = 0,
]) {
  Uv mean(int m) {
    var (u, w, n) = (0.0, 0.0, 0);
    for (final d in p.dots) {
      if (d.mask != m) continue;
      final (du, dv) = linearToUv(see(argbToLinear(d.argb)));
      u += du;
      w += dv;
      n++;
    }
    return (u / n, w / n);
  }

  return uvDistance(mean(mask), mean(other));
}
