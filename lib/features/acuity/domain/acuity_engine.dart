/// Motor de agudeza con puntuación letra a letra (Dart puro).
///
/// Algoritmo de docs/contexto/04, sección A:
/// 1. Práctica: 2 optotipos grandes sin puntuar.
/// 2. Localización: 1 optotipo por nivel para elegir la línea de inicio.
/// 3. Líneas completas de 5 desde S; se sube si la primera tiene menos de 4
///    aciertos y se baja hasta una línea con 4 o más fallos.
/// 4. Dos controles grandes, al azar, que no puntúan.
/// 5. LogMAR = S + 0,1 − 0,02 × N (puntuación letra a letra, estilo ETDRS:
///    0,02 por optotipo; Fülep et al. 2019, TVST,
///    https://pmc.ncbi.nlm.nih.gov/articles/PMC6472432).
/// 6. Intervalo del 95 % por bootstrap de los resultados de cada línea.
///
/// LogMAR en centésimas enteras. No sabe nada de widgets.
library;

import 'dart:math' as math;

import '../../../core/models.dart';
import 'acuity.dart';

/// Nivel de la práctica y de los controles: LogMAR 1,0 (docs/contexto/04).
const int practiceCenti = 100;
const int practiceTrials = 2;
const int controlCenti = 100;
const int controlTrials = 2;

/// Localización: bajando de 0,2 en 0,2 desde 0,5; si falla en 0,5, sube.
const List<int> locateDownCenti = [50, 30, 10];
const List<int> locateUpCenti = [70, 90];

/// Carta de 1,0 a 0,0 en líneas de 0,1 con 5 optotipos (ETDRS).
const int chartTopCenti = 100;
const int chartBottomCenti = 0;
const int lineStepCenti = 10;
const int perLine = 5;

/// Crédito por optotipo: 0,02 LogMAR (ETDRS, letra a letra).
const int centiPerOptotype = 2;

/// La primera línea debe tener al menos 4 aciertos; si no, se sube.
const int firstLineMinHits = 4;

/// Se termina en la línea con 4 o más fallos.
const int stopMisses = 4;

/// Las diagonales se dibujan mal con una abertura de menos de 3 px físicos:
/// por debajo se usan solo 4 orientaciones (docs/contexto/04; regla propia
/// del prototipo).
const double minGapPxForEight = 3;

/// Réplicas del bootstrap del intervalo del 95 %.
const int bootstrapReplicates = 1000;

/// Optotipos que suele tener la prueba, para "Optotipo n de ~20".
const int typicalScoredTrials = 20;

enum AcuityTrialKind { practice, locate, line, control }

/// Lo que la pantalla debe mostrar ahora.
class AcuityPresentation {
  const AcuityPresentation({
    required this.levelCenti,
    required this.orientation,
    required this.choices,
    required this.kind,
  });
  final int levelCenti;
  final LandoltOrientation orientation;

  /// 4 u 8: la pantalla deshabilita las diagonales con 4.
  final int choices;
  final AcuityTrialKind kind;
}

/// Puntaje final de un ojo.
class AcuityScore {
  const AcuityScore({
    required this.logMarCenti,
    this.ciLowCenti,
    this.ciHighCenti,
    this.screenLimited = false,
    this.catchFailed = 0,
  });

  /// null = peor que 1,0 (no superó la práctica).
  final int? logMarCenti;
  final int? ciLowCenti;
  final int? ciHighCenti;
  final bool screenLimited;
  final int catchFailed;
}

/// Estado explícito de la prueba de un ojo.
class AcuityEngine {
  /// Prueba completa: práctica, localización y líneas.
  AcuityEngine({required this.dpi, math.Random? random})
    : _random = random ?? math.Random(),
      _phase = _Phase.practice {
    _sequence = OrientationSequence(_random);
    _present(practiceCenti, AcuityTrialKind.practice);
  }

  /// Empieza directamente en las líneas completas en [startCenti] (S). Para
  /// pruebas del algoritmo y casos escritos a mano.
  AcuityEngine.fromLine({
    required this.dpi,
    required int startCenti,
    math.Random? random,
    bool controls = true,
  }) : _random = random ?? math.Random(),
       _phase = _Phase.lines {
    _sequence = OrientationSequence(_random);
    _startLines(startCenti, controls: controls);
  }

  /// Densidad física real de la pantalla.
  final double dpi;
  final math.Random _random;
  late final OrientationSequence _sequence;

  _Phase _phase;
  late AcuityPresentation _current;
  final List<Trial> _trials = [];

  // Práctica.
  var _practiceMisses = 0;
  var _practiceShown = 0;
  var _explainedAgain = false;
  var _needsReexplain = false;

  // Localización.
  var _locate = 0;
  var _locateUp = false;
  int? _bestLocated;

