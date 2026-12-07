/// Prueba adaptativa de color estilo Cambridge Colour Test (Dart puro).
///
/// Método: Regan, Reffin y Mollon 1994, Vision Res 34:1279–1299. C de
/// Landolt formada por puntos, que se distingue del fondo solo por
/// cromaticidad (con ruido de luminancia); 3 escaleras intercaladas por las
/// líneas de confusión protán, deután y tritán, en unidades u′v′ × 10⁻⁴.
/// No está validada en teléfonos: es un cribado orientativo.
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import 'color_math.dart';
import 'plates.dart' show packDots;

// --- Estímulo -------------------------------------------------------------

/// Distancia de la prueba.
const double cctDistanceMm = 400;

/// Diámetro exterior e interior de la C y abertura, en grados (Regan 1994).
const double cctOuterDeg = 4.3;
const double cctInnerDeg = 2.2;
const double cctGapDeg = 1.0;

/// El campo de puntos mide esto respecto de la C (regla propia: deja un
/// margen de fondo alrededor de la C).
const double cctFieldScale = 1.35;

/// Diámetro de la C en mm a 40 cm: 2 · d · tan(4,3°/2) ≈ 30 mm.
double get cctOuterMm =>
    2 * cctDistanceMm * math.tan(cctOuterDeg / 2 * math.pi / 180);

/// Diámetro del campo de puntos en píxeles físicos (mismo cálculo que
/// optotypeDiameterPx en features/acuity).
double cctFieldDiameterPx(double dpi) =>
    cctOuterMm * cctFieldScale * dpi / 25.4;

/// Radios de la C y semiancho de la abertura en el disco unidad del campo.
const double cctOuterRadius = 1 / cctFieldScale;
const double cctInnerRadius = cctOuterRadius * cctInnerDeg / cctOuterDeg;
const double cctGapHalfWidth = cctOuterRadius * cctGapDeg / cctOuterDeg;

/// Orientación de la abertura, en sentido horario desde arriba.
enum CctGap { up, right, down, left }

/// ¿(x, y) del disco unidad (y hacia abajo) pertenece a la C con abertura
/// [gap]?
bool cctContains(CctGap gap, double x, double y) {
  final r2 = x * x + y * y;
  if (r2 > cctOuterRadius * cctOuterRadius ||
      r2 < cctInnerRadius * cctInnerRadius) {
    return false;
  }
  final (along, across) = switch (gap) {
    CctGap.up => (-y, x),
    CctGap.down => (y, x),
    CctGap.right => (x, y),
    CctGap.left => (-x, y),
  };
  return !(along > 0 && across.abs() < cctGapHalfWidth);
}

/// Punto del estímulo.
class CctDot {
  const CctDot(this.x, this.y, this.r, this.argb, this.inC);
  final double x;
  final double y;
  final double r;
  final int argb;
  final bool inC;
}

/// Puntos de un ensayo: la C desplazada [level] × 10⁻⁴ por la línea de
/// [axis]; el fondo en el gris; cada punto con uno de los 6 niveles de
/// luminancia, repartidos por igual entre C y fondo.
List<CctDot> cctDots({
  required int seed,
  required ConfusionAxis axis,
  required int level,
  required CctGap gap,
}) {
  final random = math.Random(seed);
  final places = packDots(random, 0.75);
  final inC = [for (final (x, y, _) in places) cctContains(gap, x, y)];
  final argb = List.filled(places.length, 0);
  for (final group in [true, false]) {
    final members = [
      for (var i = 0; i < places.length; i++)
        if (inC[i] == group) i,
    ];
    final levels = [for (var i = 0; i < members.length; i++) i % noiseLevels]
      ..shuffle(random);
    for (final (k, i) in members.indexed) {
      final uv = group
          ? shiftUv(backgroundUv, axis.direction, level / 1e4)
          : backgroundUv;
      argb[i] = linearToArgb(uvYToLinear(uv, referenceLuminances[levels[k]]));
    }
  }
  return [
    for (final (i, (x, y, r)) in places.indexed)
      CctDot(x, y, r, argb[i], inC[i]),
  ];
}

// --- Escaleras ------------------------------------------------------------

/// Reglas de la prueba adaptativa.
abstract final class CctProtocol {
  /// Nivel inicial, × 10⁻⁴ u′v′; se recorta a la gama (Regan 1994 empieza
  /// cerca del máximo representable).
  static const int startLevel = 600;

  /// Nivel mínimo (regla propia).
  static const int minLevel = 5;

  /// Pasos en log10. Antes de la primera inversión se baja deprisa; después,
  /// subida = 3 × bajada: la escalera converge al 75 % de aciertos (Kaernbach
  /// 1991), a medio camino entre el azar (25 %) y el 100 % en elección entre
  /// 4. Valores concretos: regla propia del prototipo.
  static const double fastDownStep = 0.15;
  static const double downStep = 0.05;
  static const double upStep = 0.15;

