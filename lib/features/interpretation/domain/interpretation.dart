/// Clasificador orientativo de una evaluación (Dart puro). No diagnostica.
library;

import '../../../core/models.dart';
import '../../contrast/domain/contrast.dart' show ContrastProtocol;

/// [borderline]: LogMAR 0,2 a 0,3, sin hallazgos pero con nota.
/// [reduced]: peor que 0,3, se deriva.
enum AcuityStatus { notMeasured, normal, borderline, reduced }

/// Confiabilidad de la sesión según cómo se respondió.
enum Reliability {
  high('Alta'),
  medium('Media'),
  low('Baja');

  const Reliability(this.label);
  final String label;
}

/// Puntos de desconfianza: rostro perdido +1 por ojo; pausas por distancia +1
/// desde 1 y +1 más desde 3, por ojo; láminas sin respuesta +1 desde 3 y +1
/// más desde 6. Alta 0–1, media 2–3, baja 4 o más. Regla propia. Solo
/// cuenta la agudeza: las pausas del contraste aparecen como advertencia,
/// sin sumar puntos (regla propia, para no penalizar dos veces la misma
/// postura).
int reliabilityPoints(SessionResult s) {
  var p = 0;
  for (final a in s.acuity.values) {
    if (a.faceLost) p++;
    if (a.distancePauses >= 1) p++;
    if (a.distancePauses >= 3) p++;
  }
  final t = s.color?.timeouts ?? 0;
  if (t >= 3) p++;
  if (t >= 6) p++;
  return p;
}

Reliability reliabilityOf(SessionResult s) => switch (reliabilityPoints(s)) {
  <= 1 => Reliability.high,
  <= 3 => Reliability.medium,
  _ => Reliability.low,
};

/// Señal del dial o de la duocromática. Es un dato orientativo: no se han
/// validado en pantalla y nunca cambian la recomendación (docs/contexto/02).
/// El dial solo se informa como señal de astigmatismo moderado o alto, sin
/// eje: a 40 cm y sin niebla no detecta cilindros bajos ni mide el eje con
/// fiabilidad (StatPearls NBK589695; Su et al. 2025). La duocromática de
/// cerca solo indica un balance de enfoque experimental (EyeWiki, Duochrome
/// Test; regla propia del prototipo).
enum RefractionSign {
  duochromeRed(
    'en el balance de enfoque de cerca (experimental) se vio más nítido el '
    'lado rojo de forma constante',
  ),
  duochromeGreen(
    'en el balance de enfoque de cerca (experimental) se vio más nítido el '
    'lado verde de forma constante',
  ),
  dialLine(
    'en el dial se eligió de forma constante un mismo grupo de líneas, una '
    'señal de astigmatismo moderado o alto',
  );

  const RefractionSign(this.label);
  final String label;
}

/// Sensibilidad al contraste de un ojo (fase 3).
/// [doubtful]: 1,50–1,64, por debajo de lo esperado en jóvenes (Elliott, Sanderson y Conkey 1990;
/// Mäntyjärvi 2001), con nota pero sin derivar.
/// [reduced]: menor que 1,50, se deriva (Leat, Legge y Bullimore 1999).
/// [noScore]: no superó la práctica o no aprobó ni 0,00; se pide repetir
/// (puede ser un malentendido de la consigna; la agudeza ya cubre la
/// visión muy baja).
enum ContrastStatus { notMeasured, normal, doubtful, reduced, noScore }

ContrastStatus contrastStatusOf(ContrastResult? c) {
  if (c == null) return ContrastStatus.notMeasured;
  final v = c.logCsCenti;
  if (v == null) return ContrastStatus.noScore;
  if (v < ContrastProtocol.referBelowCenti) return ContrastStatus.reduced;
  if (v < ContrastProtocol.doubtfulBelowCenti) return ContrastStatus.doubtful;
  return ContrastStatus.normal;
}

/// Lo que se encontró en un ojo.
class EyeFindings {
  const EyeFindings({
    required this.eye,
    required this.acuity,
    this.signs = const {},
    this.logMarCenti,
    this.contrast = ContrastStatus.notMeasured,
    this.logCsCenti,
    this.contrastAtCeiling = false,
  });
  final Eye eye;
  final AcuityStatus acuity;

  /// Sensibilidad al contraste (sesiones v6).
  final ContrastStatus contrast;
  final int? logCsCenti;
  final bool contrastAtCeiling;

  /// Agudeza medida en centésimas; null = peor que 1,0 o no medida.
  final int? logMarCenti;

  /// Señales orientativas del dial y la duocromática de este ojo.
  final Set<RefractionSign> signs;

  /// Deriva la agudeza reducida (RACGP: peor que 6/12) o el contraste
  /// menor que 1,50 (Leat 1999).
  bool get needsReferral =>
      acuity == AcuityStatus.reduced || contrast == ContrastStatus.reduced;

  bool get acuityReferral => acuity == AcuityStatus.reduced;
  bool get contrastReferral => contrast == ContrastStatus.reduced;

