/// Modelos compartidos (Dart puro). Las agudezas se expresan en DÉCIMAS de
/// LogMAR enteras (1 == 0,1) para no comparar números de coma flotante.
library;

enum Eye {
  right('Ojo derecho', 'derecho', 'izquierdo'),
  left('Ojo izquierdo', 'izquierdo', 'derecho');

  const Eye(this.label, this.adjective, this.coveredAdjective);
  final String label;
  final String adjective;

  /// El ojo que el estudiante debe taparse mientras se evalúa este.
  final String coveredAdjective;
}

/// Condiciones exigidas por el protocolo.
abstract final class Protocol {
  static const double targetDistanceCm = 40;
  static const double distanceToleranceCm = 5;
  static const double interpupillaryMm = 63;
  static const double minLux = 150;
  static const double maxLux = 450;
  static const double minBrightness = 0.99;

  /// Agudeza hasta LogMAR 0,1 = normal.
  static const int normalMaxTenths = 1;

  /// Agudeza peor que LogMAR 0,3 (peor que 6/12) = reducida y se deriva.
  /// Entre 0,2 y 0,3 no deriva: "sin hallazgos" con una nota. Criterio de
  /// tamizaje de adultos de la RACGP:
  /// https://www.racgp.org.au/clinical-resources/clinical-guidelines/key-racgp-guidelines/view-all-racgp-guidelines/national-guide/eye-health-and-vision/visual-acuity
  static const int reducedMinTenths = 4;

  /// Diferencia entre ojos que se deriva. Criterio propio del prototipo: no
  /// se encontró en una guía para adultos.
  static const int interocularTenths = 2;

  /// Redondea a [decimals] sin cruzar el límite: 45,04 cm no se muestra como
  /// 45,0 junto a "No cumple".
  static String shown(double v, double min, double max, [int decimals = 0]) {
    final f = decimals == 0 ? 1.0 : 10.0;
    final x = v * f;
    final r = v > max
        ? x.ceilToDouble()
        : v < min
        ? x.floorToDouble()
        : x.roundToDouble();
    return (r / f).toStringAsFixed(decimals).replaceAll('.', ',');
  }

  static String shownCm(double v, [int decimals = 0]) => shown(
    v,
    targetDistanceCm - distanceToleranceCm,
    targetDistanceCm + distanceToleranceCm,
    decimals,
  );
  static String shownLux(double v, [int decimals = 0]) =>
      shown(v, minLux, maxLux, decimals);

  static bool distanceOk(double cm) =>
      (cm - targetDistanceCm).abs() <= distanceToleranceCm;
  static bool luxOk(double lux) => lux >= minLux && lux <= maxLux;
  static bool brightnessOk(double b) => b >= minBrightness;
}

/// Condiciones medidas al terminar la calibración. null = no se pudo medir,
/// y por tanto no cumple el protocolo.
class CalibrationResult {
  const CalibrationResult({
    this.distanceCm,
    this.lux,
    this.brightness,
    this.demo = false,
  });
  final double? distanceCm;
  final double? lux;
  final double? brightness;

  /// Se continuó con el modo demo: el resultado no es válido.
  final bool demo;

  bool get conditionsMet =>
      distanceCm != null &&
      Protocol.distanceOk(distanceCm!) &&
      lux != null &&
      Protocol.luxOk(lux!) &&
      brightness != null &&
      Protocol.brightnessOk(brightness!);

  bool get valid => !demo && conditionsMet;
}

class AcuityResult {
  const AcuityResult({
    required this.eye,
    required this.logMarTenths,
    this.faceLost = false,
    this.distancePauses = 0,
  });
  final Eye eye;

  /// Última línea aprobada, 0..10. null = peor que LogMAR 1,0.
  final int? logMarTenths;
  final bool faceLost;
  final int distancePauses;

  /// Peor que lo normal (límite o reducida).
  bool get reduced =>
      logMarTenths == null || logMarTenths! > Protocol.normalMaxTenths;

  /// En décimas; peor que LogMAR 1,0 cuenta como 1,1.
  int get worstCaseTenths => logMarTenths ?? 11;
}

enum DuochromeAnswer { red, green, equal }

class RefractionResult {
  const RefractionResult({
    required this.eye,
    required this.dialClockHour,
    required this.duochrome,
  });
  final Eye eye;

  /// Línea más nítida según la hora del dial, 1..6 (la línea 12-6 es 6).
  /// null = todas iguales.
  final int? dialClockHour;
  final DuochromeAnswer duochrome;
}

enum ColorOutcome { normal, repeat, redGreenSuspect }

enum ColorType { protan, deutan, undetermined }

class ColorResult {
  const ColorResult({
    required this.correct,
    this.total = 21,
    this.timeouts = 0,
    this.type,
  });
  final int correct;
  final int total;
  final int timeouts;

  /// Solo se asigna cuando hay sospecha rojo-verde.
  final ColorType? type;

  ColorOutcome get outcome => correct >= 17
      ? ColorOutcome.normal
      : correct <= 13
      ? ColorOutcome.redGreenSuspect
      : ColorOutcome.repeat;
}

/// Todo lo obtenido en una evaluación. Vive en memoria; es lo que guardará el
/// repositorio de datos del Hito 3.
class SessionResult {
  SessionResult({required this.code, required this.date});
  final String code;
  final DateTime date;
  CalibrationResult? calibration;
  final Map<Eye, AcuityResult> acuity = {};
  final Map<Eye, RefractionResult> refraction = {};
  ColorResult? color;

  bool get complete =>
      calibration != null &&
      acuity.length == 2 &&
      refraction.length == 2 &&
      color != null;

  bool get valid => complete && calibration!.valid;
}