  /// Fin tras 8 inversiones; umbral = media de las últimas 6. El CCT usa 11
  /// inversiones (Regan 1994); se acorta para que el bloque de color dure
  /// ≤ 6 min (regla propia).
  static const int reversals = 8;
  static const int averagedReversals = 6;

  /// Fin tras 3 fallos al tope de la gama (el CCT usa 5; regla propia).
  static const int ceilingFails = 3;

  /// Tope de ensayos por escalera, por si no converge (regla propia).
  static const int maxTrials = 40;

  /// Fracción de ensayos de control a saturación máxima (no puntúan).
  static const double controlRate = 0.10;

  /// Límites normales Trivector: protán y deután < 100, tritán < 150
  /// × 10⁻⁴ u′v′ (valores de los desarrolladores del CCT citados por Hasrod y
  /// Rubin 2019; el método es de Regan 1994). Se obtuvieron en monitores
  /// calibrados: en un teléfono son orientativos.
  static const int normalRedGreenLimit = 100;
  static const int normalTritanLimit = 150;

  /// El tipo exige que el eje mayor sea ≥ 2 veces el otro eje rojo-verde
  /// (regla propia, ver documentacion/investigacion_pruebas_validadas.md).
  static const double typeRatio = 2;

  /// Severidad: leve 100–200, moderada 200–400, fuerte > 400 o tope. Análogo
  /// a los grados del HRR (Bailey et al. 2004); regla propia no validada.
  static const int moderateFrom = 200;
  static const int strongFrom = 400;

  /// Tope de cada eje: lo que cabe en sRGB con los 6 niveles de luminancia.
  static int ceilingOf(ConfusionAxis axis) => (maxDelta(axis) * 1e4).floor();
}

/// Una escalera por un eje de confusión.
class CctStaircase {
  CctStaircase(this.axis, {int? ceiling})
    : ceiling = ceiling ?? CctProtocol.ceilingOf(axis) {
    _log = math.log(math.min(CctProtocol.startLevel, this.ceiling)) / math.ln10;
  }

  final ConfusionAxis axis;

  /// Nivel máximo representable, × 10⁻⁴.
  final int ceiling;

  late double _log;
  final List<int> reversalLevels = [];
  int trials = 0;
  int ceilingFails = 0;

  /// Dirección del último cambio: -1 bajó, 1 subió, 0 aún ninguno.
  int _lastMove = 0;

  /// Nivel actual, × 10⁻⁴.
  int get level =>
      math.pow(10, _log).round().clamp(CctProtocol.minLevel, ceiling).toInt();

  bool get atCeiling => ceilingFails >= CctProtocol.ceilingFails;

  bool get done =>
      atCeiling ||
      reversalLevels.length >= CctProtocol.reversals ||
      trials >= CctProtocol.maxTrials;

  /// Umbral × 10⁻⁴: media de las últimas 6 inversiones; el tope si terminó
  /// por fallos al tope; null si aún no terminó.
  int? get threshold {
    if (!done) return null;
    if (atCeiling) return ceiling;
    final last = reversalLevels.reversed
        .take(CctProtocol.averagedReversals)
        .toList();
    if (last.isEmpty) return level;
    return (last.reduce((a, b) => a + b) / last.length).round();
  }

  /// Registra la respuesta al nivel actual.
  void record(bool correct) {
    if (done) return;
    trials++;
    final shown = level;
    if (!correct && shown >= ceiling) ceilingFails++;
    final move = correct ? -1 : 1;
    if (_lastMove != 0 && move != _lastMove) reversalLevels.add(shown);
    final step = correct
        ? (reversalLevels.isEmpty
              ? CctProtocol.fastDownStep
              : CctProtocol.downStep)
        : CctProtocol.upStep;
    _log += move * step;
    final top = math.log(ceiling) / math.ln10;
    final bottom = math.log(CctProtocol.minLevel) / math.ln10;
    _log = _log.clamp(bottom, top).toDouble();
    _lastMove = move;
  }
}

/// Ensayo que hay que mostrar.
class CctTrial {
  const CctTrial({
    required this.axis,
    required this.level,
    required this.gap,
    required this.seed,
    required this.control,
  });
  final ConfusionAxis axis;
  final int level;
  final CctGap gap;
  final int seed;

  /// A saturación máxima del eje mejor visto: no puntúa.
  final bool control;
}

/// Ensayo respondido, para auditar la prueba.
typedef CctRecord = ({CctTrial trial, CctGap? response, bool correct});

/// 3 escaleras intercaladas al azar y ~10 % de controles.
class CctTest {
  CctTest(this._random, {Map<ConfusionAxis, int>? ceilings})
    : staircases = {
        for (final a in ConfusionAxis.values)
          a: CctStaircase(a, ceiling: ceilings?[a]),
      } {
    _next();
  }