  /// Entre 0,2 y 0,3: sin hallazgos, pero el reporte añade una nota.
  bool get borderlineNote => acuity == AcuityStatus.borderline;
}

class ColorFindings {
  const ColorFindings({required this.outcome, this.type, this.severity});
  final ColorOutcome outcome;

  /// No nulo solo con sospecha rojo-verde.
  final ColorType? type;

  /// Solo con sospecha rojo-verde y si la prueba lo estimó.
  final ColorSeverity? severity;
}

enum Recommendation { refer, repeat, noFindings }

enum InvalidReason {
  incomplete('La evaluación está incompleta: falta alguna medición.'),
  demo('Se hizo en modo demo.'),
  distance('La distancia no se pudo medir o estaba fuera de rango.'),
  light('La luz ambiental no se pudo medir o estaba fuera de rango.'),
  brightness('No se pudo confirmar que el brillo solicitado fuera el máximo.');

  const InvalidReason(this.message);
  final String message;
}

class Interpretation {
  const Interpretation({
    required this.eyes,
    required this.color,
    required this.recommendation,
    required this.invalidReasons,
    required this.warnings,
    required this.limitations,
    this.interocularCenti,
    this.reliability = Reliability.high,
  });

  /// Contiene siempre los dos ojos.
  final Map<Eye, EyeFindings> eyes;

  /// null = prueba no realizada.
  final ColorFindings? color;

  /// [Recommendation.noFindings] solo es posible si [valid].
  final Recommendation recommendation;
  final List<InvalidReason> invalidReasons;

  /// No invalidan el resultado.
  final List<String> warnings;
  final List<String> limitations;

  /// Diferencia de agudeza entre ojos en centésimas; null si falta un ojo.
  final int? interocularCenti;

  bool get interocularReferral =>
      (interocularCenti ?? 0) >= Protocol.interocularCenti;

  final Reliability reliability;

  bool get valid => invalidReasons.isEmpty;
  bool get demo => invalidReasons.contains(InvalidReason.demo);

  /// Sin validez ni modo demo no se muestra ninguna clasificación.
  bool get showsClassification => valid || demo;

  /// Titular que se muestra; si no es válida no depende de [recommendation].
  String get headline => !valid
      ? 'Resultado no válido'
      : switch (recommendation) {
          Recommendation.refer => 'Te recomendamos una revisión visual',
          Recommendation.repeat => 'Conviene repetir la evaluación',
          Recommendation.noFindings => 'Sin hallazgos en este tamizaje',
        };
}

Interpretation interpret(SessionResult s) {
  final eyes = {for (final e in Eye.values) e: _interpretEye(s, e)};
  final c = s.color;
  final color = c == null
      ? null
      : ColorFindings(
          outcome: c.outcome,
          type: c.outcome == ColorOutcome.redGreenSuspect
              ? c.type ?? ColorType.undetermined
              : null,
          severity: c.outcome == ColorOutcome.redGreenSuspect
              ? c.severity
              : null,
        );
  final invalid = _invalidReasons(s);
  final r = s.acuity[Eye.right], l = s.acuity[Eye.left];
  final interocular = r == null || l == null
      ? null
      : (r.worstCaseCenti - l.worstCaseCenti).abs();
  final reliability = reliabilityOf(s);
  final refer =
      eyes.values.any((e) => e.needsReferral) ||
      (interocular ?? 0) >= Protocol.interocularCenti ||
      color?.outcome == ColorOutcome.redGreenSuspect ||
      color?.outcome == ColorOutcome.tritanSuspect;
  final repeat =
      invalid.isNotEmpty ||
      eyes.values.any((e) => e.contrast == ContrastStatus.noScore) ||
      reliability == Reliability.low ||
      color?.outcome == ColorOutcome.repeat;

  return Interpretation(
    eyes: eyes,
    color: color,
    recommendation: refer
        ? Recommendation.refer
        : repeat
        ? Recommendation.repeat
        : Recommendation.noFindings,
    invalidReasons: invalid,
    interocularCenti: interocular,
    reliability: reliability,
    warnings: [
      for (final e in Eye.values) ...[
        if (s.acuity[e]?.faceLost ?? false)
          '${e.label}: durante parte de la prueba no se pudo comprobar la '
              'distancia (rostro fuera de vista o cámara interrumpida).',
        if ((s.acuity[e]?.distancePauses ?? 0) > 0)
          '${e.label}: la prueba se pausó por la distancia '
              '(${s.acuity[e]!.distancePauses}).',
        if (s.contrast[e]?.faceLost ?? false)
          '${e.label}, contraste: durante parte de la prueba no se pudo '
              'comprobar la distancia.',
        if ((s.contrast[e]?.distancePauses ?? 0) > 0)
          '${e.label}, contraste: la prueba se pausó por la distancia '
              '(${s.contrast[e]!.distancePauses}).',
        if (s.contrast[e] case final c? when c.logCsCenti == null)
          '${e.label}: la prueba de contraste no se completó. Conviene '
              'repetirla con calma.',
      ],
      if (reliability == Reliability.low)
        'Confiabilidad baja: hubo varias interrupciones o respuestas sin '
            'tiempo. Conviene repetir con calma.',
    ],
    limitations: _limitations(s),
  );
}

