/// Clasificador orientativo de una evaluación (Dart puro). No diagnostica.
library;

import '../../../core/models.dart';

enum AcuityStatus { notMeasured, normal, reduced }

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

  /// Solo con agudeza reducida. Puede haber más de una.
  final Set<Suspicion> suspicions;

  /// Agudeza reducida sin signos en dial ni duocromática.
  final bool causeUndetermined;

  /// Signo en dial o duocromática con agudeza normal. Regla propia: el
  /// documento no define este caso.
  final bool isolated;

  bool get needsReferral => acuity == AcuityStatus.reduced;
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
  final refer =
      eyes.values.any((e) => e.needsReferral) ||
      color?.outcome == ColorOutcome.redGreenSuspect;
  final repeat =
      invalid.isNotEmpty ||
      eyes.values.any((e) => e.isolated) ||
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
    warnings: [
      for (final e in Eye.values) ...[
        if (s.acuity[e]?.faceLost ?? false)
          '${e.label}: durante parte de la prueba no se pudo comprobar la '
              'distancia (rostro fuera de vista o cámara interrumpida).',
        if ((s.acuity[e]?.distancePauses ?? 0) > 0)
          '${e.label}: la prueba se pausó por la distancia '
              '(${s.acuity[e]!.distancePauses}).',
      ],
    ],
    limitations: [
      'La prueba se hace a 40 cm: una miopía leve puede no detectarse.',
      'La resolución de la pantalla limita la medida entre LogMAR 0,0 y 0,2.',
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
  return EyeFindings(
    eye: eye,
    acuity: AcuityStatus.reduced,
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
