/// Láminas pseudoisocromáticas generadas (Dart puro).
///
/// Cada color se coloca sobre una línea de confusión del Cambridge Colour
/// Test en u′v′ (Regan, Reffin y Mollon 1994), a una distancia Δu′v′ del gris
/// de fondo, con ruido de luminancia de 6 niveles (2,2:1).
///
/// Dos familias:
/// - Cribado con números: demostración, transformación y desaparición, que
///   imitan los tipos de la edición de 38 láminas de Ishihara (Kanehara).
/// - Escalera de saturación por eje, al estilo del HRR 4.ª ed. (Bailey et al.
///   2004; Cole et al. 2006): figuras simples en cuadrantes, una por eje, con
///   saturación creciente L1..L5 (rojo-verde) y T1..T4 (tritán).
///
/// Las láminas son propias: no se llaman "Ishihara" y sus cortes son regla
/// propia del prototipo.
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import 'color_math.dart';
import 'digits.dart';

enum PlateKind {
  /// Cifra por luminancia: la lee todo el mundo. No puntúa.
  demo,

  /// La visión normal lee [PlateSpec.number]; la rojo-verde,
  /// [PlateSpec.altNumber].
  transformation,

  /// La visión rojo-verde no lee nada.
  vanishing,

  /// Escalera rojo-verde: una figura en la línea protán y otra en la deután.
  redGreenLadder,

  /// Escalera tritán: una figura tritán y un control acromático.
  tritanLadder,

  /// Sin figuras (trampa): cualquier toque resta validez.
  blank,

  /// Práctica de la escalera: dos figuras acromáticas. No puntúa.
  ladderDemo;

  /// Lámina con figuras en cuadrantes (se responde tocándolos).
  bool get quadrants =>
      this == redGreenLadder ||
      this == tritanLadder ||
      this == blank ||
      this == ladderDemo;

  /// Se guarda como [PlateRecord].
  bool get recorded => this != demo && this != ladderDemo;
}

/// Bit de cada figura en [PlateDot.mask].
const int firstFigure = 1;
const int secondFigure = 2;

// --- Parámetros de color (Δu′v′) ----------------------------------------
//
// Límite normal Trivector: < 0,0100 protán y deután, < 0,0150 tritán
// (citado por Hasrod y Rubin 2019; método de Regan 1994). Los Δ de las
// láminas de números son varias veces ese límite, para que la visión normal
// las lea sin esfuerzo en 3 s. Los valores concretos son regla propia del
// prototipo, comprobada con simulación.

/// Desaparición, nivel alto: la pierde un defecto moderado o fuerte.
const double strongVanishingDelta = 0.060;

/// Desaparición, nivel bajo: la pierde también un defecto leve
/// (umbral CCT 100–200 × 10⁻⁴).
const double weakVanishingDelta = 0.030;

/// Transformación: cifra rojo-verde (rojiza) que lee la visión normal.
const double transformationDelta = 0.045;

/// Transformación: la mitad de los demás puntos son verdosos. La mezcla de
/// gris y verde camufla, para la visión normal, la cifra tritán.
const double transformationMaskDelta = 0.045;

/// Transformación: cifra por el eje tritán, que conserva el dicrómata
/// rojo-verde.
const double transformationTritanDelta = 0.030;

/// Transformación: vaivén por el eje tritán que oculta el residuo de la
/// cifra rojo-verde para el dicrómata.
const double transformationTritanJitter = 0.010;

/// Desaparición: vaivén pequeño por el eje tritán que oculta el residuo de la
/// bisectriz rojo-verde.
const double vanishingTritanJitter = 0.018;

/// Demostración: la cifra tiene esta fracción de la luminancia del fondo.
const double demoLuminanceFactor = 0.42;

// --- Escalera de saturación ----------------------------------------------

/// Escalera rojo-verde, L1 (más tenue) a L5, en Δu′v′. Regla propia del
/// prototipo, anclada en el límite normal del CCT (100 × 10⁻⁴; Regan 1994) a
/// 2–9 veces, por usar un móvil sin calibrar. Estructura de 5 niveles como
/// las 5/3/2 láminas de gravedad del HRR (Bailey et al. 2004).
const List<double> redGreenLadderNominal = [0.020, 0.030, 0.045, 0.065, 0.090];

/// Escalera tritán, T1 a T4, en Δu′v′ (límite normal CCT 150 × 10⁻⁴; Regan
/// 1994). Regla propia del prototipo.
const List<double> tritanLadderNominal = [0.025, 0.040, 0.060, 0.085];

/// Control acromático de las láminas tritán y de la práctica: figura por
/// luminancia que ve todo el mundo (como la demostración).
const double controlLuminanceFactor = demoLuminanceFactor;

