/// Láminas pseudoisocromáticas generadas (Dart puro).
///
/// Cada color se coloca sobre una línea de confusión del Cambridge Colour
/// Test en u′v′ (Regan, Reffin y Mollon 1994), a una distancia Δu′v′ del gris
/// de fondo, con ruido de luminancia de 6 niveles (2,2:1). Los tipos imitan
/// los de la edición de 38 láminas de Ishihara (Kanehara) y las láminas tritán
/// del HRR (Bailey et al. 2004), pero las láminas son propias: no se llaman
/// "Ishihara" y sus cortes son regla propia del prototipo.
library;

import 'dart:math' as math;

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

  /// Solo la lee la visión rojo-verde (camuflaje; ver [PlateSpec.hidden]).
  hidden,

  /// Desaparece para el tritán.
  tritan,

  /// Número de 2 cifras: cada cifra la pierde un tipo (protán o deután).
  classification;

  bool get scored => this != demo;

  /// Cuenta en el cribado rojo-verde.
  bool get redGreen => scored && this != tritan;
}

/// Bit de cada figura en [PlateDot.mask].
const int firstFigure = 1;
const int secondFigure = 2;

// --- Parámetros de color (Δu′v′) ----------------------------------------
//
// Límite normal Trivector: < 0,0100 protán y deután, < 0,0150 tritán
// (citado por Hasrod y Rubin 2019; método de Regan 1994). Los Δ de las láminas son varias veces ese
// límite, para que la visión normal las lea sin esfuerzo en 3 s. Los valores
// concretos son regla propia del prototipo, comprobada con simulación.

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

/// Transformación y dígito oculto: cifra por el eje tritán, que conserva el
/// dicrómata rojo-verde.
const double transformationTritanDelta = 0.030;
const double hiddenTritanDelta = 0.030;

/// Transformación: vaivén por el eje tritán que oculta el residuo de la
/// cifra rojo-verde para el dicrómata.
const double transformationTritanJitter = 0.010;

/// Dígito oculto: cada punto es rojizo o verdoso por igual (camuflaje).
const double hiddenNoiseDelta = 0.050;

/// Tritán, nivel alto y bajo.
const double strongTritanDelta = 0.060;
const double weakTritanDelta = 0.045;

/// Clasificación: cada cifra va exactamente sobre la línea protán o la deután.
/// Para el otro tipo queda un residuo de ≈ 0,28 Δ, que debe verse.
const double classificationDelta = 0.075;

/// Desaparición: vaivén pequeño por el eje tritán que oculta el residuo de la
/// bisectriz rojo-verde.
const double vanishingTritanJitter = 0.018;

/// Tritán: vaivén pequeño por la bisectriz rojo-verde que oculta el residuo
/// (< 0,001) entre la línea tritán del CCT y la de Brettel 1997.
const double tritanRedGreenJitter = 0.004;

/// Demostración: la cifra tiene esta fracción de la luminancia del fondo.
const double demoLuminanceFactor = 0.42;

/// Bisectriz de las direcciones protán y deután (lado rojizo): un Δ por aquí
/// deja a protanes y deutanes el mismo residuo, ≈ sen 8° · Δ.
final Uv redGreenDirection = () {
  final (pu, pv) = ConfusionAxis.protan.direction;
  final (du, dv) = ConfusionAxis.deutan.direction;
  final n = math.sqrt(math.pow(pu + du, 2) + math.pow(pv + dv, 2));
  return ((pu + du) / n, (pv + dv) / n);
}();

/// Descripción mínima de una lámina: la misma siempre genera los mismos puntos.
class PlateSpec {
  const PlateSpec._(
    this.kind,
    this.seed,
    this.number, {
    this.altNumber,
    this.delta = 0,
    this.protanLeft = true,
  });

  const PlateSpec.demo({required int seed, required int number})
    : this._(PlateKind.demo, seed, number);

  const PlateSpec.transformation({
    required int seed,
    required int number,
    required int altNumber,
  }) : this._(
         PlateKind.transformation,
         seed,
         number,
         altNumber: altNumber,
         delta: transformationDelta,
       );

  const PlateSpec.vanishing({
    required int seed,
    required int number,
    required double delta,
  }) : this._(PlateKind.vanishing, seed, number, delta: delta);

