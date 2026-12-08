import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/questionnaire/domain/cvsq.dart';
import 'package:eye_manager/features/refraction/domain/refraction.dart';

/// Cuestionario con [often] síntomas "a menudo" e intensos (2 puntos cada
/// uno) y el resto "nunca".
QuestionnaireResult questionnaire({int often = 0}) => questionnaireResult(
  ageRange: AgeRange.from18to24,
  wearsCorrection: true,
  correctionOn: true,
  answers: [
    for (var i = 0; i < cvsqItems.length; i++)
      i < often
          ? (frequency: CvsqFrequency.often, intensity: CvsqIntensity.intense)
          : (frequency: CvsqFrequency.never, intensity: null),
  ],
);

/// Sesión completa y normal; los argumentos alteran solo el ojo [eye], salvo
/// [other], que es la agudeza del otro ojo. Agudezas en centésimas. [dial]
/// (hora 1..6) y [duo] se repiten en todas las presentaciones: son señales
/// constantes.
SessionResult session({
  CalibrationResult? calibration = const CalibrationResult(
    distanceCm: 40,
    lux: 300,
    brightness: 1,
  ),
  int? centi = 0,
  DuochromeAnswer duo = DuochromeAnswer.equal,
  int? dial,
  int correct = 21,
  ColorType? type,
  Eye eye = Eye.right,
  bool faceLost = false,
  int pauses = 0,
  int? other = 0,
  int timeouts = 0,
  int symptoms = 0,
}) {
  final s = SessionResult(code: 'EM-1', date: DateTime(2026, 11, 30, 9, 5))
    ..questionnaire = questionnaire(often: symptoms)
    ..calibration = calibration
    ..color = ColorResult(correct: correct, type: type, timeouts: timeouts);
  for (final e in Eye.values) {
    final on = e == eye;
    s.acuity[e] = AcuityResult(
      eye: e,
      logMarCenti: on ? centi : other,
      faceLost: on && faceLost,
      distancePauses: on ? pauses : 0,
    );
    final m = on && dial != null ? dialMeridianDeg(dial, 0) : null;
    s.refraction[e] = refractionResult(
      e,
      dialMeridians: [m, m, m],
      duochromeAnswers: List.filled(
        duoPresentations,
        on ? duo : DuochromeAnswer.equal,
      ),
    );
    // Contraste normal (fase 3): obligatorio para que la sesión esté
    // completa.
    s.contrast[e] = ContrastResult(
      eye: e,
      logCsCenti: 180,
      ceilingLogCsCenti: 195,
    );
  }
  return s;
}