  final math.Random _random;
  final Map<ConfusionAxis, CctStaircase> staircases;
  final List<CctRecord> records = [];
  late CctTrial _current;
  bool _lastWasControl = true;

  bool get done => staircases.values.every((s) => s.done);
  CctTrial get current => _current;

  int get controls => records.where((r) => r.trial.control).length;
  int get controlsFailed =>
      records.where((r) => r.trial.control && !r.correct).length;

  /// Respuesta al ensayo actual; null = "No la veo" (cuenta como fallo).
  void answer(CctGap? response) {
    if (done) return;
    final correct = response == _current.gap;
    records.add((trial: _current, response: response, correct: correct));
    if (!_current.control) staircases[_current.axis]!.record(correct);
    if (!done) _next();
  }

  /// Cambia el estímulo actual por otro equivalente (tras una pausa).
  void replaceCurrent() => _current = CctTrial(
    axis: _current.axis,
    level: _current.level,
    gap: CctGap.values[_random.nextInt(4)],
    seed: _random.nextInt(1 << 31),
    control: _current.control,
  );

  void _next() {
    final open = [
      for (final s in staircases.values)
        if (!s.done) s,
    ];
    final gap = CctGap.values[_random.nextInt(4)];
    final seed = _random.nextInt(1 << 31);
    // Control: nunca dos seguidos ni el primero. Usa el eje con el nivel
    // más bajo (el que la persona ve mejor) a su máximo: cualquier tipo de
    // visión del color debería verlo (regla propia).
    if (!_lastWasControl && _random.nextDouble() < CctProtocol.controlRate) {
      final best = staircases.values.reduce(
        (a, b) => a.level <= b.level ? a : b,
      );
      _lastWasControl = true;
      _current = CctTrial(
        axis: best.axis,
        level: best.ceiling,
        gap: gap,
        seed: seed,
        control: true,
      );
      return;
    }
    _lastWasControl = false;
    final s = open[_random.nextInt(open.length)];
    _current = CctTrial(
      axis: s.axis,
      level: s.level,
      gap: gap,
      seed: seed,
      control: false,
    );
  }

  CctResult get result => CctResult(
    protan: staircases[ConfusionAxis.protan]!.threshold ?? 0,
    deutan: staircases[ConfusionAxis.deutan]!.threshold ?? 0,
    tritan: staircases[ConfusionAxis.tritan]!.threshold ?? 0,
    ceilingHit: {
      for (final s in staircases.values)
        if (s.atCeiling) s.axis,
    },
    controls: controls,
    controlsFailed: controlsFailed,
  );
}

/// Umbrales de la prueba adaptativa, × 10⁻⁴ u′v′.
class CctResult {
  const CctResult({
    required this.protan,
    required this.deutan,
    required this.tritan,
    this.ceilingHit = const {},
    this.controls = 0,
    this.controlsFailed = 0,
  });
  final int protan;
  final int deutan;
  final int tritan;

  /// Ejes que terminaron por fallos al tope de la gama.
  final Set<ConfusionAxis> ceilingHit;
  final int controls;
  final int controlsFailed;

  int of(ConfusionAxis axis) => switch (axis) {
    ConfusionAxis.protan => protan,
    ConfusionAxis.deutan => deutan,
    ConfusionAxis.tritan => tritan,
  };

  bool get redGreenAbove =>
      protan >= CctProtocol.normalRedGreenLimit ||
      deutan >= CctProtocol.normalRedGreenLimit;

  /// Tritán ≥ 150 × 10⁻⁴ (fuera del rango normal < 150): señal tritán.
  bool get tritanAbove => tritan >= CctProtocol.normalTritanLimit;

  /// Tipo por el eje rojo-verde con mayor umbral, si supera el límite y es
  /// ≥ 2 veces el otro; si supera el límite sin esa diferencia, sin tipificar.
  /// null = rojo-verde dentro de lo normal.
  ColorType? get type {
    if (!redGreenAbove) return null;
    final (hi, lo, axisType) = protan >= deutan
        ? (protan, deutan, ColorType.protan)
        : (deutan, protan, ColorType.deutan);
    return hi >= CctProtocol.typeRatio * lo ? axisType : ColorType.undetermined;
  }

  /// Severidad por el mayor umbral rojo-verde (regla propia); null si está
  /// dentro de lo normal.
  ColorSeverity? get severity {
    if (!redGreenAbove) return null;
    final hi = math.max(protan, deutan);
    final top =
        ceilingHit.contains(ConfusionAxis.protan) ||
        ceilingHit.contains(ConfusionAxis.deutan);
    if (top || hi > CctProtocol.strongFrom) return ColorSeverity.strong;
    if (hi > CctProtocol.moderateFrom) return ColorSeverity.moderate;
    return ColorSeverity.mild;
  }
}
