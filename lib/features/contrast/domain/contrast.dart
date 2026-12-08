/// Sensibilidad al contraste (Dart puro): C de Landolt de tamaño fijo y
/// contraste decreciente, al estilo Pelli-Robson. Reemplaza al dial y a la
/// duocromática desde la fase 3 (documentacion/investigacion_contraste.md).
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import '../../acuity/domain/acuity.dart';

/// Parámetros de la prueba, con su fuente.
abstract final class ContrastProtocol {
  /// logCS por debajo de 1,50 en algún ojo = derivar: umbral de "deficiencia
  /// visual" de Leat, Legge y Bullimore 1999 (Optom Vis Sci 76:198).
  static const int referBelowCenti = 150;

  /// Entre 1,50 y 1,64: solo una nota del reporte, sin derivar. Regla propia
  /// del prototipo: 1,65 es la norma de los mayores de Elliott, Sanderson y
  /// Conkey 1990 (en jóvenes la mayoría ≥ 1,80; Mäntyjärvi y Laitinen 2001:
  /// media monocular de 1,84 entre 20 y 39 años), usada como margen porque
  /// la pantalla no está calibrada con fotómetro.
  static const int doubtfulBelowCenti = 165;

  /// Tamaño angular de la C: 2,85°, el de las letras del Pelli-Robson a 1 m
  /// (Pelli, Robson y Wilkins 1988). El umbral es estable entre 0,75° y 12°
  /// (Zhang, Pelli y Robson 1989, citado en Pelli y Bex 2013).
  static const double sizeDeg = 2.85;

  /// Paso entre niveles: 0,15 log (Pelli, Robson y Wilkins 1988).
  static const int stepCenti = 15;

  /// C por nivel (4 orientaciones). Adaptación propia del 2 de 3 de
  /// Pelli-Robson a una C de 4 opciones (investigacion_contraste.md).
  static const int trialsPerLevel = 4;

  /// Aciertos para aprobar un nivel: 3 de 4. Adivinar 3 de 4 con 4 opciones
  /// tiene un 5,1 % de probabilidad, como adivinar 2 de 3 con las 10 letras
  /// Sloan del Pelli-Robson (2,8 %); su criterio corregido por azar (67 %)
  /// es el del Pelli-Robson (63 %). El nivel termina con 2 fallos.
  static const int passCorrect = 3;

  /// Fallos que terminan un nivel: con 2 ya no se alcanzan 3 de 4.
  static const int failsToEndLevel = trialsPerLevel - passCorrect + 1;

  /// Nivel inicial: 0,60. Regla propia del prototipo, para acortar la prueba
  /// (todo joven sin patología lo supera).
  static const int startCenti = 60;

  /// Nivel más alto de la escala: 1,95 (Pelli-Robson llega a 2,25; en 8 bits
  /// sin calibrar no tiene sentido ir más allá, investigacion_contraste.md).
  static const int maxLogCsCenti = 195;

  /// Nivel de la práctica: 0,00 (C negra), que no puntúa. Regla propia.
  static const int practiceCenti = 0;

  /// C de práctica por intento. Regla propia del prototipo.
  static const int practiceTrials = 2;

  /// Error máximo entre el logCS mostrado y el del nivel para considerarlo
  /// representable. Regla propia del prototipo (un tercio de un paso).
  static const double maxLevelErrorLog = 0.05;

  /// Diferencia máxima entre canales del color de la C en bit-stealing: cada
  /// canal a lo sumo un nivel por debajo del gris (Tyler 1997, Spatial
  /// Vision 10:369; Tyler et al. 1992).
  static const int maxChannelSpread = 1;

  /// Opciones de cada ensayo: abertura arriba, derecha, abajo o izquierda.
  static const int choices = 4;
}

/// Niveles de la escala, en centésimas de logCS: 0, 15, ..., 195.
final List<int> contrastLevelsCenti = List.unmodifiable([
  for (
    var c = 0;
    c <= ContrastProtocol.maxLogCsCenti;
    c += ContrastProtocol.stepCenti
  )
    c,
]);

