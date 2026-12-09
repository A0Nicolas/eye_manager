/// Textos del resultado compartidos por la pantalla, el PDF y el CSV (Dart
/// puro).
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import '../../acuity/domain/acuity.dart' as acuity_domain;
import '../../questionnaire/domain/cvsq.dart';
import '../../refraction/domain/refraction.dart';
import '../../interpretation/domain/interpretation.dart';

/// Equivalente Snellen de una agudeza en centésimas: valores normalizados de
/// la escala en las líneas enteras (0,0 a 1,0) y 20 × 10^LogMAR en el resto.
String snellen(int? centi) {
  if (centi == null) return 'peor que 20/200';
  if (centi >= 0 && centi <= 100 && centi % 10 == 0) {
    return acuity_domain.snellen(centi ~/ 10);
  }
  return '20/${(20 * math.pow(10, centi / 100)).round()}';
}

/// LogMAR con coma decimal; null = peor que 1,0.
String logMar(int? centi) => centi == null
    ? 'peor que 1,0'
    : (centi / 100).toStringAsFixed(2).replaceAll('.', ',');

String lowerFirst(String s) => s[0].toLowerCase() + s.substring(1);

String _two(int n) => '$n'.padLeft(2, '0');

String formatDate(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:'
    '${_two(d.minute)}';

/// Solo depende de la agudeza: el dial y la duocromática son orientativos.
String eyeHeadline(EyeFindings f) => switch (f.acuity) {
  AcuityStatus.notMeasured => 'Agudeza no medida',
  AcuityStatus.normal => 'Agudeza normal',
  AcuityStatus.borderline => 'Agudeza dentro del criterio, cerca del límite',
  AcuityStatus.reduced => 'Agudeza reducida',
};

/// Motivo de derivación por agudeza, con el valor y el umbral.
String _reducedReason(EyeFindings f) =>
    '${f.eye.label}: agudeza de cerca LogMAR ${logMar(f.logMarCenti)}, '
    'peor que 0,3';

/// Nota del tramo 0,2–0,3: no deriva según la RACGP, pero se informa.
String borderlineNote(EyeFindings f) =>
    '${f.eye.label}: LogMAR ${logMar(f.logMarCenti)} está dentro del criterio '
    'de tamizaje (se deriva solo si es peor que 0,3), aunque es algo menor que '
    'lo habitual. Si notas molestias o visión borrosa, consulta a un '
    'optómetra.';

/// Señales orientativas del dial y la duocromática de un ojo, o null.
String? signsText(EyeFindings f) => f.signs.isEmpty
    ? null
    : 'Dato orientativo: ${f.signs.map((s) => s.label).join('; ')}. No cambia '
          'la recomendación.';

String colorHeadline(ColorFindings c) => switch (c.outcome) {
  ColorOutcome.normal => 'Visión del color normal',
  ColorOutcome.repeat => 'Conviene repetir la prueba de color',
  ColorOutcome.redGreenSuspect => 'Sospecha de dificultad rojo-verde',
  ColorOutcome.tritanSuspect => 'Señal de dificultad azul-amarillo (tritán)',
};

String severityLabel(ColorSeverity s) => switch (s) {
  ColorSeverity.mild => 'Grado orientativo: leve',
  ColorSeverity.moderate => 'Grado orientativo: moderado',
  ColorSeverity.strong => 'Grado orientativo: fuerte',
};

String typeLabel(ColorType t) => switch (t) {
  ColorType.protan => 'Sospecha de tipo protán',
  ColorType.deutan => 'Sospecha de tipo deután',
  ColorType.undetermined => 'Tipo no determinado',
};

/// Etiqueta de la duocromática en el resultado y el reporte.
const duochromeLabel = 'Balance de enfoque de cerca (experimental)';

/// Dial: señal de astigmatismo moderado o alto si se eligió de forma
/// constante el mismo grupo (2 de 3 en ±15°). No se muestra el eje: en
/// pantalla, sin niebla, no es fiable (Su et al. 2025); queda en el CSV.
String dialText(RefractionResult? r) {
  if (r == null || r.dialMeridians.isEmpty) return 'No realizada';
  final n = r.dialMeridians.length;
  final c = r.dialConsistency;
  if (r.axisDeg != null) {
    return 'Señal de astigmatismo moderado o alto: mismo grupo $c de $n '
        'veces';
  }
  final equal = r.dialMeridians.where((m) => m == null).length;
  if (n == 1) {
    return equal == 1
        ? 'Todas las líneas iguales (una sola respuesta)'
        : 'Un grupo más negro (una sola respuesta)';
  }
  return equal >= dialSignalAgreement
      ? 'Todas las líneas iguales ($equal de $n veces)'
      : 'Sin un grupo constante';
}

/// Duocromática (balance de enfoque de cerca, experimental): color más
/// nítido si fue constante. Nunca cambia la recomendación.
String duochromeText(RefractionResult? r) {
  if (r == null || r.duochromeAnswers.isEmpty) return 'No realizada';
  final n = r.duochromeAnswers.length;
  final c = r.duoConsistency;
  if (n == 1) {
    return '${switch (r.duochromeAnswers.single) {
      DuochromeAnswer.red => 'Más nítido en rojo',
      DuochromeAnswer.green => 'Más nítido en verde',
      DuochromeAnswer.equal => 'Igual en ambos',
    }} (una sola respuesta)';
  }
  return switch (r.duochrome) {
    DuochromeAnswer.red => 'Más nítido en rojo ($c de $n veces)',
    DuochromeAnswer.green => 'Más nítido en verde ($c de $n veces)',
    _
        when r.duochromeAnswers
                .where((a) => a == DuochromeAnswer.equal)
                .length >=
            duoSignalAgreement =>
      'Igual en ambos ($c de $n veces)',
    _ => 'Sin una respuesta constante',
  };
}

