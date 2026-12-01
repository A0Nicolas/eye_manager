/// Clasificador orientativo de una evaluación (Dart puro). No diagnostica.
library;

import '../../../core/models.dart';

/// [borderline]: LogMAR 0,2 a 0,3. [reduced]: peor que 0,3.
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
/// más desde 6. Alta 0–1, media 2–3, baja 4 o más. Regla propia.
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

enum Suspicion {
  myopia('miopía'),
  hyperopia('hipermetropía'),
  astigmatism('astigmatismo');

  const Suspicion(this.label);
  final String label;
}

/// Lo que se encontró en un ojo.
class EyeFindings {
  const EyeFindings({
    required this.eye,
    required this.acuity,
    this.suspicions = const {},
    this.causeUndetermined = false,
    this.isolated = false,
  });
  final Eye eye;
  final AcuityStatus acuity;

  /// Solo con agudeza límite o reducida. Puede haber más de una.
  final Set<Suspicion> suspicions;

  /// Agudeza límite o reducida sin signos en dial ni duocromática.
  final bool causeUndetermined;

  /// Signo en dial o duocromática con agudeza normal. Regla propia: el
  /// documento no define este caso.
  final bool isolated;

  /// Reducida, o límite con algún signo de refracción.
  bool get needsReferral =>
      acuity == AcuityStatus.reduced ||
      (acuity == AcuityStatus.borderline && suspicions.isNotEmpty);

  /// Límite sin signos: conviene repetir.
  bool get borderlineAlone =>
      acuity == AcuityStatus.borderline && suspicions.isEmpty;
}

class ColorFindings {
  const ColorFindings({required this.outcome, this.type});
  final ColorOutcome outcome;

  /// No nulo solo con sospecha rojo-verde.
  final ColorType? type;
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
    this.interocularTenths,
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

  /// Diferencia de agudeza entre ojos en décimas; null si falta un ojo.
  final int? interocularTenths;

  bool get interocularReferral =>
      (interocularTenths ?? 0) >= Protocol.interocularTenths;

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
        );
  final invalid = _invalidReasons(s);
  final r = s.acuity[Eye.right], l = s.acuity[Eye.left];
  final interocular = r == null || l == null
      ? null
      : (r.worstCaseTenths - l.worstCaseTenths).abs();
  final reliability = reliabilityOf(s);
  final refer =
      eyes.values.any((e) => e.needsReferral) ||
      (interocular ?? 0) >= Protocol.interocularTenths ||
      color?.outcome == ColorOutcome.redGreenSuspect;
  final repeat =
      invalid.isNotEmpty ||
      reliability == Reliability.low ||
      eyes.values.any((e) => e.isolated || e.borderlineAlone) ||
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
    interocularTenths: interocular,
    reliability: reliability,
    warnings: [
      for (final e in Eye.values) ...[
        if (s.acuity[e]?.faceLost ?? false)
          '${e.label}: durante parte de la prueba no se pudo comprobar la '
              'distancia (rostro fuera de vista o cámara interrumpida).',
        if ((s.acuity[e]?.distancePauses ?? 0) > 0)
          '${e.label}: la prueba se pausó por la distancia '
              '(${s.acuity[e]!.distancePauses}).',
      ],
      if (reliability == Reliability.low)
        'Confiabilidad baja: hubo varias interrupciones o respuestas sin '
            'tiempo. Conviene repetir con calma.',
    ],
    limitations: [
      'La prueba se hace a 40 cm: una miopía leve puede no detectarse.',
      'La resolución de la pantalla limita la medida entre LogMAR 0,0 y 0,2.',
      'La diferencia entre ojos de 0,2 LogMAR como motivo de derivación es '
          'una regla de este prototipo.',
      'Las láminas de color son propias y sus umbrales no están validados.',
      'En la prueba de color, la distancia y la luz solo se comprueban al '
          'empezar.',
      'El brillo se solicita al máximo, pero no se mide.',
      'El suavizado de la pantalla puede favorecer las líneas horizontales y '
          'verticales del dial.',
      // Mencionarlo delata la clasificación en una sesión no válida sin demo.
      if ((invalid.isEmpty || invalid.contains(InvalidReason.demo)) &&
          eyes.values.any((e) => e.isolated))
        'Repetir ante un hallazgo aislado es una regla de este prototipo.',
    ],
  );
}

EyeFindings _interpretEye(SessionResult s, Eye eye) {
  final a = s.acuity[eye];
  final r = s.refraction[eye];
  final signs = {
    if (r?.duochrome == DuochromeAnswer.red) Suspicion.myopia,
    if (r?.duochrome == DuochromeAnswer.green) Suspicion.hyperopia,
    if (r?.dialClockHour != null) Suspicion.astigmatism,
  };
  if (a == null) {
    return EyeFindings(eye: eye, acuity: AcuityStatus.notMeasured);
  }
  if (!a.reduced) {
    return EyeFindings(
      eye: eye,
      acuity: AcuityStatus.normal,
      isolated: signs.isNotEmpty,
    );
  }
  final t = a.logMarTenths;
  return EyeFindings(
    eye: eye,
    acuity: t != null && t < Protocol.reducedMinTenths
        ? AcuityStatus.borderline
        : AcuityStatus.reduced,
    suspicions: signs,
    causeUndetermined: r != null && signs.isEmpty,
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
      if (c.lux == null || !Protocol.luxOk(c.lux!)) InvalidReason.light,
      if (c.brightness == null || !Protocol.brightnessOk(c.brightness!))
        InvalidReason.brightness,
    ],
  ];
}