/// Diámetro de la C en píxeles físicos: 2,85° a 40 cm (≈ 19,9 mm), con el
/// mismo cálculo que [optotypeDiameterPxCenti]. Trazo y abertura = 1/5.
double contrastDiameterPx(double dpi) =>
    2 *
    testDistanceMm *
    math.tan(ContrastProtocol.sizeDeg * math.pi / 180 / 2) *
    dpi /
    25.4;

/// Diámetro de la C en mm a 40 cm.
double get contrastDiameterMm =>
    2 * testDistanceMm * math.tan(ContrastProtocol.sizeDeg * math.pi / 360);

/// Canal sRGB de 8 bits a luminancia lineal (IEC 61966-2-1).
double srgbToLinear(int channel) {
  final c = channel / 255;
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

/// Luminancia relativa de un color sRGB (Rec. 709): 1 = blanco.
double relativeLuminance(int r, int g, int b) =>
    0.2126 * srgbToLinear(r) +
    0.7152 * srgbToLinear(g) +
    0.0722 * srgbToLinear(b);

/// Color de la C de un nivel y el contraste que realmente se muestra.
class ContrastStimulus {
  const ContrastStimulus({
    required this.levelCenti,
    required this.r,
    required this.g,
    required this.b,
    required this.weberReal,
  });
  final int levelCenti;
  final int r;
  final int g;
  final int b;

  /// Contraste Weber mostrado sobre fondo blanco: (Lfondo − LC) / Lfondo.
  final double weberReal;

  /// Color opaco 0xAARRGGBB.
  int get argb => 0xFF000000 | r << 16 | g << 8 | b;

  /// logCS realmente mostrado: −log10(Weber).
  double get logCsReal => -math.log(weberReal) / math.ln10;

  /// El nivel se muestra con un error ≤ [ContrastProtocol.maxLevelErrorLog].
  bool get representable =>
      (logCsReal - levelCenti / 100).abs() <= ContrastProtocol.maxLevelErrorLog;
}

/// Todos los colores casi grises con canales que difieren a lo sumo en
/// [ContrastProtocol.maxChannelSpread] niveles, con su contraste Weber.
final List<({int r, int g, int b, double weber})> _palette = () {
  const s = ContrastProtocol.maxChannelSpread;
  final out = <({int r, int g, int b, double weber})>[];
  for (var gray = 0; gray <= 255; gray++) {
    for (var dr = 0; dr <= s; dr++) {
      for (var dg = 0; dg <= s; dg++) {
        for (var db = 0; db <= s; db++) {
          final r = gray - dr, g = gray - dg, b = gray - db;
          if (r < 0 || g < 0 || b < 0) continue;
          // Solo los combos cuyo canal más alto es [gray]: sin repetidos.
          if (dr != 0 && dg != 0 && db != 0) continue;
          final w = 1 - relativeLuminance(r, g, b);
          if (w <= 0) continue;
          out.add((r: r, g: g, b: b, weber: w));
        }
      }
    }
  }
  return out;
}();

final Map<int, ContrastStimulus> _stimuli = {};

/// Color de la C para el nivel [levelCenti] (centésimas de logCS) sobre
/// fondo RGB 255, con bit-stealing (Tyler 1997): entre los colores casi
/// grises, el de Weber más próximo, en escala logarítmica, a 10^(−nivel).
/// En empate gana el gris puro o el de menos canales cambiados.
ContrastStimulus contrastStimulus(int levelCenti) =>
    _stimuli.putIfAbsent(levelCenti, () {
      if (levelCenti < 0) {
        throw ArgumentError.value(levelCenti, 'levelCenti', 'negativo');
      }
      final target = levelCenti / 100;
      ({int r, int g, int b, double weber})? best;
      var bestErr = double.infinity;
      var bestSpread = 4;
      for (final c in _palette) {
        final err = (-math.log(c.weber) / math.ln10 - target).abs();
        final spread = (c.r != c.g ? 1 : 0) + (c.g != c.b ? 1 : 0);
        if (err < bestErr - 1e-12 ||
            (err < bestErr + 1e-12 && spread < bestSpread)) {
          best = c;
          bestErr = err;
          bestSpread = spread;
        }
      }
      final c = best!;
      return ContrastStimulus(
        levelCenti: levelCenti,
        r: c.r,
        g: c.g,
        b: c.b,
        weberReal: c.weber,
      );
    });

/// Techo de la pantalla: el último nivel de la escala que, como todos los
/// anteriores, se puede mostrar con un error ≤ 0,05 log.
final int contrastCeilingCenti = () {
  var ceiling = 0;
  for (final level in contrastLevelsCenti) {
    if (!contrastStimulus(level).representable) break;
    ceiling = level;
  }
  return ceiling;
}();

/// C que se muestra ahora.
class ContrastPresentation {
  const ContrastPresentation({
    required this.levelCenti,
    required this.orientation,
    required this.practice,
  });
  final int levelCenti;
  final LandoltOrientation orientation;
  final bool practice;

  ContrastStimulus get stimulus => contrastStimulus(levelCenti);
}

enum _Phase { practice, descending, ascending, done }

/// Estado explícito de la prueba de un ojo.
///
/// Práctica a 0,00 (2 C, no puntúan): si falla alguna, se explica otra vez
/// y se repite una sola vez; si vuelve a fallar, termina sin puntaje (la C
/// negra de 2,85° no se pudo responder). Luego empieza en 0,60 con 4 C por
/// nivel: aprueba con 3 aciertos y el nivel termina con 2 fallos. Si falla
/// 0,60 baja nivel a nivel hasta aprobar uno; si lo aprueba, sube hasta
/// fallar o llegar al techo. Puntaje = último nivel aprobado.
class ContrastTest {
  ContrastTest({math.Random? random, int? ceilingCenti})
    : ceilingCenti = ceilingCenti ?? contrastCeilingCenti {
    _sequence = OrientationSequence(random ?? math.Random());
    _present(ContrastProtocol.practiceCenti, practice: true);
  }

  /// Nivel más alto que se muestra.
  final int ceilingCenti;
  late final OrientationSequence _sequence;

  var _phase = _Phase.practice;
  late ContrastPresentation _current;
  final List<Trial> _trials = [];

  var _practiceShown = 0;
  var _practiceMisses = 0;
  var _explainedAgain = false;
  var _needsReexplain = false;

  late int _level;
  var _levelCorrect = 0;
  var _levelFails = 0;
  int? _score;
  var _atCeiling = false;

  /// Estímulo actual; no cambia hasta [answer] o [reshow].
  ContrastPresentation get current {
    if (finished) throw StateError('La prueba ya terminó');
    return _current;
  }

  bool get finished => _phase == _Phase.done;

  /// Falló la práctica por primera vez: hay que repetir la explicación y
  /// llamar a [explained].
  bool get needsReexplain => _needsReexplain;

  List<Trial> get trials => List.unmodifiable(_trials);

  /// Último nivel aprobado; null = ninguno. Solo al terminar.
  int? get scoreCenti {
    if (!finished) throw StateError('La prueba no ha terminado');
    return _score;
  }

  /// Aprobó el techo: la sensibilidad real puede ser mayor.
  bool get atCeiling {
    if (!finished) throw StateError('La prueba no ha terminado');
    return _atCeiling;
  }

  /// Respuestas puntuables dadas (sin la práctica).
  int get scoredAnswered => _trials.where((t) => !t.practice).length;

  /// Sortea otra orientación para el mismo ensayo, sin registrar nada: tras
  /// una pausa, la C interrumpida pudo verse fuera de distancia.
  void reshow() {
    final c = current;
    _current = ContrastPresentation(
      levelCenti: c.levelCenti,
      orientation: _sequence.next(ContrastProtocol.choices),
      practice: c.practice,
    );
  }

  void explained() {
    if (!_needsReexplain) throw StateError('No hacía falta explicar');
    _needsReexplain = false;
  }

  /// Registra la respuesta a la C actual. null = "No la veo" (fallo).
  void answer(
    LandoltOrientation? response, {
    int rtMs = 0,
    bool afterPause = false,
  }) {
    if (finished) throw StateError('La prueba ya terminó');
    if (_needsReexplain) throw StateError('Falta repetir la explicación');
    if (response != null &&
        !LandoltOrientation.options(ContrastProtocol.choices)
            .contains(response)) {
      throw ArgumentError.value(response, 'response', 'no es una opción');
    }
    final c = _current;
    final correct = response == c.orientation;
    _trials.add(
      Trial(
        level: c.levelCenti,
        stimulus: c.orientation.name,
        response: response?.name,
        correct: correct,
        rtMs: rtMs,
        choices: ContrastProtocol.choices,
        practice: c.practice,
        afterPause: afterPause,
      ),
    );
    if (c.practice) return _onPractice(correct);
    correct ? _levelCorrect++ : _levelFails++;
    final shown = _levelCorrect + _levelFails;
    if (_levelFails >= ContrastProtocol.failsToEndLevel) return _onLevel(false);
    if (shown >= ContrastProtocol.trialsPerLevel) {
      return _onLevel(_levelCorrect >= ContrastProtocol.passCorrect);
    }
    _present(_level);
  }

  /// Resultado final del ojo [eye].
  ContrastResult result(
    Eye eye, {
    int distancePauses = 0,
    bool faceLost = false,
    int? durationMs,
  }) => ContrastResult(
    eye: eye,
    logCsCenti: scoreCenti,
    ceilingLogCsCenti: ceilingCenti,
    atCeiling: atCeiling,
    trials: trials,
    distancePauses: distancePauses,
    faceLost: faceLost,
    durationMs: durationMs,
  );

  void _present(int level, {bool practice = false}) {
    _current = ContrastPresentation(
      levelCenti: level,
      orientation: _sequence.next(ContrastProtocol.choices),
      practice: practice,
    );
  }

  void _startLevel(int level) {
    _level = level;
    _levelCorrect = 0;
    _levelFails = 0;
    _present(level);
  }

  void _onPractice(bool correct) {
    _practiceShown++;
    if (!correct) _practiceMisses++;
    if (_practiceShown < ContrastProtocol.practiceTrials) {
      return _present(ContrastProtocol.practiceCenti, practice: true);
    }
    if (_practiceMisses == 0) {
      _phase = _Phase.descending;
      return _startLevel(math.min(ContrastProtocol.startCenti, _ceilingLevel));
    }
    if (!_explainedAgain) {
      _explainedAgain = true;
      _needsReexplain = true;
      _practiceShown = 0;
      _practiceMisses = 0;
      return _present(ContrastProtocol.practiceCenti, practice: true);
    }
    // Volvió a fallar la C negra: sin puntaje.
    _finish(null);
  }

  /// Techo redondeado a un nivel de la escala.
  int get _ceilingLevel =>
      ceilingCenti - ceilingCenti % ContrastProtocol.stepCenti;

  void _onLevel(bool passed) {
    final step = ContrastProtocol.stepCenti;
    if (_phase == _Phase.descending && !passed) {
      // Bajando: sigue hasta aprobar uno o fallar 0,00.
      if (_level == 0) return _finish(null);
      return _startLevel(_level - step);
    }
    if (_phase == _Phase.descending && _level < ContrastProtocol.startCenti) {
      // Aprobó un nivel por debajo del inicial: ese es el puntaje.
      return _finish(_level);
    }
    if (!passed) return _finish(_level - step);
    // Aprobó el inicial o subiendo.
    _phase = _Phase.ascending;
    if (_level >= _ceilingLevel) {
      _atCeiling = true;
      return _finish(_level);
    }
    _startLevel(_level + step);
  }

  void _finish(int? score) {
    _score = score;
    _phase = _Phase.done;
  }
}
