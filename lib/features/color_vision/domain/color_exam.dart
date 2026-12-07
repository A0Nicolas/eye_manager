/// Orden, semillas y puntuación de las láminas, y resultado final del bloque
/// de color (láminas + prueba adaptativa). Dart puro.
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import 'cct.dart';
import 'plates.dart';

/// Reglas de las láminas.
abstract final class ColorProtocol {
  static const transformationPlates = 4;
  static const vanishingPlates = 6;
  static const hiddenPlates = 2;
  static const tritanPlates = 2;
  static const classificationPlates = 4;

  static const scoredPlates =
      transformationPlates +
      vanishingPlates +
      hiddenPlates +
      tritanPlates +
      classificationPlates;

  /// Láminas del cribado rojo-verde: todas menos las tritán.
  static const redGreenPlates = scoredPlates - tritanPlates;

  /// 3 s de observación por lámina, como en el manual de Ishihara
  /// (Kanehara), donde la respuesta es hablada.
  static const timeLimit = Duration(seconds: 3);

  /// Tras ocultar la lámina, tiempo para terminar de escribir la respuesta:
  /// escribir con el teclado tarda más que decirla. Regla propia del
  /// prototipo.
  static const answerGrace = Duration(seconds: 4);

  /// Corte rojo-verde: Ishihara puntúa 17 o más de 21 como normal y 13 o
  /// menos como deficiente (Kanehara). Aquí se adapta en proporción a 16
  /// láminas (17/21 ≈ 81 % → 13; 13/21 ≈ 62 % → 10). Regla propia del
  /// prototipo, no validada.
  static const redGreenNormalMin = 13;
  static const redGreenSuspectMax = 10;

  /// Tritán: fallar las 2 láminas tritán es señal (regla propia).
  static const tritanFailsForSignal = 2;

  /// Clasificación: votos de un tipo, sin ninguno del otro, para asignarlo
  /// (regla propia).
  static const typeVotes = 2;

  /// Controles fallados de la prueba adaptativa que obligan a repetir
  /// (regla propia).
  static const maxControlsFailed = 1;
}

/// Lectura de una lámina de clasificación.
enum ClassificationRead {
  /// Las dos cifras: visión normal o defecto leve.
  both,

  /// Solo la cifra que conserva el protán (perdió la protán): voto protán.
  protanOnly,

  /// Solo la cifra que conserva el deután: voto deután.
  deutanOnly,
  none,
}

/// Qué cifras de una lámina de clasificación aparecen en [response] (en su
/// posición si se escribieron 2 cifras).
ClassificationRead readClassification(PlateSpec spec, int? response) {
  if (response == null) return ClassificationRead.none;
  final protanDigit = spec.protanLostDigit;
  final deutanDigit = spec.deutanLostDigit;
  bool sees(int digit, bool left) => response < 10
      ? response == digit
      : (left ? response ~/ 10 : response % 10) == digit;
  final seesProtanDigit = sees(protanDigit, spec.protanLeft);
  final seesDeutanDigit = sees(deutanDigit, !spec.protanLeft);
  return switch ((seesProtanDigit, seesDeutanDigit)) {
    (true, true) => ClassificationRead.both,
    (false, true) => ClassificationRead.protanOnly,
    (true, false) => ClassificationRead.deutanOnly,
    (false, false) => ClassificationRead.none,
  };
}

/// Tipo por las láminas de clasificación: al menos 2 lecturas de una sola
/// cifra del mismo tipo y ninguna del otro.
ColorType classify(List<ClassificationRead> reads) {
  final protan = reads.where((r) => r == ClassificationRead.protanOnly).length;
  final deutan = reads.where((r) => r == ClassificationRead.deutanOnly).length;
  const votes = ColorProtocol.typeVotes;
  if (protan >= votes && deutan == 0) return ColorType.protan;
  if (deutan >= votes && protan == 0) return ColorType.deutan;
  return ColorType.undetermined;
}

/// Resumen de las láminas.
class PlateSummary {
  const PlateSummary({
    required this.scores,
    required this.timeouts,
    required this.reads,
  });
  final Map<ColorPlateGroup, PlateScore> scores;
  final int timeouts;
  final List<ClassificationRead> reads;

  int get redGreenCorrect => [
    for (final MapEntry(:key, :value) in scores.entries)
      if (key != ColorPlateGroup.tritan) value.correct,
  ].fold(0, (a, b) => a + b);

  int get redGreenTotal => [
    for (final MapEntry(:key, :value) in scores.entries)
      if (key != ColorPlateGroup.tritan) value.total,
  ].fold(0, (a, b) => a + b);

  ColorOutcome get redGreenVerdict =>
      redGreenCorrect >= ColorProtocol.redGreenNormalMin
      ? ColorOutcome.normal
      : redGreenCorrect <= ColorProtocol.redGreenSuspectMax
      ? ColorOutcome.redGreenSuspect
      : ColorOutcome.repeat;

  bool get tritanSignal {
    final t = scores[ColorPlateGroup.tritan];
    return t != null &&
        t.total - t.correct >= ColorProtocol.tritanFailsForSignal;
  }

