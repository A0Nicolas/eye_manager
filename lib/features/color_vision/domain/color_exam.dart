/// Catálogo, orden y registro de las láminas de la fase 3, y resultado final
/// del bloque de color. Dart puro.
///
/// Orden: demostración → cribado con números (5) → práctica de la escalera →
/// escalera de saturación (10 rojo-verde + 6 tritán mezcladas, con 2 láminas
/// en blanco intercaladas).
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import 'color_profile.dart';
import 'plates.dart';

/// Reglas del catálogo y de los tiempos.
abstract final class ColorProtocol {
  /// Cribado con números: 3 de desaparición (2 con Δ 0,060 y 1 con 0,030) y
  /// 2 de transformación (plan de la fase 3; tipos de Ishihara, Kanehara).
  static const vanishingDeltas = [
    strongVanishingDelta,
    strongVanishingDelta,
    weakVanishingDelta,
  ];
  static const transformationPlates = 2;
  static const screeningPlates = 5;

  /// Escalera rojo-verde: 2 láminas por nivel (L1..L5), cada una con una
  /// figura protán y otra deután (HRR: 2 símbolos por lámina; Bailey 2004).
  static const redGreenPlatesPerLevel = 2;

  /// Escalera tritán: niveles de cada lámina (T1 y T4 por duplicado).
  static const tritanLevels = [1, 1, 2, 3, 4, 4];

  /// Láminas en blanco (la lámina 4 del HRR, vacía, detecta respuestas por
  /// memoria o al azar).
  static const blankPlates = 2;

  static const ladderPlates =
      5 * redGreenPlatesPerLevel + 6 + blankPlates; // 18

  /// Láminas que responde el estudiante (sin las prácticas).
  static const totalPlates = screeningPlates + ladderPlates; // 23

  /// Figuras de color puntuables de la escalera: 2 por lámina RG + 1 por
  /// lámina tritán.
  static const ladderColorFigures = 5 * redGreenPlatesPerLevel * 2 + 6; // 26

  /// Ítems puntuables de [ColorResult.correct]/[ColorResult.total].
  static const scoredItems = screeningPlates + ladderColorFigures; // 31

  /// Cribado: 3 s de observación por lámina, como en el manual de Ishihara
  /// (Kanehara), donde la respuesta es hablada.
  static const timeLimit = Duration(seconds: 3);

  /// Cribado: tras ocultar la lámina, tiempo para terminar de escribir.
  /// Regla propia del prototipo.
  static const answerGrace = Duration(seconds: 4);

  /// Escalera: 5 s de observación (hay que revisar 4 cuadrantes) y 4 s más
  /// para terminar de tocar. Regla propia del prototipo.
  static const ladderTimeLimit = Duration(seconds: 5);
  static const ladderAnswerGrace = Duration(seconds: 4);
}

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

/// Resultado del bloque de color a partir de las respuestas crudas. El
/// resultado, el tipo y el grado salen del perfil ([profileOfRecords]); se
/// copian en los campos antiguos de [ColorResult] por compatibilidad.
ColorResult colorResultOf(List<PlateRecord> records) {
  final p = profileOfRecords(records);
  var correct = 0, total = 0, timeouts = 0;
  final scores = <ColorPlateGroup, PlateScore>{};
  for (final r in records) {
    if (r.timedOut) timeouts++;
    switch (r.kind) {
      case PlateRecordKind.vanishing || PlateRecordKind.transformation:
        final ok = !r.timedOut && r.response == r.number;
        total++;
        if (ok) correct++;
        final g = r.kind == PlateRecordKind.vanishing
            ? ColorPlateGroup.vanishing
            : ColorPlateGroup.transformation;
        final old = scores[g] ?? (correct: 0, total: 0);
        scores[g] = (correct: old.correct + (ok ? 1 : 0), total: old.total + 1);
      case PlateRecordKind.redGreenLadder || PlateRecordKind.tritanLadder:
        for (final f in r.figures) {
          if (f.axis == PlateAxis.achromatic) continue;
          total++;
          if (r.saw(f)) correct++;
        }
      case PlateRecordKind.blank:
        break;
    }
  }
  final suspect = p.outcome == ColorOutcome.redGreenSuspect;
  return ColorResult(
    correct: correct,
    total: total,
    timeouts: timeouts,
    type: !suspect
        ? null
        : switch (p.type) {
            ColorProfileType.protan => ColorType.protan,
            ColorProfileType.deutan => ColorType.deutan,
            _ => ColorType.undetermined,
          },
    severity: suspect ? p.grade : null,
    outcome: p.outcome,
    plateScores: scores,
    records: List.unmodifiable(records),
  );
}