/// Limitaciones según lo que se midió: las sesiones antiguas (dial,
/// duocromática, prueba de anillos) conservan sus textos.
List<String> _limitations(SessionResult s) {
  final oldRefraction = s.refraction.isNotEmpty;
  final hasContrast = s.contrast.isNotEmpty;
  final oldColor = (s.color?.cct) != null;
  final ladder = s.color?.records.isNotEmpty ?? false;
  final measuredLight = s.calibration?.lux != null;
  return [
    'La prueba se hace a 40 cm: una miopía leve puede no detectarse.',
    'La resolución de la pantalla limita la medida entre LogMAR 0,0 y 0,2.',
    'La diferencia entre ojos de 0,2 LogMAR como motivo de derivación es '
        'una regla de este prototipo.',
    if (ladder)
      'Las láminas de color siguen el formato de escalera de saturación '
          'del HRR (Bailey 2004; Cole 2006), pero son digitales y propias: '
          'sus cortes de tipo y grado son reglas del prototipo, sin validar '
          'frente a un anomaloscopio.'
    else
      'Las láminas de color son propias y sus umbrales no están validados.',
    if (oldColor)
      'La prueba de anillos de color imita el Cambridge Colour Test, pero no '
          'está validada en teléfonos: sus límites vienen de monitores '
          'calibrados y el grado es orientativo.',
    if (hasContrast)
      'La prueba de contraste imita el Pelli-Robson con una C de Landolt en '
          'una pantalla sin calibrar con fotómetro: el valor es orientativo '
          '(las versiones digitales difieren del papel hasta ±0,3).',
    'Con un ojo tapado, la cámara mide peor la distancia: la prueba solo se '
        'pausa si te alejas más de un 15 % durante 3 segundos.',
    measuredLight
        ? 'En la prueba de color, la distancia y la luz solo se comprueban '
              'al empezar.'
        : 'En la prueba de color, la distancia solo se comprueba al empezar.',
    if (!measuredLight)
      'La luz del lugar no se mide: la evaluación se hace en un aula con '
          'iluminación controlada por el evaluador.',
    'El brillo se solicita al máximo, pero no se mide.',
    if (oldRefraction) ...[
      'El suavizado de la pantalla puede favorecer las líneas horizontales '
          'y verticales del dial.',
      'El dial y la duocromática no están validados en pantalla: son datos '
          'orientativos y no cambian la recomendación. Sin lentes de niebla '
          'y a 40 cm, el dial solo puede señalar un astigmatismo moderado o '
          'alto, sin medir el eje, y el balance de enfoque de cerca (rojo y '
          'verde) es experimental.',
    ],
    'El cuestionario de síntomas (CVS-Q) se validó en trabajadores que '
        'usan computadora; aquí se aplica a estudiantes y a cualquier '
        'pantalla, con una traducción propia de los ítems. No cambia la '
        'recomendación.',
  ];
}

EyeFindings _interpretEye(SessionResult s, Eye eye) {
  final a = s.acuity[eye];
  final r = s.refraction[eye];
  final signs = {
    if (r?.duochrome == DuochromeAnswer.red) RefractionSign.duochromeRed,
    if (r?.duochrome == DuochromeAnswer.green) RefractionSign.duochromeGreen,
    if (r?.axisDeg != null) RefractionSign.dialLine,
  };
  final t = a?.worstCaseCenti;
  return EyeFindings(
    eye: eye,
    acuity: switch (t) {
      null => AcuityStatus.notMeasured,
      <= Protocol.normalMaxCenti => AcuityStatus.normal,
      <= Protocol.referralAboveCenti => AcuityStatus.borderline,
      _ => AcuityStatus.reduced,
    },
    signs: signs,
    logMarCenti: a?.logMarCenti,
    contrast: contrastStatusOf(s.contrast[eye]),
    logCsCenti: s.contrast[eye]?.logCsCenti,
    contrastAtCeiling: s.contrast[eye]?.atCeiling ?? false,
  );
}

List<InvalidReason> _invalidReasons(SessionResult s) {
  final c = s.calibration;
  return [
    if (!s.complete) InvalidReason.incomplete,
    if (c != null) ...[
      if (c.demo) InvalidReason.demo,
      if (c.distanceCm == null || !Protocol.distanceOk(c.distanceCm!))
        InvalidReason.distance,
      // Luz desactivada: evaluación en aula (decisión 07/12/2026).
      // if (c.lux == null || !Protocol.luxOk(c.lux!)) InvalidReason.light,
      if (c.brightness == null || !Protocol.brightnessOk(c.brightness!))
        InvalidReason.brightness,
    ],
  ];
}