/// Lado de la línea de confusión: [reddish] es el de más gama en sRGB
/// ([ConfusionAxis.direction]); en tritán, el violáceo.
const int reddish = 1;
const int greenish = -1;

/// Eje de confusión de una figura de color; null en el control acromático.
ConfusionAxis? confusionAxisOf(PlateAxis axis) => switch (axis) {
  PlateAxis.protan => ConfusionAxis.protan,
  PlateAxis.deutan => ConfusionAxis.deutan,
  PlateAxis.tritan => ConfusionAxis.tritan,
  PlateAxis.achromatic => null,
};

/// Visión que debe perder la figura del eje (para igualar su luminancia).
Vision? _visionOf(PlateAxis axis) => switch (axis) {
  PlateAxis.protan => Vision.protan,
  PlateAxis.deutan => Vision.deutan,
  PlateAxis.tritan => Vision.tritan,
  PlateAxis.achromatic => null,
};

/// (u′v′) y factor de Y de una figura de [axis] a [delta] por el lado [side]:
/// la luminancia se iguala para el dicrómata de ese eje, así que no puede
/// resolverla por brillo (como en KAMS, Jurasevska et al. 2014).
(Uv, double) figureColor(PlateAxis axis, int side, double delta) {
  final confusion = confusionAxisOf(axis);
  if (confusion == null) return (backgroundUv, controlLuminanceFactor);
  final (du, dv) = confusion.direction;
  final uv = shiftUv(backgroundUv, (side * du, side * dv), delta);
  return (uv, equalLuminanceFactor(uv, _visionOf(axis)!));
}

/// Mayor Δ ≤ [limit] de una figura de [axis] por el lado [side] que cabe en
/// sRGB con los 6 niveles de ruido y su factor de luminancia (bisección).
double ladderMaxDelta(PlateAxis axis, int side, [double limit = 0.2]) {
  bool fits(double d) {
    final (uv, f) = figureColor(axis, side, d);
    return referenceLuminances.every((y) => inGamut(uvYToLinear(uv, y * f)));
  }

  if (fits(limit)) return limit;
  var lo = 0.0, hi = limit;
  for (var i = 0; i < 40; i++) {
    final mid = (lo + hi) / 2;
    fits(mid) ? lo = mid : hi = mid;
  }
  return lo;
}

/// Un nivel de la escalera tras recortarlo a la gama.
typedef LadderLevel = ({double delta, bool alternates});

/// Recorta cada nivel por el lado rojizo de todos sus ejes y decide si
/// también cabe por el verdoso: si cabe, el lado se alterna entre láminas;
/// si no (L4–L5: la gama verdosa de sRGB llega a ≈ 0,06), ambas figuras van
/// por el lado rojizo para no aplastar la escalera. Regla propia.
List<LadderLevel> _levels(List<double> nominal, List<PlateAxis> axes) => [
  for (final n in nominal)
    () {
      final d = axes.map((a) => ladderMaxDelta(a, reddish, n)).reduce(math.min);
      final alternates = axes.every(
        (a) => ladderMaxDelta(a, greenish, d) >= d - 1e-12,
      );
      return (delta: d, alternates: alternates);
    }(),
];

/// Niveles L1..L5 reales (índice 0 = L1).
final List<LadderLevel> redGreenLadder = _levels(redGreenLadderNominal, [
  PlateAxis.protan,
  PlateAxis.deutan,
]);

/// Niveles T1..T4 reales (índice 0 = T1).
final List<LadderLevel> tritanLadder = _levels(tritanLadderNominal, [
  PlateAxis.tritan,
]);

// --- Figuras --------------------------------------------------------------

enum FigureShape { circle, cross, triangle }

/// Centro de cada cuadrante en el disco unidad (y hacia abajo): 0 = arriba
/// izquierda, 1 = arriba derecha, 2 = abajo izquierda, 3 = abajo derecha.
const double quadrantOffset = 0.43;

/// Semilongitud de la cruz y radio del círculo (relleno): caben en su
/// cuadrante y en el disco (0,43·√2 + 0,30 < 1). Figuras rellenas o de trazo
/// grueso, para que tengan unos 35–80 puntos.
const double figureRadius = 0.30;
const double circleRadius = 0.28;

/// Grosor del trazo de la cruz: unas 2–3 filas de puntos grandes.
const double figureStroke = 0.22;

/// Circunradio del triángulo (relleno): a igual tamaño aparente, tiene
/// menos área que el círculo, así que se agranda un poco.
const double triangleCircumradius = 0.36;

(double, double) quadrantCenter(int q) => (
  q.isEven ? -quadrantOffset : quadrantOffset,
  q < 2 ? -quadrantOffset : quadrantOffset,
);

/// Cuadrante de un punto del disco unidad.
int quadrantOf(double x, double y) => (y < 0 ? 0 : 2) + (x < 0 ? 0 : 1);