  // Líneas.
  final Map<int, List<bool>> _lines = {};
  late int _line;
  var _ascending = true;
  var _lineTrialsShown = 0;
  final List<int> _controlAt = [];
  var _controlsShown = 0;
  var _catchFailed = 0;

  /// Terminaron las líneas; quedan, si acaso, controles por mostrar.
  var _linesDone = false;

  AcuityScore? _score;

  /// Estímulo actual; no cambia hasta [answer].
  AcuityPresentation get current {
    if (finished) throw StateError('La prueba ya terminó');
    return _current;
  }

  bool get finished => _phase == _Phase.done;

  /// Falló los dos optotipos de práctica por primera vez: hay que repetir la
  /// explicación y llamar a [explained].
  bool get needsReexplain => _needsReexplain;

  /// Ensayos registrados hasta ahora, en orden.
  List<Trial> get trials => List.unmodifiable(_trials);

  /// Optotipos puntuables ya respondidos (localización y líneas).
  int get scoredAnswered =>
      _trials.where((t) => !t.practice && !t.control).length;

  /// Solo al terminar.
  AcuityScore get score {
    final s = _score;
    if (s == null) throw StateError('La prueba no ha terminado');
    return s;
  }

  /// Opciones para un nivel: 8 si la abertura mide al menos 3 px físicos.
  int choicesFor(int centi) => gapPx(centi, dpi) >= minGapPxForEight ? 8 : 4;

  /// Sortea otra orientación para el mismo ensayo, sin registrar nada. Se usa
  /// al reanudar tras una pausa: el optotipo interrumpido pudo verse de cerca.
  void reshow() {
    final c = current;
    _current = AcuityPresentation(
      levelCenti: c.levelCenti,
      orientation: _sequence.next(c.choices),
      choices: c.choices,
      kind: c.kind,
    );
  }

  void explained() {
    if (!_needsReexplain) throw StateError('No hacía falta explicar');
    _needsReexplain = false;
  }

  /// Registra la respuesta al estímulo actual. null = "No la distingo".
  void answer(
    LandoltOrientation? response, {
    int rtMs = 0,
    bool afterPause = false,
  }) {
    if (finished) throw StateError('La prueba ya terminó');
    if (_needsReexplain) throw StateError('Falta repetir la explicación');
    final c = _current;
    if (response != null &&
        !LandoltOrientation.options(c.choices).contains(response)) {
      throw ArgumentError.value(response, 'response', 'no es una opción');
    }
    final correct = response == c.orientation;
    _trials.add(
      Trial(
        level: c.levelCenti,
        stimulus: c.orientation.name,
        response: response?.name,
        correct: correct,
        rtMs: rtMs,
        choices: c.choices,
        practice: c.kind == AcuityTrialKind.practice,
        control: c.kind == AcuityTrialKind.control,
        afterPause: afterPause,
      ),
    );
    switch (c.kind) {
      case AcuityTrialKind.practice:
        _onPractice(correct);
      case AcuityTrialKind.locate:
        _onLocate(c.levelCenti, correct);
      case AcuityTrialKind.control:
        if (!correct) _catchFailed++;
        _controlsShown++;
        _linesDone ? _endLines() : _nextLineTrial();
      case AcuityTrialKind.line:
        _lines[_line]!.add(correct);
        _lineTrialsShown++;
        _onLineTrial();
    }
  }

  void _present(int centi, AcuityTrialKind kind) {
    final choices = choicesFor(centi);
    _current = AcuityPresentation(
      levelCenti: centi,
      orientation: _sequence.next(choices),
      choices: choices,
      kind: kind,
    );
  }

  void _onPractice(bool correct) {
    _practiceShown++;
    if (!correct) _practiceMisses++;
    if (_practiceShown < practiceTrials) {
      return _present(practiceCenti, AcuityTrialKind.practice);
    }
    if (_practiceMisses < practiceTrials) {
      _phase = _Phase.locate;
      return _present(locateDownCenti.first, AcuityTrialKind.locate);
    }
    if (!_explainedAgain) {
      // Falló los dos: se explica otra vez y se repite la práctica.
      _explainedAgain = true;
      _needsReexplain = true;
      _practiceShown = 0;
      _practiceMisses = 0;
      return _present(practiceCenti, AcuityTrialKind.practice);
    }
    // Volvió a fallar los dos: peor que 1,0.
    _finish(const AcuityScore(logMarCenti: null));
  }

