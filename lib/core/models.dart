/// Modelos compartidos (Dart puro). Las agudezas se expresan en CENTÉSIMAS de
/// LogMAR enteras (2 == 0,02, un optotipo en la puntuación letra a letra)
/// para no comparar números de coma flotante.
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

  /// Agudeza hasta LogMAR 0,10 = normal (en centésimas). Visión normal
  /// LogMAR 0,0 (EyeWiki, AAO); 0,1 de margen por la resolución de pantalla
  /// es regla propia del prototipo.
  static const int normalMaxCenti = 10;

  /// Agudeza peor que LogMAR 0,30 (peor que 6/12) = reducida y se deriva.
  /// Entre 0,12 y 0,30 no deriva: "sin hallazgos" con una nota. Criterio de
  /// tamizaje de adultos de la RACGP:
  /// https://www.racgp.org.au/clinical-resources/clinical-guidelines/key-racgp-guidelines/view-all-racgp-guidelines/national-guide/eye-health-and-vision/visual-acuity
  static const int referralAboveCenti = 30;

  /// Diferencia entre ojos que se deriva (2 líneas). Criterio propio del
  /// prototipo: no se encontró en una guía para adultos.
  static const int interocularCenti = 20;

  /// Valor que representa "peor que LogMAR 1,0" en diferencias y en el CSV.
  static const int worseThanChartCenti = 110;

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
      // Luz desactivada: evaluación en aula (decisión 07/12/2026). La luz
      // ya no se mide ni se exige; [lux] solo se conserva para leer
      // sesiones antiguas.
      // lux != null &&
      // Protocol.luxOk(lux!) &&
      brightness != null &&
      Protocol.brightnessOk(brightness!);

  bool get valid => !demo && conditionsMet;
}

/// Un ensayo de una prueba psicofísica. Permite recalcular la puntuación y
/// auditar la prueba (docs/contexto/04).
class Trial {
  const Trial({
    required this.level,
    required this.stimulus,
    required this.response,
    required this.correct,
    required this.rtMs,
    this.choices,
    this.practice = false,
    this.control = false,
    this.afterPause = false,
  });

  /// Nivel en las unidades de la prueba (centésimas de LogMAR en agudeza).
  final int level;

  /// Estímulo mostrado, p. ej. la orientación de la abertura.
  final String stimulus;

  /// Respuesta dada; null = "No la distingo".
  final String? response;
  final bool correct;

  /// Tiempo de respuesta en milisegundos.
  final int rtMs;

  /// Opciones posibles en el ensayo (4 u 8 en la Landolt C).
  final int? choices;

  /// De práctica: no puntúa.
  final bool practice;

  /// De control: no puntúa; un fallo resta confiabilidad.
  final bool control;

  /// Hubo una pausa por distancia justo antes.
  final bool afterPause;
}

class AcuityResult {
  const AcuityResult({
    required this.eye,
    required this.logMarCenti,
    this.ciLowCenti,
    this.ciHighCenti,
    this.trials = const [],
    this.catchFailed = 0,
    this.faceLost = false,
    this.distancePauses = 0,
    this.screenLimited = false,
    this.durationMs,
  });
  final Eye eye;

  /// LogMAR en centésimas. null = peor que LogMAR 1,0 (no superó la
  /// práctica o la escalera antigua no aprobó ninguna línea).
  final int? logMarCenti;

  /// Intervalo de confianza del 95 %; null si no hay ensayos para estimarlo
  /// (p. ej. sesiones v1).
  final int? ciLowCenti;
  final int? ciHighCenti;
  final List<Trial> trials;

  /// Optotipos de control fallados.
  final int catchFailed;
  final bool faceLost;
  final int distancePauses;

  /// Completó la última línea de la pantalla: la agudeza real puede ser
  /// mejor que la medida.
  final bool screenLimited;
  final int? durationMs;

  /// En centésimas; peor que LogMAR 1,0 cuenta como 1,1.
  int get worstCaseCenti => logMarCenti ?? Protocol.worseThanChartCenti;
}