  /// Lecturas de una sola cifra: la regla de Ishihara las toma como defecto
  /// fuerte; leer ambas con un fallo de cribado, como leve.
  int get singleReads => reads
      .where(
        (r) =>
            r == ClassificationRead.protanOnly ||
            r == ClassificationRead.deutanOnly,
      )
      .length;
}

/// Resultado del bloque de color (regla propia del prototipo):
/// - Sospecha rojo-verde si la prueba adaptativa supera el límite con
///   severidad moderada o fuerte, o si lo supera y las láminas también fallan.
/// - Repetir si láminas y prueba adaptativa no coinciden, si las láminas
///   quedan en la zona intermedia o si se falló más de 1 control.
/// - Sospecha tritán si el umbral tritán supera 150 × 10⁻⁴ (o, sin prueba
///   adaptativa, si se fallan las 2 láminas tritán) y no hay sospecha
///   rojo-verde.
/// El tipo y la severidad vienen de la prueba adaptativa; si no los da, de las
/// láminas de clasificación.
ColorResult colorResultOf(PlateSummary plates, CctResult? cct) {
  final plateVerdict = plates.redGreenVerdict;
  final platesSuspect = plateVerdict == ColorOutcome.redGreenSuspect;
  final cctRg = cct?.redGreenAbove ?? false;
  final cctSeverity = cct?.severity;
  final unreliable =
      (cct?.controlsFailed ?? 0) > ColorProtocol.maxControlsFailed;

  final ColorOutcome outcome;
  if (cct == null) {
    outcome = platesSuspect
        ? ColorOutcome.redGreenSuspect
        // Sin prueba de anillos, fallar las láminas tritán (regla propia)
        // no basta para derivar: se pide repetir.
        : plates.tritanSignal && plateVerdict == ColorOutcome.normal
        ? ColorOutcome.repeat
        : plateVerdict;
  } else if (unreliable) {
    outcome = ColorOutcome.repeat;
  } else if ((cctRg && platesSuspect) ||
      cctSeverity == ColorSeverity.moderate ||
      cctSeverity == ColorSeverity.strong) {
    outcome = ColorOutcome.redGreenSuspect;
  } else if (cctRg || plateVerdict != ColorOutcome.normal) {
    outcome = ColorOutcome.repeat;
  } else if (cct.tritanAbove) {
    outcome = ColorOutcome.tritanSuspect;
  } else if (plates.tritanSignal) {
    outcome = ColorOutcome.repeat;
  } else {
    outcome = ColorOutcome.normal;
  }

  final suspect = outcome == ColorOutcome.redGreenSuspect;
  final cctType = cct?.type;
  final plateType = classify(plates.reads);
  final type = !suspect
      ? null
      : cctType != null && cctType != ColorType.undetermined
      ? cctType
      : plateType;
  final severity = !suspect
      ? null
      : cctSeverity ??
            (plates.singleReads >= ColorProtocol.typeVotes
                ? ColorSeverity.strong
                : ColorSeverity.mild);

  return ColorResult(
    correct: plates.redGreenCorrect,
    total: plates.redGreenTotal,
    timeouts: plates.timeouts,
    type: type,
    severity: severity,
    outcome: outcome,
    plateScores: plates.scores,
    cct: cct == null
        ? null
        : CctThresholds(
            protan: cct.protan,
            deutan: cct.deutan,
            tritan: cct.tritan,
          ),
    cctType: cctType,
    cctControls: cct?.controls ?? 0,
    cctControlsFailed: cct?.controlsFailed ?? 0,
  );
}

ColorPlateGroup groupOf(PlateKind kind) => switch (kind) {
  PlateKind.transformation => ColorPlateGroup.transformation,
  PlateKind.vanishing => ColorPlateGroup.vanishing,
  PlateKind.hidden => ColorPlateGroup.hidden,
  PlateKind.tritan => ColorPlateGroup.tritan,
  PlateKind.classification => ColorPlateGroup.classification,
  PlateKind.demo => throw ArgumentError('La demostración no puntúa'),
};

/// Parejas de la transformación (normal, rojo-verde): cifras distintas que
/// comparten parte del trazo, como 6/5 o 3/5 en Ishihara.
const transformationPairs = [
  (6, 5),
  (3, 5),
  (5, 2),
  (7, 1),
  (8, 3),
  (9, 4),
  (2, 7),
  (4, 1),
];

/// Orden, semillas y puntaje de las láminas. No depende de la interfaz.
class ColorExam {
  ColorExam(this._random)
    : _scored = _build(_random),
      _demo = _newDemo(_random, null);

  final math.Random _random;
  final List<PlateSpec> _scored;
  PlateSpec _demo;

  final List<int?> _responses = [];
  final List<bool> _timedOut = [];

  PlateSpec get demo => _demo;
  List<PlateSpec> get scored => List.unmodifiable(_scored);
  int get index => _responses.length;
  bool get done => _responses.length == _scored.length;
  PlateSpec get current => _scored[index];

  /// Registra la lámina actual; [number] null = "No veo número".
  void answer(int? number) {
    _responses.add(number);
    _timedOut.add(false);
  }

