import 'dart:math' as math;

import '../../../core/models.dart';
import 'plates.dart';

/// Reglas de la prueba de color.
abstract final class ColorProtocol {
  static const scoredPlates = 21;
  static const classificationPlates = 4;
  static const timeLimit = Duration(seconds: 3);

  /// Votos, sin ninguno en contra, para asignar un tipo.
  static const typeVotes = 3;
}

/// Qué dígito se ve con más claridad en una lámina de clasificación.
enum ClassificationAnswer {
  /// El que pierde el protán.
  protanDigit,

  /// El que pierde el deután.
  deutanDigit,
  both,
  none,
}

/// Ver mejor el dígito deután es un voto protán, y viceversa. Hay tipo con al
/// menos 3 votos de 4 y ninguno contrario; en otro caso no es concluyente.
ColorType classify(List<ClassificationAnswer> answers) {
  int count(ClassificationAnswer a) => answers.where((x) => x == a).length;
  final protan = count(ClassificationAnswer.deutanDigit);
  final deutan = count(ClassificationAnswer.protanDigit);
  const votes = ColorProtocol.typeVotes;
  if (protan >= votes && deutan == 0) return ColorType.protan;
  if (deutan >= votes && protan == 0) return ColorType.deutan;
  return ColorType.undetermined;
}

/// Orden, semillas y puntaje de una prueba. No depende de la interfaz.
class ColorExam {
  ColorExam(this._random)
    : _scored = _buildScored(_random),
      _classification = _buildClassification(_random),
      _practice = _newPractice(_random, _random.nextInt(10));

  final math.Random _random;
  final List<PlateSpec> _scored;
  final List<PlateSpec> _classification;
  PlateSpec _practice;

  int _answered = 0;
  int _correct = 0;
  int _timeouts = 0;
  final List<ClassificationAnswer> _answers = [];

  PlateSpec get practice => _practice;
  List<PlateSpec> get scored => List.unmodifiable(_scored);
  List<PlateSpec> get classification => List.unmodifiable(_classification);

  int get scoredIndex => _answered;
  int get classificationIndex => _answers.length;
  bool get scoredDone => _answered == _scored.length;
  bool get classificationDone => _answers.length == _classification.length;

  /// Registra la lámina puntuable actual; [digit] null = "No veo número".
  void answer(int? digit) {
    if (digit == _scored[_answered].digit) _correct++;
    _answered++;
  }

  /// Sin respuesta a tiempo: cuenta como fallo.
  void timeout() {
    _answered++;
    _timeouts++;
  }

  void classifyCurrent(ClassificationAnswer answer) => _answers.add(answer);

  bool get needsClassification =>
      scoredDone &&
      ColorResult(correct: _correct).outcome == ColorOutcome.redGreenSuspect;

  ColorResult get result => ColorResult(
    correct: _correct,
    total: _scored.length,
    timeouts: _timeouts,
    type: needsClassification ? classify(_answers) : null,
  );

  // Cambian por otra del mismo tipo, con otro dígito, la lámina actual.

  void replacePractice() =>
      _practice = _newPractice(_random, _otherDigit(_random, _practice.digit));

  void replaceScored() {
    final old = _scored[_answered];
    _scored[_answered] = PlateSpec.scored(
      seed: _seed(_random),
      digit: _otherDigit(_random, old.digit),
      palette: old.palette,
      inverted: old.inverted,
    );
  }

  void replaceClassification() {
    final i = _answers.length;
    final old = _classification[i];
    _classification[i] = _newClassification(
      _random,
      _otherDigit(_random, old.digit),
      old.firstOnLeft,
    );
  }

  static int _seed(math.Random random) => random.nextInt(1 << 31);

  static int _otherDigit(math.Random random, int digit) =>
      (digit + 1 + random.nextInt(9)) % 10;

  static PlateSpec _newPractice(math.Random random, int digit) =>
      PlateSpec.practice(seed: _seed(random), digit: digit);

  /// Cada dígito aparece dos veces y uno, al azar, tres.
  static List<PlateSpec> _buildScored(math.Random random) {
    final digits = [for (var d = 0; d < 20; d++) d % 10, random.nextInt(10)]
      ..shuffle(random);
    final styles = [for (var i = 0; i < digits.length; i++) i]..shuffle(random);
    return [
      for (final (i, digit) in digits.indexed)
        PlateSpec.scored(
          seed: _seed(random),
          digit: digit,
          palette: styles[i] % redGreenPalettes.length,
          inverted: styles[i].isOdd,
        ),
    ];
  }

  /// El dígito protán va a la izquierda en la mitad de las láminas.
  static List<PlateSpec> _buildClassification(math.Random random) {
    final left = [
      for (var i = 0; i < ColorProtocol.classificationPlates; i++) i.isEven,
    ]..shuffle(random);
    return [
      for (final l in left) _newClassification(random, random.nextInt(10), l),
    ];
  }

  static PlateSpec _newClassification(
    math.Random random,
    int digit,
    bool firstOnLeft,
  ) => PlateSpec.classification(
    seed: _seed(random),
    digit: digit,
    secondDigit: _otherDigit(random, digit),
    firstOnLeft: firstOnLeft,
  );
}