enum DuochromeAnswer { red, green, equal }

/// Dial y duocromática de un ojo: respuestas crudas y su análisis
/// (features/refraction/domain). Datos orientativos.
class RefractionResult {
  const RefractionResult({
    required this.eye,
    this.dialMeridians = const [],
    this.axisDeg,
    this.dialConsistency = 0,
    this.duochromeAnswers = const [],
    this.duochrome,
    this.duoConsistency = 0,
    this.stimulusVersion = 1,
    this.dialLineArcmin,
    this.dialDiameterMm,
  });
  final Eye eye;

  /// Meridiano (1..180°) de la línea elegida en cada presentación del dial;
  /// null = "Todas iguales".
  final List<int?> dialMeridians;

  /// Meridiano de la línea más nítida si 2 de 3 respuestas coinciden; si no,
  /// null. No es el eje del cilindro.
  final int? axisDeg;

  /// Mayor número de respuestas del dial que coinciden, 0..3.
  final int dialConsistency;

  /// Respuesta en cada presentación de la duocromática.
  final List<DuochromeAnswer> duochromeAnswers;

  /// Rojo o verde si 3 de 4 respuestas coinciden; si no, null.
  final DuochromeAnswer? duochrome;

  /// Mayor número de respuestas iguales de la duocromática, 0..4.
  final int duoConsistency;

  /// Diseño de los estímulos: 1 = líneas únicas de 2 px y anillos grandes
  /// (hasta el 06/12/2026); 2 = tríos de líneas y anillos de 10′ calculados
  /// con el dpi. Los registros antiguos se leen como 1.
  final int stimulusVersion;

  /// Grosor real de cada línea del dial, en minutos de arco a 40 cm, tras
  /// redondearlo a píxeles enteros; null = no se registró.
  final double? dialLineArcmin;

  /// Diámetro real de las líneas del dial en mm (menor que 60 si la pantalla
  /// no alcanza); null = no se registró.
  final double? dialDiameterMm;
}

/// Sensibilidad al contraste de un ojo (features/contrast). Reemplaza al
/// dial y la duocromática desde la fase 3 (07/12/2026).
class ContrastResult {
  const ContrastResult({
    required this.eye,
    required this.logCsCenti,
    required this.ceilingLogCsCenti,
    this.atCeiling = false,
    this.trials = const [],
    this.distancePauses = 0,
    this.faceLost = false,
    this.durationMs,
  });
  final Eye eye;

  /// Último nivel aprobado, en centésimas de logCS (150 = 1,50); null = no
  /// aprobó ni el primer nivel.
  final int? logCsCenti;

  /// Nivel más alto que la pantalla puede mostrar en esta prueba.
  final int ceilingLogCsCenti;

  /// Aprobó el nivel más alto: la sensibilidad real puede ser mayor
  /// ("≥ techo").
  final bool atCeiling;

  /// Ensayos: [Trial.level] en centésimas de logCS; el estímulo es la
  /// orientación de la abertura.
  final List<Trial> trials;
  final int distancePauses;
  final bool faceLost;
  final int? durationMs;
}

/// Eje de una figura de lámina.
enum PlateAxis { protan, deutan, tritan, achromatic }

/// Figura de una lámina de escalera: su cuadrante (0 = arriba izquierda,
/// 1 = arriba derecha, 2 = abajo izquierda, 3 = abajo derecha) y su eje.
typedef LadderFigure = ({int quadrant, PlateAxis axis});

/// Tipos de lámina del catálogo de la fase 3.
enum PlateRecordKind {
  /// Cribado con números.
  vanishing,
  transformation,

  /// Escalera de saturación (figuras en cuadrantes).
  redGreenLadder,
  tritanLadder,

  /// Lámina sin figuras: cualquier respuesta resta validez.
  blank,
}

