/// Textos del resultado compartidos por la pantalla, el PDF y el CSV (Dart
/// puro).
library;

import '../../../core/models.dart';
import '../../acuity/domain/acuity.dart' as acuity_domain;
import '../../interpretation/domain/interpretation.dart';

/// Equivalente Snellen normalizado de una agudeza en décimas.
String snellen(int? tenths) =>
    tenths == null ? 'peor que 20/200' : acuity_domain.snellen(tenths);

/// LogMAR con coma decimal; null = peor que 1,0.
String logMar(int? tenths) => tenths == null
    ? 'peor que 1,0'
    : (tenths / 10).toStringAsFixed(1).replaceAll('.', ',');

String lowerFirst(String s) => s[0].toLowerCase() + s.substring(1);

String _two(int n) => '$n'.padLeft(2, '0');

String formatDate(DateTime d) =>
    '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:'
    '${_two(d.minute)}';

String eyeHeadline(EyeFindings f) {
  if (f.suspicions.isNotEmpty) {
    return 'Sospecha de ${f.suspicions.map((s) => s.label).join(' y ')}';
  }
  if (f.causeUndetermined) {
    return f.acuity == AcuityStatus.borderline
        ? 'Agudeza en el límite, causa no determinada'
        : 'Agudeza reducida, causa no determinada';
  }
  if (f.isolated) return 'Hallazgo aislado con agudeza normal';
  return switch (f.acuity) {
    AcuityStatus.notMeasured => 'Agudeza no medida',
    AcuityStatus.normal => 'Agudeza normal',
    AcuityStatus.borderline => 'Agudeza en el límite',
    AcuityStatus.reduced => 'Agudeza reducida',
  };
}

String colorHeadline(ColorFindings c) => switch (c.outcome) {
  ColorOutcome.normal => 'Visión del color normal',
  ColorOutcome.repeat => 'Conviene repetir la prueba de color',
  ColorOutcome.redGreenSuspect => 'Sospecha de dificultad rojo-verde',
};

String typeLabel(ColorType t) => switch (t) {
  ColorType.protan => 'Sospecha de tipo protán',
  ColorType.deutan => 'Sospecha de tipo deután',
  ColorType.undetermined => 'Tipo no determinado',
};

String dialText(RefractionResult? r) => switch (r) {
  null => 'No realizada',
  RefractionResult(dialClockHour: null) => 'Todas las líneas iguales',
  RefractionResult(dialClockHour: 6) => 'Más nítida: línea 12–6',
  RefractionResult(:final dialClockHour?) =>
    'Más nítida: línea $dialClockHour–${dialClockHour + 6}',
};

String duochromeText(DuochromeAnswer? d) => switch (d) {
  null => 'No realizada',
  DuochromeAnswer.red => 'Más nítido en rojo',
  DuochromeAnswer.green => 'Más nítido en verde',
  DuochromeAnswer.equal => 'Igual en ambos',
};

String recommendationLabel(Interpretation i) => !i.valid
    ? 'No válido'
    : switch (i.recommendation) {
        Recommendation.refer => 'Derivar',
        Recommendation.repeat => 'Repetir',
        Recommendation.noFindings => 'Sin señales',
      };

/// Motivos de la recomendación, uno por línea.
List<String> recommendationReasons(Interpretation i) => [
  for (final e in i.eyes.values)
    if (e.needsReferral || e.isolated || e.borderlineAlone)
      '${e.eye.label}: ${lowerFirst(eyeHeadline(e))}',
  if (i.interocularReferral)
    'Diferencia entre ojos de ${logMar(i.interocularTenths)} LogMAR '
        '(2 líneas o más)',
  if (i.color case final c? when c.outcome != ColorOutcome.normal)
    'Color: ${lowerFirst(colorHeadline(c))}',
  if (i.reliability == Reliability.low)
    'Confiabilidad baja: conviene repetir la evaluación',
];
