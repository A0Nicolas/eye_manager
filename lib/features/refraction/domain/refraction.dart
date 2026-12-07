/// Dial astigmático y duocromática repetidos (Dart puro).
///
/// Son datos orientativos: no están validados en pantalla y nunca cambian la
/// recomendación (docs/contexto/02 y 04, sección D). Solo se informa una señal
/// si las respuestas repetidas son consistentes.
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import '../../acuity/domain/acuity.dart' show testDistanceMm;

/// Diseño de estímulos vigente (ver [RefractionResult.stimulusVersion]).
const int refractionStimulusVersion = 2;

/// Diámetro de las líneas del dial: unos 60 mm (8–9° a 40 cm). Regla propia
/// del prototipo (investigacion_pruebas_validadas.md, sección A); el dial de
/// 12 radios cada 30° es el de StatPearls NBK589695.
const double dialDiameterMm = 60;

/// Grosor de cada línea de un trío y del espacio entre ellas: 2,5 arcmin
/// (≈0,29 mm a 40 cm). Los tríos de líneas paralelas son uno de los modelos
/// de StatPearls NBK589695; el grosor de 2–3 arcmin es regla propia del
/// prototipo. Su et al. 2025 (Front Bioeng Biotechnol 13:1678800) muestra
/// que en pantalla, sin niebla, el eje no es fiable: solo se informa una
/// señal de astigmatismo moderado o alto.
const double dialLineArcmin = 2.5;

/// Radio del disco central vacío, como fracción del radio del dial. Regla
/// propia del prototipo.
const double dialCenterFraction = 0.2;

/// Filas de anillos de la duocromática, en centésimas de LogMAR: 0,30
/// (10′, 6/12) y 0,20 (8′). Con anillos grandes no se percibe el intervalo
/// de ≈0,50 D (EyeWiki, Duochrome Test); el tamaño es regla propia del
/// prototipo (investigación, sección B).
const duoRowsCenti = [30, 20];

/// Milímetros que subtienden [arcmin] minutos de arco a 40 cm.
double arcminToMm(double arcmin) =>
    2 * testDistanceMm * math.tan(arcmin / 60 * math.pi / 180 / 2);

/// Minutos de arco a 40 cm que subtienden [mm] milímetros.
double mmToArcmin(double mm) =>
    2 * math.atan(mm / 2 / testDistanceMm) * 180 / math.pi * 60;

/// Píxeles físicos de [mm] milímetros con [dpi].
double mmToPx(double mm, double dpi) => mm * dpi / 25.4;

/// Grosor de cada línea del dial en píxeles físicos enteros (al menos 1),
/// para que todas se dibujen con el mismo borde.
int dialLineWidthPx(double dpi) =>
    math.max(1, mmToPx(arcminToMm(dialLineArcmin), dpi).round());

/// Grosor real de la línea tras redondear a píxeles, en arcmin.
double drawnDialLineArcmin(double dpi) =>
    mmToArcmin(dialLineWidthPx(dpi) * 25.4 / dpi);

/// Líneas del dial por su hora menor, 1..6.
const dialHours = [1, 2, 3, 4, 5, 6];

/// Rótulo de la línea: 1 → "1-7", 6 → "6-12".
String dialLineLabel(int hour) => '$hour-${hour + 6}';

/// Rotación del dial en cada una de sus 3 presentaciones, en orden al azar
/// (docs/contexto/04 D). Evita que el suavizado favorezca siempre las mismas
/// líneas horizontales y verticales.
const dialRotationsDeg = [0, 10, 20];

/// Dos respuestas del dial coinciden si sus meridianos distan como mucho 15°
/// (docs/contexto/04 D).
const int dialToleranceDeg = 15;

/// Señal de meridiano con 2 de 3 respuestas coincidentes (docs/contexto/04 D).
const int dialSignalAgreement = 2;

/// Presentaciones de la duocromática, alternando el lado del rojo.
const int duoPresentations = 4;

/// Señal de color con 3 de 4 respuestas iguales (docs/contexto/04 D).
const int duoSignalAgreement = 3;

/// Meridiano de una línea del dial, en grados 1..180 con la convención
/// clínica (0° = horizontal, sentido antihorario, 180 en vez de 0): la línea
/// 3-9 es 180°, la 12-6 es 90°. [rotationDeg] gira el dial en sentido
/// horario en la pantalla.
int dialMeridianDeg(int hour, int rotationDeg) {
  if (hour < 1 || hour > 6) throw ArgumentError.value(hour, 'hour');
  final m = (90 - 30 * hour - rotationDeg) % 180;
  return m == 0 ? 180 : m;
}