/// Una lámina puntuable mostrada y su respuesta cruda. El análisis se
/// recalcula al leer (features/color_vision/domain/color_profile.dart).
class PlateRecord {
  const PlateRecord({
    required this.kind,
    this.number,
    this.altNumber,
    this.level,
    this.deltaUv = 0,
    this.figures = const [],
    this.response,
    this.tapped = const {},
    this.timedOut = false,
    this.rtMs = 0,
  });
  final PlateRecordKind kind;

  /// Cribado: número que lee la visión normal y, en transformación, el que
  /// suele leer una dificultad rojo-verde.
  final int? number;
  final int? altNumber;

  /// Escalera: nivel 1 (más tenue) a 5 (rojo-verde) o 4 (tritán).
  final int? level;

  /// Saturación real de las figuras de color, en Δu′v′ desde el gris.
  final double deltaUv;
  final List<LadderFigure> figures;

  /// Cribado: número escrito; null = "No veo número".
  final int? response;

  /// Escalera y lámina en blanco: cuadrantes tocados; vacío = "No veo
  /// ninguna".
  final Set<int> tapped;
  final bool timedOut;
  final int rtMs;

  /// ¿Vio la figura [f]? (tocó su cuadrante y respondió a tiempo).
  bool saw(LadderFigure f) => !timedOut && tapped.contains(f.quadrant);
}

enum ColorOutcome { normal, repeat, redGreenSuspect, tritanSuspect }

enum ColorType { protan, deutan, undetermined }

/// Grado de la dificultad rojo-verde (regla propia, análoga al HRR).
enum ColorSeverity { mild, moderate, strong }

/// Tipos de lámina puntuable (features/color_vision/domain/plates.dart).
enum ColorPlateGroup {
  transformation,
  vanishing,
  hidden,
  tritan,
  classification,
}

/// Aciertos de un tipo de lámina.
typedef PlateScore = ({int correct, int total});

/// Umbrales de la prueba adaptativa estilo CCT, en u′v′ × 10⁻⁴.
class CctThresholds {
  const CctThresholds({
    required this.protan,
    required this.deutan,
    required this.tritan,
  });
  final int protan;
  final int deutan;
  final int tritan;
}

class ColorResult {
  const ColorResult({
    required this.correct,
    this.total = 21,
    this.timeouts = 0,
    this.type,
    this.severity,
    ColorOutcome? outcome,
    this.plateScores = const {},
    this.cct,
    this.cctType,
    this.cctControls = 0,
    this.cctControlsFailed = 0,
    this.records = const [],
  }) : _outcome = outcome; // ignore: prefer_initializing_formals

  /// Láminas rojo-verde acertadas de [total] (sesiones v4: 21 láminas).
  final int correct;
  final int total;
  final int timeouts;

  /// Solo se asigna cuando hay sospecha rojo-verde.
  final ColorType? type;

  /// Solo se asigna cuando hay sospecha rojo-verde.
  final ColorSeverity? severity;
  final ColorOutcome? _outcome;

  /// Aciertos por tipo de lámina; vacío en sesiones antiguas.
  final Map<ColorPlateGroup, PlateScore> plateScores;

  /// Umbrales de la prueba adaptativa; null si no se hizo (sesiones v4).
  final CctThresholds? cct;

  /// Tipo según la prueba adaptativa sola.
  final ColorType? cctType;
  final int cctControls;
  final int cctControlsFailed;

  /// Cada lámina puntuable con su respuesta (fase 3, sesiones v6). Vacío en
  /// sesiones antiguas: entonces valen [plateScores] y [cct].
  final List<PlateRecord> records;

  /// Resultado guardado; las sesiones v4 no lo guardaban y se recalcula con
  /// el corte 17/13 de 21 láminas (regla propia del prototipo).
  ColorOutcome get outcome =>
      _outcome ??
      (correct >= 17
          ? ColorOutcome.normal
          : correct <= 13
          ? ColorOutcome.redGreenSuspect
          : ColorOutcome.repeat);
}