/// Orden, semillas y registro de las láminas. No depende de la interfaz.
class ColorExam {
  ColorExam(this._random)
    : _items = _build(_random),
      _demo = _newDemo(_random, null) {
    _ladderDemo = _newLadderDemo(_random);
  }

  final math.Random _random;
  final List<PlateSpec> _items;
  PlateSpec _demo;
  late PlateSpec _ladderDemo;
  final List<PlateRecord> _records = [];

  /// Demostración del cribado (no puntúa).
  PlateSpec get demo => _demo;

  /// Práctica de la escalera (no puntúa).
  PlateSpec get ladderDemo => _ladderDemo;

  /// Láminas que se registran, en orden: cribado y escalera.
  List<PlateSpec> get items => List.unmodifiable(_items);
  int get index => _records.length;
  bool get done => index == _items.length;
  PlateSpec get current => _items[index];

  /// ¿Terminó el cribado con números? (la siguiente es de la escalera).
  bool get screeningDone => index >= ColorProtocol.screeningPlates;

  /// Número de lámina dentro de su bloque (1..5 o 1..18).
  int get blockIndex =>
      screeningDone ? index - ColorProtocol.screeningPlates + 1 : index + 1;

  List<PlateRecord> get records => List.unmodifiable(_records);

  /// Cribado: número escrito; null = "No veo número".
  void answerNumber(int? number, {int rtMs = 0}) =>
      _records.add(_record(current, response: number, rtMs: rtMs));

  /// Escalera: cuadrantes tocados; vacío = "No veo ninguna".
  void answerTaps(Set<int> tapped, {int rtMs = 0}) => _records.add(
    _record(current, tapped: Set.unmodifiable(tapped), rtMs: rtMs),
  );

  /// Sin respuesta a tiempo: cuenta como fallo.
  void timeout({int rtMs = 0}) =>
      _records.add(_record(current, timedOut: true, rtMs: rtMs));

  ColorResult get result => colorResultOf(_records);

  static PlateRecord _record(
    PlateSpec spec, {
    int? response,
    Set<int> tapped = const {},
    bool timedOut = false,
    int rtMs = 0,
  }) => PlateRecord(
    kind: switch (spec.kind) {
      PlateKind.vanishing => PlateRecordKind.vanishing,
      PlateKind.transformation => PlateRecordKind.transformation,
      PlateKind.redGreenLadder => PlateRecordKind.redGreenLadder,
      PlateKind.tritanLadder => PlateRecordKind.tritanLadder,
      PlateKind.blank => PlateRecordKind.blank,
      PlateKind.demo ||
      PlateKind.ladderDemo => throw ArgumentError('La práctica no se registra'),
    },
    number: spec.kind.quadrants ? null : spec.number,
    altNumber: spec.altNumber,
    level: spec.level,
    deltaUv: spec.delta,
    figures: [for (final f in spec.figures) f.record],
    response: timedOut ? null : response,
    tapped: timedOut ? const {} : tapped,
    timedOut: timedOut,
    rtMs: rtMs,
  );

  /// Cambia la demostración por otra con otro número.
  void replaceDemo() => _demo = _newDemo(_random, _demo.number);

  /// Cambia la práctica de la escalera por otra.
  void replaceLadderDemo() => _ladderDemo = _newLadderDemo(_random);

