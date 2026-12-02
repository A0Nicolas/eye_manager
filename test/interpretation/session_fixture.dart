import 'package:eye_manager/core/models.dart';

/// Sesión completa y normal; los argumentos alteran solo el ojo [eye], salvo
/// [other], que es la agudeza del otro ojo. Agudezas en centésimas.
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
}) {
  final s = SessionResult(code: 'EM-1', date: DateTime(2026, 11, 30, 9, 5))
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
    s.refraction[e] = RefractionResult(
      eye: e,
      dialClockHour: on ? dial : null,
      duochrome: on ? duo : DuochromeAnswer.equal,
    );
  }
  return s;
}