// Preguntas previas y CVS-Q (features/questionnaire/domain/cvsq.dart).

/// Frecuencia, con su código del artículo.
enum CvsqFrequency {
  never(0, 'Nunca', null),
  occasionally(1, 'Ocasionalmente', 'Episodios sueltos o una vez por semana'),
  often(
    2,
    'A menudo o siempre',
    'Dos o tres veces por semana, o casi todos los días',
  );

  const CvsqFrequency(this.code, this.label, this.hint);
  final int code;
  final String label;
  final String? hint;
}

/// Intensidad, con su código del artículo. Solo si la frecuencia no es
/// "Nunca".
enum CvsqIntensity {
  moderate(1, 'Moderada'),
  intense(2, 'Intensa');

  const CvsqIntensity(this.code, this.label);
  final int code;
  final String label;
}

/// Respuesta a un síntoma. [intensity] se ignora si la frecuencia es "Nunca".
typedef CvsqAnswer = ({CvsqFrequency frequency, CvsqIntensity? intensity});

/// Rango de edad (preguntas previas; no es parte del CVS-Q).
enum AgeRange {
  from18to24('18 a 24 años'),
  from25to39('25 a 39 años'),
  from40('40 años o más');

  const AgeRange(this.label);
  final String label;
}

/// Preguntas previas y CVS-Q.
class QuestionnaireResult {
  const QuestionnaireResult({
    required this.ageRange,
    required this.wearsCorrection,
    required this.correctionOn,
    required this.answers,
    required this.score,
    required this.positive,
  });
  final AgeRange ageRange;

  /// Usa lentes o lentes de contacto.
  final bool wearsCorrection;

  /// Los lleva puestos ahora; null si no usa.
  final bool? correctionOn;

  /// Las 16 respuestas del CVS-Q, en orden.
  final List<CvsqAnswer> answers;

  /// Puntaje total del CVS-Q y si alcanza el corte.
  final int score;
  final bool positive;
}

/// Etapas que pueden ser obligatorias en una evaluación.
enum SessionStage {
  questionnaire,
  calibration,
  acuity,
  refraction,
  contrast,
  color,
}

/// Todo lo obtenido en una evaluación. Se guarda en el historial al llegar al
/// resultado.
class SessionResult {
  SessionResult({
    required this.code,
    required this.date,
    Set<SessionStage>? requiredStages,
  }) : requiredStages = Set.unmodifiable(
         requiredStages ?? currentRequiredStages,
       );

  /// Etapas obligatorias de la versión actual de la app. Cada etapa nueva se
  /// añade aquí en el commit que la integra al flujo.
  static const currentRequiredStages = {
    SessionStage.questionnaire,
    SessionStage.calibration,
    SessionStage.acuity,
    // Fase 3: el contraste reemplaza al dial y la duocromática (refraction),
    // que solo exigen las sesiones antiguas.
    SessionStage.contrast,
    SessionStage.color,
  };

  /// Etapas que exigía la app cuando se hizo la sesión: una sesión antigua
  /// se juzga con sus propias reglas.
  final Set<SessionStage> requiredStages;

  final String code;
  final DateTime date;
  QuestionnaireResult? questionnaire;
  CalibrationResult? calibration;
  final Map<Eye, AcuityResult> acuity = {};

  /// Dial y duocromática: solo sesiones anteriores a la fase 3.
  final Map<Eye, RefractionResult> refraction = {};
  final Map<Eye, ContrastResult> contrast = {};
  ColorResult? color;

  bool has(SessionStage stage) => switch (stage) {
    SessionStage.questionnaire => questionnaire != null,
    SessionStage.calibration => calibration != null,
    SessionStage.acuity => acuity.length == 2,
    SessionStage.refraction => refraction.length == 2,
    SessionStage.contrast => contrast.length == 2,
    SessionStage.color => color != null,
  };

  bool get complete => requiredStages.every(has);

  bool get valid => complete && calibration!.valid;
}
