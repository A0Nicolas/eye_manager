import 'dart:math' as math;

import 'color_math.dart';
import 'digits.dart';

enum PlateKind { practice, scored, classification }

/// Grupo de color de un punto. En las láminas de un dígito, la figura es
/// [first].
enum DotGroup { background, first, second }

/// Descripción mínima de una lámina: la misma siempre genera los mismos puntos.
class PlateSpec {
  const PlateSpec.practice({required this.seed, required this.digit})
    : kind = PlateKind.practice,
      secondDigit = null,
      firstOnLeft = true,
      palette = 0,
      inverted = false;

  const PlateSpec.scored({
    required this.seed,
    required this.digit,
    required this.palette,
    required this.inverted,
  }) : kind = PlateKind.scored,
       secondDigit = null,
       firstOnLeft = true;

  /// [digit] es el que pierde el protán y [secondDigit] el que pierde el
  /// deután.
  const PlateSpec.classification({
    required this.seed,
    required this.digit,
    required int this.secondDigit,
    required this.firstOnLeft,
  }) : kind = PlateKind.classification,
       palette = 0,
       inverted = false;

  final PlateKind kind;
  final int seed;
  final int digit;
  final int? secondDigit;
  final bool firstOnLeft;
  final int palette;

  /// Intercambia los colores de figura y fondo.
  final bool inverted;

  /// Qué grupo corresponde a un punto del disco unidad.
  DotGroup groupAt(double x, double y) {
    final second = secondDigit;
    if (second == null) {
      return digitContains(digit, x, y) ? DotGroup.first : DotGroup.background;
    }
    const scale = 0.76;
    const offset = 0.43;
    final side = firstOnLeft ? -1 : 1;
    if (digitContains(digit, (x - side * offset) / scale, y / scale)) {
      return DotGroup.first;
    }
    return digitContains(second, (x + side * offset) / scale, y / scale)
        ? DotGroup.second
        : DotGroup.background;
  }
}

/// Punto de la lámina, en coordenadas del disco unidad.
class PlateDot {
  const PlateDot(this.x, this.y, this.r, this.argb, this.group);
  final double x;
  final double y;
  final double r;
  final int argb;
  final DotGroup group;
}

class Plate {
  Plate._(this.spec, this.dots);
  final PlateSpec spec;
  final List<PlateDot> dots;

  /// Los puntos se colocan sin mirar la figura, así que ni su posición ni su
  /// tamaño la delatan. El brillo y el componente azul se reparten por
  /// cuantiles, con la misma distribución en cada grupo.
  factory Plate.generate(PlateSpec spec) {
    final random = math.Random(spec.seed);
    final scale = spec.kind == PlateKind.classification ? 0.8 : 1.0;
    final places = _pack(random, scale);
    final groups = [for (final (x, y, _) in places) spec.groupAt(x, y)];
    final argb = List.filled(places.length, 0);
    for (final group in DotGroup.values) {
      final members = [
        for (var i = 0; i < places.length; i++)
          if (groups[i] == group) i,
      ];
      final light = _stratified(random, members.length);
      final blue = _stratified(random, members.length);
      for (final (k, i) in members.indexed) {
        argb[i] = linearToArgb(plateColor(spec, group, light[k], blue[k]));
      }
    }
    return Plate._(spec, [
      for (final (i, (x, y, r)) in places.indexed)
        PlateDot(x, y, r, argb[i], groups[i]),
    ]);
  }
}

/// [count] valores en (-1, 1): uno por cuantil, en orden aleatorio.
List<double> _stratified(math.Random random, int count) =>
    [for (var i = 0; i < count; i++) 2 * (i + random.nextDouble()) / count - 1]
      ..shuffle(random);

/// Separación mínima entre puntos.
const double dotGap = 0.005;