/// ¿(x, y), relativo al centro de la figura, cae en [shape]?
bool shapeContains(FigureShape shape, double x, double y) {
  const r = figureRadius, w = figureStroke;
  switch (shape) {
    case FigureShape.circle:
      return x * x + y * y <= circleRadius * circleRadius;
    case FigureShape.cross:
      return (x.abs() <= w / 2 && y.abs() <= r) ||
          (y.abs() <= w / 2 && x.abs() <= r);
    case FigureShape.triangle:
      // Triángulo equilátero relleno, con un vértice arriba y el centroide
      // en el centro: dentro si la mayor proyección sobre las 3 normales
      // exteriores no pasa de la apotema (la mitad del circunradio).
      final a = [
        y,
        0.8660254 * x - 0.5 * y,
        -0.8660254 * x - 0.5 * y,
      ].reduce(math.max);
      return a <= triangleCircumradius / 2;
  }
}

/// Figura de una lámina de escalera.
class PlateFigure {
  const PlateFigure({
    required this.quadrant,
    required this.axis,
    required this.shape,
    this.side = reddish,
  });
  final int quadrant;
  final PlateAxis axis;
  final FigureShape shape;

  /// [reddish] o [greenish] (sin efecto en el control acromático).
  final int side;

  LadderFigure get record => (quadrant: quadrant, axis: axis);

  bool contains(double x, double y) {
    final (cx, cy) = quadrantCenter(quadrant);
    return shapeContains(shape, x - cx, y - cy);
  }
}

/// Descripción mínima de una lámina: la misma siempre genera los mismos puntos.
class PlateSpec {
  const PlateSpec._(
    this.kind,
    this.seed, {
    this.number = 0,
    this.altNumber,
    this.delta = 0,
    this.level,
    this.figures = const [],
  });

  const PlateSpec.demo({required int seed, required int number})
    : this._(PlateKind.demo, seed, number: number);

  const PlateSpec.transformation({
    required int seed,
    required int number,
    required int altNumber,
  }) : this._(
         PlateKind.transformation,
         seed,
         number: number,
         altNumber: altNumber,
         delta: transformationDelta,
       );

  const PlateSpec.vanishing({
    required int seed,
    required int number,
    required double delta,
  }) : this._(PlateKind.vanishing, seed, number: number, delta: delta);

  /// Lámina de escalera ([PlateKind.redGreenLadder] o
  /// [PlateKind.tritanLadder]) de nivel [level] (1..5 o 1..4) con su Δ real.
  const PlateSpec.ladder({
    required PlateKind kind,
    required int seed,
    required int level,
    required double delta,
    required List<PlateFigure> figures,
  }) : this._(kind, seed, level: level, delta: delta, figures: figures);

  const PlateSpec.blank({required int seed}) : this._(PlateKind.blank, seed);

  const PlateSpec.ladderDemo({
    required int seed,
    required List<PlateFigure> figures,
  }) : this._(PlateKind.ladderDemo, seed, figures: figures);

  final PlateKind kind;
  final int seed;

  /// Cribado: número de la figura principal (0..99).
  final int number;

  /// Transformación: número que lee la visión rojo-verde.
  final int? altNumber;

  /// Δu′v′ de la figura principal (en la escalera, el Δ real del nivel).
  final double delta;

  /// Escalera: nivel 1 (más tenue) a 5 (rojo-verde) o 4 (tritán).
  final int? level;

  /// Escalera: figuras en cuadrantes distintos (bit i = figura i).
  final List<PlateFigure> figures;

  /// Casillas del teclado: 1 o 2 cifras. La transformación usa números con
  /// las mismas cifras en ambas figuras.
  int get slots => number >= 10 ? 2 : 1;

  /// Cuadrantes con figura.
  Set<int> get occupied => {for (final f in figures) f.quadrant};

  /// Figuras que contienen el punto (x, y) del disco unidad: [firstFigure],
  /// [secondFigure] o ambas.
  int maskAt(double x, double y) {
    switch (kind) {
      case PlateKind.transformation:
        return (numberContains(number, x, y) ? firstFigure : 0) |
            (numberContains(altNumber!, x, y) ? secondFigure : 0);
      case PlateKind.demo || PlateKind.vanishing:
        return numberContains(number, x, y) ? firstFigure : 0;
      case PlateKind.redGreenLadder ||
          PlateKind.tritanLadder ||
          PlateKind.blank ||
          PlateKind.ladderDemo:
        var mask = 0;
        for (final (i, f) in figures.indexed) {
          if (f.contains(x, y)) mask |= 1 << i;
        }
        return mask;
    }
  }