  /// Dígito oculto. La simulación de dicrómatas no puede volver invisible
  /// para la visión normal algo que el dicrómata ve (la simulación es una
  /// proyección: nunca aumenta una diferencia). Se usa la mejor aproximación
  /// probada: camuflaje con puntos rojizos y verdosos al azar, que dominan
  /// en la visión normal y desaparecen para el dicrómata, y la cifra por el
  /// eje tritán. Las pruebas solo verifican la relación señal/ruido.
  const PlateSpec.hidden({required int seed, required int number})
    : this._(PlateKind.hidden, seed, number, delta: hiddenTritanDelta);

  const PlateSpec.tritan({
    required int seed,
    required int number,
    required double delta,
  }) : this._(PlateKind.tritan, seed, number, delta: delta);

  /// [protanLeft]: la cifra de la izquierda va sobre la línea protán (la
  /// pierde el protán) y la de la derecha sobre la deután.
  const PlateSpec.classification({
    required int seed,
    required int number,
    required bool protanLeft,
  }) : this._(
         PlateKind.classification,
         seed,
         number,
         delta: classificationDelta,
         protanLeft: protanLeft,
       );

  final PlateKind kind;
  final int seed;

  /// Número de la figura principal (0..99).
  final int number;

  /// Transformación: número que lee la visión rojo-verde.
  final int? altNumber;

  /// Δu′v′ de la figura principal.
  final double delta;
  final bool protanLeft;

  /// Casillas del teclado: 1 o 2 cifras. La transformación usa números con
  /// las mismas cifras en ambas figuras.
  int get slots => number >= 10 ? 2 : 1;

  /// Respuesta de la visión normal; null = "No veo número".
  int? get normalAnswer => kind == PlateKind.hidden ? null : number;

  /// Clasificación: cifra que pierde el protán y la que pierde el deután.
  int get protanLostDigit => protanLeft ? number ~/ 10 : number % 10;
  int get deutanLostDigit => protanLeft ? number % 10 : number ~/ 10;

  /// Figuras que contienen el punto (x, y) del disco unidad: [firstFigure],
  /// [secondFigure] o ambas.
  int maskAt(double x, double y) {
    switch (kind) {
      case PlateKind.classification:
        final (protanSlot, deutanSlot) = protanLeft
            ? (DigitSlot.left, DigitSlot.right)
            : (DigitSlot.right, DigitSlot.left);
        if (slotContains(protanLostDigit, protanSlot, x, y)) {
          return firstFigure;
        }
        return slotContains(deutanLostDigit, deutanSlot, x, y)
            ? secondFigure
            : 0;
      case PlateKind.transformation:
        return (numberContains(number, x, y) ? firstFigure : 0) |
            (numberContains(altNumber!, x, y) ? secondFigure : 0);
      default:
        return numberContains(number, x, y) ? firstFigure : 0;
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
      case PlateKind.tritan:
        if (first) uv = shiftUv(uv, tritan, delta);
        uv = shiftUv(uv, redGreenDirection, jitter * tritanRedGreenJitter);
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
      case PlateKind.hidden:
        uv = shiftUv(
          uv,
          redGreenDirection,
          alt ? hiddenNoiseDelta : -hiddenNoiseDelta,
        );
        if (first) uv = shiftUv(uv, tritan, delta);
      case PlateKind.classification:
        // A igual Y del CIE, el protán ve más oscura la cifra rojiza de su
        // línea (y algo el deután la suya): se corrige Y para que el tipo
        // que debe perderla la vea con la luminancia del fondo. La visión
        // normal y el otro tipo deben leerla, así que el cambio no estorba.
        if (first) {
          uv = shiftUv(uv, ConfusionAxis.protan.direction, delta);
          y *= equalLuminanceFactor(uv, Vision.protan);
        }
        if (second) {
          uv = shiftUv(uv, ConfusionAxis.deutan.direction, delta);
          y *= equalLuminanceFactor(uv, Vision.deutan);
        }
    }
    return uvYToLinear(uv, y);
  }
}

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
    final places = packDots(random, spec.slots == 2 ? 0.85 : 1.0);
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