String recommendationLabel(Interpretation i) => !i.valid
    ? 'No válido'
    : switch (i.recommendation) {
        Recommendation.refer => 'Derivar',
        Recommendation.repeat => 'Repetir',
        Recommendation.noFindings => 'Sin señales',
      };

/// Motivos de la recomendación, uno por línea.
List<String> recommendationReasons(Interpretation i) => [
  for (final e in i.eyes.values) ...[
    if (e.acuityReferral) _reducedReason(e),
    if (e.contrastReferral)
      '${e.eye.label}: sensibilidad al contraste ${logCs(e.logCsCenti)}, '
          'menor que 1,50',
    if (e.contrast == ContrastStatus.noScore)
      '${e.eye.label}: la prueba de contraste no se completó',
  ],
  if (i.interocularReferral)
    'Diferencia entre ojos de ${logMar(i.interocularCenti)} LogMAR '
        '(2 líneas o más)',
  if (i.color case final c? when c.outcome != ColorOutcome.normal)
    'Color: ${lowerFirst(colorHeadline(c))}',
  if (i.reliability == Reliability.low)
    'Confiabilidad baja: conviene repetir la evaluación',
];

/// Notas que acompañan a la recomendación sin cambiarla.
List<String> recommendationNotes(Interpretation i) => [
  for (final e in i.eyes.values)
    if (e.borderlineNote) borderlineNote(e),
  for (final e in i.eyes.values)
    if (e.contrast == ContrastStatus.doubtful) contrastDoubtfulNote(e),
];

/// logCS con coma decimal; null = sin puntaje.
String logCs(int? centi) => centi == null
    ? 'sin puntaje'
    : (centi / 100).toStringAsFixed(2).replaceAll('.', ',');

/// Valor del contraste para mostrar: "≥ 1,95" si llegó al techo.
String contrastValue(EyeFindings f) =>
    '${f.contrastAtCeiling ? '≥ ' : ''}${logCs(f.logCsCenti)}';

String contrastHeadline(EyeFindings f) => switch (f.contrast) {
  ContrastStatus.notMeasured => 'Contraste no medido',
  ContrastStatus.normal => 'Contraste normal',
  ContrastStatus.doubtful => 'Contraste algo bajo',
  ContrastStatus.reduced => 'Contraste reducido',
  ContrastStatus.noScore => 'Contraste sin completar',
};

/// Referencia que acompaña al valor de contraste.
/// Referencia para el estudiante, sin citas: las fuentes van en la página
/// técnica del PDF (Elliott, Sanderson y Conkey 1990; Leat 1999).
const contrastReference =
    'Lo habitual en jóvenes es 1,80 o más. Por debajo de 1,50 conviene que '
    'lo revise un profesional.';

/// Limitaciones en lenguaje simple para el estudiante (pantalla de resultado
/// y página 1 del PDF). Las detalladas, con fuentes, van en la página 2.
const studentLimitations = [
  'Es un tamizaje hecho con el teléfono: orienta, pero no reemplaza un '
      'examen completo de la vista.',
  'Se hace a 40 cm: no mide bien la visión de lejos, así que una miopía '
      'leve puede pasar sin notarse.',
  'La pantalla del teléfono no es un equipo clínico: los valores de '
      'contraste y de color son aproximados.',
];

String contrastDoubtfulNote(EyeFindings f) =>
    '${f.eye.label}: contraste ${logCs(f.logCsCenti)}, por debajo de lo '
    'habitual en jóvenes (1,80 o más) pero sobre el corte de derivación '
    '(1,50). Si notas que ves "lavado" o con poco contraste, coméntalo con '
    'un optómetra.';

/// Síntomas al usar pantallas (CVS-Q). Evita "síndrome": no es un diagnóstico.
String cvsqHeadline(QuestionnaireResult q) => q.positive
    ? 'Molestias frecuentes al usar pantallas'
    : 'Pocas molestias al usar pantallas';

String cvsqScoreText(QuestionnaireResult q) =>
    'Puntaje ${q.score} de $cvsqMaxScore (desde $cvsqCutoff se consideran '
    'frecuentes)';

/// Consejos de descanso visual si el puntaje alcanza el corte. La regla
/// 20-20-20 la difunden asociaciones de optometría (AOA); su evidencia es
/// limitada (Talens-Estarelles et al. 2023, Cont Lens Anterior Eye,
/// PMID 35963776).
const cvsqAdvice = [
  'Cada 20 minutos frente a la pantalla, mira algo lejano (a unos 6 metros) '
      'durante 20 segundos.',
  'Parpadea a menudo y evita el aire directo en los ojos.',
  'Aleja la pantalla a la distancia de un brazo, un poco por debajo de los '
      'ojos.',
  'Si las molestias siguen, coméntalas con un optómetra.',
];