  /// Sin respuesta a tiempo: cuenta como fallo.
  void timeout() {
    _responses.add(null);
    _timedOut.add(true);
  }

  /// ¿Coincide con la respuesta de la visión normal? Sin respuesta a tiempo
  /// siempre es fallo, también en el dígito oculto.
  static bool isCorrect(PlateSpec spec, int? response, bool timedOut) =>
      !timedOut && response == spec.normalAnswer;

  PlateSummary get summary {
    final scores = <ColorPlateGroup, PlateScore>{};
    final reads = <ClassificationRead>[];
    for (final (i, spec) in _scored.indexed) {
      final g = groupOf(spec.kind);
      final old = scores[g] ?? (correct: 0, total: 0);
      final answered = i < _responses.length;
      final ok = answered && isCorrect(spec, _responses[i], _timedOut[i]);
      scores[g] = (correct: old.correct + (ok ? 1 : 0), total: old.total + 1);
      if (spec.kind == PlateKind.classification) {
        reads.add(
          answered && !_timedOut[i]
              ? readClassification(spec, _responses[i])
              : ClassificationRead.none,
        );
      }
    }
    return PlateSummary(
      scores: scores,
      timeouts: _timedOut.where((t) => t).length,
      reads: reads,
    );
  }

  /// Cambia la demostración por otra con otro número.
  void replaceDemo() => _demo = _newDemo(_random, _demo.number);

  /// Cambia la lámina actual por otra del mismo tipo y nivel, con otro número.
  void replaceCurrent() {
    final old = _scored[index];
    final seed = _seed(_random);
    _scored[index] = switch (old.kind) {
      PlateKind.transformation => () {
        final pairs = transformationPairs
            .where((p) => p.$1 != old.number)
            .toList();
        final (a, b) = pairs[_random.nextInt(pairs.length)];
        return PlateSpec.transformation(seed: seed, number: a, altNumber: b);
      }(),
      PlateKind.vanishing => PlateSpec.vanishing(
        seed: seed,
        number: _otherNumber(_random, old.number),
        delta: old.delta,
      ),
      PlateKind.hidden => PlateSpec.hidden(
        seed: seed,
        number: _otherNumber(_random, old.number),
      ),
      PlateKind.tritan => PlateSpec.tritan(
        seed: seed,
        number: _otherNumber(_random, old.number),
        delta: old.delta,
      ),
      PlateKind.classification => PlateSpec.classification(
        seed: seed,
        number: _otherNumber(_random, old.number),
        protanLeft: old.protanLeft,
      ),
      PlateKind.demo => old,
    };
  }

  static int _seed(math.Random random) => random.nextInt(1 << 31);

  /// Número de 1 cifra (1..9) o de 2 cifras distintas sin cero (12..98).
  static int _number(math.Random random, int slots) {
    if (slots == 1) return 1 + random.nextInt(9);
    final tens = 1 + random.nextInt(9);
    final units = 1 + (tens + random.nextInt(8)) % 9;
    return tens * 10 + units;
  }

  /// Otro número con las mismas cifras.
  static int _otherNumber(math.Random random, int old) {
    final slots = old >= 10 ? 2 : 1;
    while (true) {
      final n = _number(random, slots);
      if (n != old) return n;
    }
  }

  static PlateSpec _newDemo(math.Random random, int? old) {
    var n = _number(random, 2);
    while (n == old) {
      n = _number(random, 2);
    }
    return PlateSpec.demo(seed: _seed(random), number: n);
  }

  /// 14 láminas de cribado al azar y, al final, las 4 de clasificación
  /// (como en Ishihara, donde la clasificación va después).
  static List<PlateSpec> _build(math.Random random) {
    final pairs = [...transformationPairs]..shuffle(random);
    // Mitad de 1 cifra y mitad de 2; los dos niveles, por igual.
    final vanishing = [
      for (var i = 0; i < ColorProtocol.vanishingPlates; i++)
        (i.isEven ? 1 : 2, i < 3 ? strongVanishingDelta : weakVanishingDelta),
    ];
    final screening = [
      for (final (a, b) in pairs.take(ColorProtocol.transformationPlates))
        PlateSpec.transformation(seed: _seed(random), number: a, altNumber: b),
      for (final (slots, delta) in vanishing)
        PlateSpec.vanishing(
          seed: _seed(random),
          number: _number(random, slots),
          delta: delta,
        ),
      for (var i = 0; i < ColorProtocol.hiddenPlates; i++)
        PlateSpec.hidden(seed: _seed(random), number: _number(random, 1)),
      PlateSpec.tritan(
        seed: _seed(random),
        number: _number(random, 1),
        delta: strongTritanDelta,
      ),
      PlateSpec.tritan(
        seed: _seed(random),
        number: _number(random, 2),
        delta: weakTritanDelta,
      ),
    ]..shuffle(random);
    final left = [
      for (var i = 0; i < ColorProtocol.classificationPlates; i++) i.isEven,
    ]..shuffle(random);
    return [
      ...screening,
      for (final l in left)
        PlateSpec.classification(
          seed: _seed(random),
          number: _number(random, 2),
          protanLeft: l,
        ),
    ];
  }
}