List<(double, double, double)> _pack(math.Random random, double scale) {
  const tiers = [
    (0.048, 500),
    (0.040, 1200),
    (0.032, 2500),
    (0.024, 5000),
    (0.017, 14000),
  ];
  final cell = 2 * tiers.first.$1 * scale + dotGap;
  final side = (2 / cell).ceil();
  final grid = List.generate(side * side, (_) => <int>[]);
  final dots = <(double, double, double)>[];
  for (final (radius, tries) in tiers) {
    final r = radius * scale;
    for (var t = tries / (scale * scale); t > 0; t--) {
      final x = 2 * random.nextDouble() - 1;
      final y = 2 * random.nextDouble() - 1;
      if (x * x + y * y > (1 - r) * (1 - r)) continue;
      final cx = (x + 1) ~/ cell;
      final cy = (y + 1) ~/ cell;
      var free = true;
      for (var gy = math.max(0, cy - 1); free && gy <= cy + 1; gy++) {
        if (gy >= side) break;
        for (var gx = math.max(0, cx - 1); free && gx <= cx + 1; gx++) {
          if (gx >= side) break;
          for (final i in grid[gy * side + gx]) {
            final (ox, oy, or) = dots[i];
            final gap = r + or + dotGap;
            if ((x - ox) * (x - ox) + (y - oy) * (y - oy) < gap * gap) {
              free = false;
              break;
            }
          }
        }
      }
      if (!free) continue;
      grid[cy * side + cx].add(dots.length);
      dots.add((x, y, r));
    }
  }
  return dots;
}

/// Par rojo-verde propio: cocientes L/M de ambos colores y proporción S/(L+M).
class RedGreenPalette {
  const RedGreenPalette(this.red, this.green, this.blue);
  final double red;
  final double green;
  final double blue;
}

/// Paletas de las láminas puntuables.
const redGreenPalettes = [
  RedGreenPalette(2.28, 1.68, 0.0065),
  RedGreenPalette(2.28, 1.70, 0.0078),
  RedGreenPalette(2.32, 1.71, 0.0057),
];

// Semiamplitud logarítmica de los jitters de las láminas puntuables.
const _lightJitter = 0.60;
const _blueJitter = 0.42;

/// Color (RGB lineal) de un punto. [light] y [blue] van de -1 a 1.
Vec3 plateColor(PlateSpec spec, DotGroup group, double light, double blue) {
  switch (spec.kind) {
    case PlateKind.practice:
      // Figura azul oscura sobre fondo claro amarillento: se distingue por
      // brillo y por el eje azul-amarillo, que protán y deután conservan.
      final figure = group == DotGroup.first;
      return _fromRatio(
        (figure ? 7 : 48) * math.exp(0.22 * light),
        figure ? 1.70 : 1.92,
        (figure ? 0.045 : 0.0085) * math.exp(0.15 * blue),
      );
    case PlateKind.scored:
      final p = redGreenPalettes[spec.palette % redGreenPalettes.length];
      final ratio = (group == DotGroup.first) != spec.inverted
          ? p.red
          : p.green;
      // Un par exactamente sobre la línea protán iguala M y S; sobre la deután
      // iguala L y S. Igualar √(L·M) y S deja el par a medio camino: ambos
      // tipos conservan el mismo residuo pequeño, que el jitter enmascara.
      return _fromRatio(
        21 * math.exp(_lightJitter * light) / _lmMean(ratio),
        ratio,
        p.blue * math.exp(_blueJitter * blue) * _lmMean(ratio),
      );
    case PlateKind.classification:
      // Desde el gris del fondo, mover solo L (línea protán) o solo M (línea
      // deután): para ese tipo, el dígito queda idéntico al fondo.
      const ratio = 1.72;
      const shift = 1.36;
      final y = 25 * math.exp(0.30 * light);
      final s = 0.0150 * math.exp(0.10 * blue);
      return lmsToRgb((
        y * ratio / (1 + ratio) * (group == DotGroup.first ? shift : 1),
        y / (1 + ratio) / (group == DotGroup.second ? shift : 1),
        y * s,
      ));
  }
}

/// √(L·M) con L+M = 1, normalizado a un color cercano al neutro.
double _lmMean(double ratio) => 2.1 * math.sqrt(ratio) / (1 + ratio);

Vec3 _fromRatio(double y, double ratio, double s) =>
    lmsToRgb((y * ratio / (1 + ratio), y / (1 + ratio), y * s));