/// Distancia entre dos meridianos, teniendo en cuenta que 0° = 180°.
int meridianDistance(int a, int b) {
  final d = (a - b).abs() % 180;
  return math.min(d, 180 - d);
}

/// Media de meridianos (en el doble del ángulo, porque 0° = 180°), 1..180.
int meanMeridian(Iterable<int> meridians) {
  var x = 0.0, y = 0.0;
  for (final m in meridians) {
    x += math.cos(2 * m * math.pi / 180);
    y += math.sin(2 * m * math.pi / 180);
  }
  final deg = (math.atan2(y, x) * 180 / math.pi / 2).round() % 180;
  return deg == 0 ? 180 : deg;
}

/// Resultado del dial: meridiano con señal (o null) y consistencia 0..3.
typedef DialAnalysis = ({int? axisDeg, int consistency});

/// [meridians]: una por presentación; null = "Todas iguales". La
/// consistencia es el mayor grupo de respuestas que coinciden todas entre sí
/// ("Todas iguales" solo coincide con "Todas iguales"). Hay eje si el mayor
/// grupo de líneas tiene al menos [dialSignalAgreement] respuestas.
DialAnalysis analyzeDial(List<int?> meridians) {
  if (meridians.length > 12) {
    throw ArgumentError.value(meridians.length, 'meridians', 'demasiadas');
  }
  bool agree(int? a, int? b) => a == null || b == null
      ? a == b
      : meridianDistance(a, b) <= dialToleranceDeg;
  var consistency = 0;
  List<int>? lines;
  // Pocas respuestas: se prueban todos los subconjuntos.
  for (var mask = 1; mask < 1 << meridians.length; mask++) {
    final group = [
      for (var i = 0; i < meridians.length; i++)
        if (mask & (1 << i) != 0) meridians[i],
    ];
    final ok = group.every((a) => group.every((b) => agree(a, b)));
    if (!ok) continue;
    consistency = math.max(consistency, group.length);
    if (group.first != null && group.length > (lines?.length ?? 0)) {
      lines = group.cast<int>();
    }
  }
  final axis = lines != null && lines.length >= dialSignalAgreement
      ? meanMeridian(lines)
      : null;
  return (axisDeg: axis, consistency: consistency);
}

/// Resultado de la duocromática: color con señal (o null) y consistencia
/// 0..4 (respuestas iguales a la más frecuente).
typedef DuoAnalysis = ({DuochromeAnswer? signal, int consistency});

DuoAnalysis analyzeDuochrome(List<DuochromeAnswer> answers) {
  var consistency = 0;
  DuochromeAnswer? top;
  for (final a in DuochromeAnswer.values) {
    final n = answers.where((x) => x == a).length;
    if (n > consistency) (consistency, top) = (n, a);
  }
  final signal =
      top != DuochromeAnswer.equal && consistency >= duoSignalAgreement
      ? top
      : null;
  return (signal: signal, consistency: consistency);
}

/// Orden al azar de las rotaciones del dial.
List<int> dialOrder(math.Random random) =>
    [...dialRotationsDeg]..shuffle(random);

/// Lado del rojo en cada presentación: alterna, empezando al azar.
List<bool> duoRedOnLeft(math.Random random) {
  final first = random.nextBool();
  return [for (var i = 0; i < duoPresentations; i++) i.isEven == first];
}

/// Resultado de un ojo a partir de las respuestas crudas. [stimulusVersion],
/// [dialLineArcmin] y [dialDiameterMm] describen los estímulos mostrados.
RefractionResult refractionResult(
  Eye eye, {
  required List<int?> dialMeridians,
  required List<DuochromeAnswer> duochromeAnswers,
  int stimulusVersion = refractionStimulusVersion,
  double? dialLineArcmin,
  double? dialDiameterMm,
}) {
  final dial = analyzeDial(dialMeridians);
  final duo = analyzeDuochrome(duochromeAnswers);
  return RefractionResult(
    eye: eye,
    dialMeridians: List.unmodifiable(dialMeridians),
    axisDeg: dial.axisDeg,
    dialConsistency: dial.consistency,
    duochromeAnswers: List.unmodifiable(duochromeAnswers),
    duochrome: duo.signal,
    duoConsistency: duo.consistency,
    stimulusVersion: stimulusVersion,
    dialLineArcmin: dialLineArcmin,
    dialDiameterMm: dialDiameterMm,
  );
}
