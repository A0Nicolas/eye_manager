/// Preguntas previas y cuestionario CVS-Q (Dart puro).
///
/// CVS-Q: Seguí MM, Cabrero-García J, Crespo A, Verdú J, Ronda E. A reliable
/// and valid questionnaire was developed to measure computer vision syndrome
/// at the workplace. J Clin Epidemiol. 2015;68(6):662-73.
/// doi:10.1016/j.jclinepi.2015.01.015. Ítems, opciones, recodificación y
/// corte verificados con el manuscrito aceptado
/// (docs/contexto/CVS-Q_Segui_2015_resumen.md).
///
/// Limitaciones:
/// - La redacción española de los ítems es una traducción del texto inglés
///   del artículo: la redacción original en español no estaba disponible.
/// - El cuestionario tiene derechos de autor (©): se usa con cita para un
///   proyecto académico; publicarlo requeriría pedir permiso a los autores.
library;

import '../../../core/models.dart';

export '../../../core/models.dart'
    show AgeRange, CvsqAnswer, CvsqFrequency, CvsqIntensity;

/// Los 16 síntomas, en el orden del artículo. Al lado de cada uno, su texto en
/// inglés tal como aparece en el artículo.
const cvsqItems = [
  'Ardor', // Burning
  'Picor', // Itching
  'Sensación de cuerpo extraño', // Feeling of a foreign body
  'Lagrimeo', // Tearing
  'Parpadeo excesivo', // Excessive blinking
  'Enrojecimiento ocular', // Eye redness
  'Dolor ocular', // Eye pain
  'Pesadez de párpados', // Heavy eyelids
  'Sequedad', // Dryness
  'Visión borrosa', // Blurred vision
  'Visión doble', // Double vision
  'Dificultad al enfocar de cerca', // Difficulty focusing for near vision
  'Aumento de la sensibilidad a la luz', // Increased sensitivity to light
  'Halos de colores alrededor de los objetos', // Coloured halos around objects
  'Sensación de ver peor', // Feeling that sight is worsening
  'Dolor de cabeza', // Headache
];

/// Corte del CVS-Q: 6 o más (Seguí et al. 2015; sensibilidad 75,0 %,
/// especificidad 70,2 %, CCI test-retest 0,802).
const int cvsqCutoff = 6;

/// Puntaje máximo: 16 ítems × 2. Sale de la regla de puntuación; el artículo
/// solo informa el rango observado en el piloto (0 a 24).
const int cvsqMaxScore = 32;

/// Puntaje de un ítem: frecuencia × intensidad recodificado
/// 0 → 0, 1 o 2 → 1, 4 → 2 (Seguí et al. 2015).
int cvsqItemScore(CvsqAnswer a) {
  if (a.frequency == CvsqFrequency.never) return 0;
  final intensity = a.intensity;
  if (intensity == null) {
    throw ArgumentError.value(a, 'a', 'falta la intensidad');
  }
  return switch (a.frequency.code * intensity.code) {
    1 || 2 => 1,
    4 => 2,
    final p => throw StateError('producto imposible: $p'),
  };
}

/// Puntaje total: suma de los 16 ítems recodificados, 0..[cvsqMaxScore].
int cvsqScore(List<CvsqAnswer> answers) {
  if (answers.length != cvsqItems.length) {
    throw ArgumentError.value(answers.length, 'answers', 'deben ser 16');
  }
  return answers.fold(0, (s, a) => s + cvsqItemScore(a));
}

bool cvsqPositive(int score) => score >= cvsqCutoff;

/// Resultado del cuestionario a partir de las respuestas.
QuestionnaireResult questionnaireResult({
  required AgeRange ageRange,
  required bool wearsCorrection,
  required bool? correctionOn,
  required List<CvsqAnswer> answers,
}) {
  final score = cvsqScore(answers);
  return QuestionnaireResult(
    ageRange: ageRange,
    wearsCorrection: wearsCorrection,
    correctionOn: wearsCorrection ? correctionOn : null,
    answers: List.unmodifiable(answers),
    score: score,
    positive: cvsqPositive(score),
  );
}