  void _onLocate(int centi, bool correct) {
    if (correct) _bestLocated = centi;
    if (!_locateUp) {
      if (correct && _locate + 1 < locateDownCenti.length) {
        _locate++;
        return _present(locateDownCenti[_locate], AcuityTrialKind.locate);
      }
      if (!correct && _locate == 0) {
        // Falló en 0,5: sube a 0,7 y 0,9.
        _locateUp = true;
        _locate = 0;
        return _present(locateUpCenti.first, AcuityTrialKind.locate);
      }
    } else if (!correct && _locate + 1 < locateUpCenti.length) {
      _locate++;
      return _present(locateUpCenti[_locate], AcuityTrialKind.locate);
    }
    final p = _bestLocated ?? chartTopCenti;
    _startLines(math.min(chartTopCenti, p + lineStepCenti), controls: true);
  }

  void _startLines(int startCenti, {required bool controls}) {
    if (startCenti % lineStepCenti != 0 ||
        startCenti < chartBottomCenti ||
        startCenti > chartTopCenti) {
      throw ArgumentError.value(startCenti, 'startCenti');
    }
    _phase = _Phase.lines;
    _line = startCenti;
    _lines[_line] = [];
    if (controls) {
      // Posiciones al azar entre los 10 primeros optotipos de las líneas
      // (antes del optotipo n.º k, con k de 1 a 9).
      final slots = [for (var k = 1; k < 2 * perLine; k++) k]..shuffle(_random);
      _controlAt.addAll((slots.take(controlTrials).toList()..sort()));
    }
    _nextLineTrial();
  }

  void _onLineTrial() {
    final results = _lines[_line]!;
    if (results.length < perLine) return _nextLineTrial();
    final hits = results.where((x) => x).length;
    if (_ascending) {
      if (hits < firstLineMinHits && _line < chartTopCenti) {
        // Primera línea con menos de 4: sube una línea.
        _line += lineStepCenti;
        _lines[_line] = [];
        return _nextLineTrial();
      }
      _ascending = false;
    }
    // Baja, reutilizando las líneas ya mostradas al subir.
    var next = _line;
    while (true) {
      final shown = _lines[next]!;
      final misses = shown.where((x) => !x).length;
      if (misses >= stopMisses || next == chartBottomCenti) {
        return _endLines();
      }
      next -= lineStepCenti;
      if (!_lines.containsKey(next)) break;
    }
    _line = next;
    _lines[_line] = [];
    _nextLineTrial();
  }

  void _nextLineTrial() {
    if (_controlsShown < _controlAt.length &&
        _lineTrialsShown >= _controlAt[_controlsShown]) {
      return _present(controlCenti, AcuityTrialKind.control);
    }
    _present(_line, AcuityTrialKind.line);
  }

  void _endLines() {
    _linesDone = true;
    // Controles que no llegaron a mostrarse por terminar pronto: al final.
    if (_controlsShown < _controlAt.length) {
      return _present(controlCenti, AcuityTrialKind.control);
    }
    final lines = {
      for (final MapEntry(:key, :value) in _lines.entries) key: value,
    };
    final logMar = scoreLines(lines);
    final (low, high) = bootstrapCi(lines, _random);
    _finish(
      AcuityScore(
        logMarCenti: logMar,
        ciLowCenti: low,
        ciHighCenti: high,
        screenLimited: _lines[chartBottomCenti]?.every((x) => x) ?? false,
        catchFailed: _catchFailed,
      ),
    );
  }

  void _finish(AcuityScore s) {
    _score = s;
    _phase = _Phase.done;
  }
}

enum _Phase { practice, locate, lines, done }

/// LogMAR = S + 0,1 − 0,02 × N, con S la línea más grande mostrada y N los
/// aciertos en todas las líneas completas (las de encima de S se acreditan
/// implícitamente).
int scoreLines(Map<int, List<bool>> lines) {
  final top = lines.keys.reduce(math.max);
  final hits = lines.values.fold<int>(
    0,
    (n, l) => n + l.where((x) => x).length,
  );
  return top + lineStepCenti - centiPerOptotype * hits;
}

/// Intervalo del 95 %: remuestrea con reemplazo los resultados de cada línea
/// y toma los percentiles 2,5 y 97,5 de [bootstrapReplicates] puntajes.
(int, int) bootstrapCi(Map<int, List<bool>> lines, math.Random random) {
  final top = lines.keys.reduce(math.max);
  final scores = List<int>.generate(bootstrapReplicates, (_) {
    var hits = 0;
    for (final l in lines.values) {
      for (var i = 0; i < l.length; i++) {
        if (l[random.nextInt(l.length)]) hits++;
      }
    }
    return top + lineStepCenti - centiPerOptotype * hits;
  })..sort();
  // Rango más cercano: posiciones ⌈0,025·n⌉ y ⌈0,975·n⌉ (desde 1).
  final lo = (0.025 * bootstrapReplicates).ceil() - 1;
  final hi = (0.975 * bootstrapReplicates).ceil() - 1;
  return (scores[lo], scores[hi]);
}