  /// Color (RGB lineal) de un punto con figuras [mask], nivel de luminancia
  /// [level] (0..5) y [alt] (mitad de los puntos, al azar).
  Vec3 colorOf(int mask, int level, double jitter, bool alt) {
    final first = mask & firstFigure != 0;
    final second = mask & secondFigure != 0;
    var y = referenceLuminances[level];
    var uv = backgroundUv;
    final tritan = ConfusionAxis.tritan.direction;
    switch (kind) {
      case PlateKind.demo:
        if (first) y *= demoLuminanceFactor;
      case PlateKind.vanishing:
        if (first) uv = shiftUv(uv, redGreenDirection, delta);
        uv = shiftUv(uv, tritan, jitter * vanishingTritanJitter);
      case PlateKind.transformation:
        uv = shiftUv(
          uv,
          redGreenDirection,
          first
              ? delta
              : alt
              ? -transformationMaskDelta
              : 0,
        );
        uv = shiftUv(
          uv,
          tritan,
          (second ? transformationTritanDelta : 0) +
              jitter * transformationTritanJitter,
        );
      case PlateKind.redGreenLadder ||
          PlateKind.tritanLadder ||
          PlateKind.blank ||
          PlateKind.ladderDemo:
        // Las figuras no se solapan: a lo sumo un bit.
        for (final (i, f) in figures.indexed) {
          if (mask & (1 << i) == 0) continue;
          final (fuv, factor) = figureColor(f.axis, f.side, delta);
          uv = fuv;
          y *= factor;
        }
    }
    return uvYToLinear(uv, y);
  }
}

/// Bisectriz de las direcciones protán y deután (lado rojizo): un Δ por aquí
/// deja a protanes y deutanes el mismo residuo, ≈ sen 8° · Δ.
final Uv redGreenDirection = () {
  final (pu, pv) = ConfusionAxis.protan.direction;
  final (du, dv) = ConfusionAxis.deutan.direction;
  final n = math.sqrt(math.pow(pu + du, 2) + math.pow(pv + dv, 2));
  return ((pu + du) / n, (pv + dv) / n);
}();

/// Factor de Y que iguala, para [vision], la luminancia de [uv] con la del
/// gris de fondo.
double equalLuminanceFactor(Uv uv, Vision vision) =>
    luminance(simulate(uvYToLinear(backgroundUv, 1), vision)) /
    luminance(simulate(uvYToLinear(uv, 1), vision));

/// Punto de la lámina, en coordenadas del disco unidad.
class PlateDot {
  const PlateDot(this.x, this.y, this.r, this.argb, this.mask);
  final double x;
  final double y;
  final double r;
  final int argb;

  /// Figuras que contienen el punto ([firstFigure], [secondFigure]).
  final int mask;
}

class Plate {
  Plate._(this.spec, this.dots);
  final PlateSpec spec;
  final List<PlateDot> dots;

  /// Los puntos se colocan sin mirar la figura, así que ni su posición ni su
  /// tamaño la delatan. El nivel de luminancia, el vaivén y la mitad
  /// alternativa se reparten por cuantiles, con la misma distribución en
  /// cada clase de puntos.
  factory Plate.generate(PlateSpec spec) {
    final random = math.Random(spec.seed);
    // Puntos algo menores en los números de 2 cifras y en la escalera, para
    // que cada cifra o figura tenga puntos suficientes.
    final places = packDots(
      random,
      spec.slots == 2 || spec.kind.quadrants ? 0.85 : 1.0,
    );
    final masks = [for (final (x, y, _) in places) spec.maskAt(x, y)];
    final argb = List.filled(places.length, 0);
    for (var mask = 0; mask < 4; mask++) {
      final members = [
        for (var i = 0; i < places.length; i++)
          if (masks[i] == mask) i,
      ];
      final levels = [for (var i = 0; i < members.length; i++) i % noiseLevels]
        ..shuffle(random);
      final alt = [for (var i = 0; i < members.length; i++) i.isEven]
        ..shuffle(random);
      final jitter = stratified(random, members.length);
      for (final (k, i) in members.indexed) {
        argb[i] = linearToArgb(
          spec.colorOf(mask, levels[k], jitter[k], alt[k]),
        );
      }
    }
    return Plate._(spec, [
      for (final (i, (x, y, r)) in places.indexed)
        PlateDot(x, y, r, argb[i], masks[i]),
    ]);
  }
}

/// [count] valores en (-1, 1): uno por cuantil, en orden aleatorio.
List<double> stratified(math.Random random, int count) =>
    [for (var i = 0; i < count; i++) 2 * (i + random.nextDouble()) / count - 1]
      ..shuffle(random);

/// Separación mínima entre puntos.
const double dotGap = 0.005;

/// Puntos (x, y, radio) sin solape dentro del disco unidad, de 5 tamaños.
/// [scale] reduce todos los radios.
List<(double, double, double)> packDots(math.Random random, double scale) {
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