  /// Cambia la lámina actual por otra del mismo tipo y nivel: otro número
  /// en el cribado; otros cuadrantes y formas en la escalera.
  void replaceCurrent() {
    final old = _items[index];
    final seed = _seed(_random);
    _items[index] = switch (old.kind) {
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
      PlateKind.redGreenLadder || PlateKind.tritanLadder => PlateSpec.ladder(
        kind: old.kind,
        seed: seed,
        level: old.level!,
        delta: old.delta,
        figures: _place(_random, [
          for (final f in old.figures) (f.axis, f.side),
        ], avoid: old.occupied),
      ),
      PlateKind.blank => PlateSpec.blank(seed: seed),
      PlateKind.demo || PlateKind.ladderDemo => old,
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

  static PlateSpec _newLadderDemo(math.Random random) => PlateSpec.ladderDemo(
    seed: _seed(random),
    figures: _place(random, const [
      (PlateAxis.achromatic, reddish),
      (PlateAxis.achromatic, reddish),
    ]),
  );

  /// Figuras en cuadrantes distintos al azar, con formas distintas. Con
  /// [avoid], los cuadrantes cambian (la lámina vista no se repite igual).
  static List<PlateFigure> _place(
    math.Random random,
    List<(PlateAxis, int)> figures, {
    Set<int> avoid = const {},
  }) {
    List<int> quadrants;
    do {
      quadrants = [0, 1, 2, 3]..shuffle(random);
    } while (avoid.isNotEmpty &&
        quadrants.take(figures.length).toSet().containsAll(avoid));
    final shapes = [...FigureShape.values]..shuffle(random);
    return [
      for (final (i, (axis, side)) in figures.indexed)
        PlateFigure(
          quadrant: quadrants[i],
          axis: axis,
          shape: shapes[i],
          side: side,
        ),
    ];
  }

  static List<PlateSpec> _build(math.Random random) {
    // Cribado: 3 desaparición (1 o 2 cifras) y 2 transformación, al azar.
    final pairs = [...transformationPairs]..shuffle(random);
    final screening = <PlateSpec>[
      for (final (i, delta) in ColorProtocol.vanishingDeltas.indexed)
        PlateSpec.vanishing(
          seed: _seed(random),
          number: _number(random, i.isEven ? 2 : 1),
          delta: delta,
        ),
      for (final (a, b) in pairs.take(ColorProtocol.transformationPlates))
        PlateSpec.transformation(seed: _seed(random), number: a, altNumber: b),
    ]..shuffle(random);

    // Escalera rojo-verde: en cada nivel, la primera lámina lleva la figura
    // protán rojiza y la deután verdosa, y la segunda al revés (lado
    // alterno, como KAMS). Si el lado verdoso no cabe en sRGB, ambas van
    // por el rojizo (ver [redGreenLadder]).
    final ladder = <PlateSpec>[
      for (final (k, level) in redGreenLadder.indexed)
        for (var j = 0; j < ColorProtocol.redGreenPlatesPerLevel; j++)
          PlateSpec.ladder(
            kind: PlateKind.redGreenLadder,
            seed: _seed(random),
            level: k + 1,
            delta: level.delta,
            figures: _place(random, [
              (
                PlateAxis.protan,
                level.alternates && j.isOdd ? greenish : reddish,
              ),
              (
                PlateAxis.deutan,
                level.alternates && j.isEven ? greenish : reddish,
              ),
            ]),
          ),
      for (final (j, t) in ColorProtocol.tritanLevels.indexed)
        PlateSpec.ladder(
          kind: PlateKind.tritanLadder,
          seed: _seed(random),
          level: t,
          delta: tritanLadder[t - 1].delta,
          figures: _place(random, [
            (
              PlateAxis.tritan,
              tritanLadder[t - 1].alternates && j.isOdd ? greenish : reddish,
            ),
            (PlateAxis.achromatic, reddish),
          ]),
        ),
    ]..shuffle(random);
    // Láminas en blanco intercaladas: una en el primer tramo y otra en el
    // segundo, nunca al principio ni al final.
    ladder.insert(3 + random.nextInt(5), PlateSpec.blank(seed: _seed(random)));
    ladder.insert(10 + random.nextInt(6), PlateSpec.blank(seed: _seed(random)));
    return [...screening, ...ladder];
  }
}
