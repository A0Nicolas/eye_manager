import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/acuity.dart';
import '../domain/acuity_engine.dart';
import 'distance_guard.dart';
import 'landolt_c.dart';

enum _Stage {
  intro,
  distance,
  practice,
  feedback,
  reexplain,
  test,
  paused,
  done,
}

/// Agudeza de un ojo con el motor letra a letra. No arranca ni detiene
/// [monitor]: debe estar midiendo.
class AcuityScreen extends StatefulWidget {
  const AcuityScreen({
    super.key,
    required this.eye,
    required this.dpi,
    required this.monitor,
    required this.demo,
    required this.distanceCheck,
    required this.onDone,
    required this.onExit,
    this.random,
    this.debugOnEngine,
  });
  final Eye eye;

  /// Densidad física real de la pantalla.
  final double dpi;
  final DistanceMonitor monitor;
  final bool demo;
  final Widget Function(VoidCallback onReady) distanceCheck;
  final ValueChanged<AcuityResult> onDone;
  final VoidCallback onExit;
  final Random? random;

  /// Solo para pruebas: da acceso al motor para saber qué se muestra.
  @visibleForTesting
  final ValueChanged<AcuityEngine>? debugOnEngine;

  /// Pausa en blanco antes de cada optotipo.
  static const gap = Duration(milliseconds: 300);

  @override
  State<AcuityScreen> createState() => _AcuityScreenState();
}

class _AcuityScreenState extends State<AcuityScreen> {
  late final _engine = AcuityEngine(dpi: widget.dpi, random: widget.random);
  var _stage = _Stage.intro;
  var _faceLost = false;
  var _pauses = 0;

  /// Hubo una pausa desde la última respuesta.
  var _afterPause = false;

  /// Tiempo desde que se ve el optotipo, y de toda la prueba (sin pausas).
  /// Con `clock` para que las pruebas puedan simular el tiempo.
  final _rt = clock.stopwatch();
  final _total = clock.stopwatch();

  /// Intervalo en blanco con la entrada bloqueada: evita el toque doble.
  Timer? _gap;

  /// Corrección de la última práctica: acierto y abertura mostrada.
  var _practiceCorrect = false;
  var _practiceShown = LandoltOrientation.right;

  late final _guard = DistanceGuard(
    monitor: widget.monitor,
    demo: widget.demo,
    // Siempre con un ojo tapado.
    monocular: true,
    onPause: _pause,
    onUnwatched: () => _faceLost = true,
    onReturn: () {
      if (mounted && _showing) setState(_reshow);
    },
  );

  bool get _showing => _stage == _Stage.practice || _stage == _Stage.test;

  @override
  void initState() {
    super.initState();
    _guard.active = false;
    widget.debugOnEngine?.call(_engine);
  }

  @override
  void didUpdateWidget(AcuityScreen old) {
    super.didUpdateWidget(old);
    _guard.update(widget.monitor, widget.demo);
  }

  @override
  void dispose() {
    _gap?.cancel();
    _guard.dispose();
    super.dispose();
  }

  _Stage get _showStage => _engine.current.kind == AcuityTrialKind.practice
      ? _Stage.practice
      : _Stage.test;

  void _pause(PauseCause cause) {
    _gap?.cancel();
    _gap = null;
    _rt.stop();
    _total.stop();
    setState(() {
      _stage = _Stage.paused;
      _afterPause = true;
      if (cause == PauseCause.distance) _pauses++;
    });
  }

  /// Pausa pedida por el estudiante: no cuenta como pausa por distancia.
  void _pauseByUser() {
    if (!_showing) return;
    _guard.active = false;
    _pause(PauseCause.background);
  }

  /// Tras comprobar la distancia: empieza la práctica o reanuda la prueba.
  void _resume() {
    if (!mounted || _stage != _Stage.distance) return;
    setState(() {
      _stage = _showStage;
      // Al reanudar, el optotipo interrumpido pudo verse de cerca.
      if (_engine.trials.isNotEmpty || _afterPause) _engine.reshow();
      _present();
    });
    _total.start();
    _guard.active = true;
  }

  void _reshow() {
    _engine.reshow();
    _present();
  }

  /// Presenta el estímulo actual del motor tras el intervalo en blanco.
  void _present() {
    _gap?.cancel();
    _rt
      ..stop()
      ..reset();
    _gap = Timer(AcuityScreen.gap, () {
      if (!mounted) return;
      setState(() => _gap = null);
      _rt.start();
    });
  }

  /// null = "No la distingo".
  void _answer(LandoltOrientation? answer) {
    if (!_showing || _gap != null || !_guard.acceptsAnswers) return;
    final shown = _engine.current;
    final wasPractice = shown.kind == AcuityTrialKind.practice;
    _engine.answer(
      answer,
      rtMs: _rt.elapsedMilliseconds,
      afterPause: _afterPause,
    );
    _afterPause = false;
    if (_engine.finished) {
      _total.stop();
      _guard.active = false;
      setState(() => _stage = _Stage.done);
      final s = _engine.score;
      widget.onDone(
        AcuityResult(
          eye: widget.eye,
          logMarCenti: s.logMarCenti,
          ciLowCenti: s.ciLowCenti,
          ciHighCenti: s.ciHighCenti,
          trials: _engine.trials,
          catchFailed: s.catchFailed,
          faceLost: _faceLost,
          distancePauses: _pauses,
          screenLimited: s.screenLimited,
          durationMs: _total.elapsedMilliseconds,
        ),
      );
      return;
    }
    if (_engine.needsReexplain) {
      _guard.active = false;
      _total.stop();
      setState(() => _stage = _Stage.reexplain);
      return;
    }
    if (wasPractice) {
      // Solo la práctica se corrige: la prueba nunca dice si acertó.
      _guard.active = false;
      _total.stop();
      setState(() {
        _practiceCorrect = answer == shown.orientation;
        _practiceShown = shown.orientation;
        _stage = _Stage.feedback;
      });
      return;
    }
    setState(() {
      _stage = _showStage;
      _present();
    });
  }

  void _afterFeedback() {
    if (_stage != _Stage.feedback) return;
    setState(() {
      _stage = _showStage;
      _present();
    });
    _total.start();
    _guard.active = true;
  }

  void _retryPractice() {
    if (_stage != _Stage.reexplain) return;
    _engine.explained();
    setState(() {
      _stage = _Stage.practice;
      _present();
    });
    _total.start();
    _guard.active = true;
  }

  @override
  Widget build(BuildContext context) => switch (_stage) {
    _Stage.intro => InstructionView(
      title: 'Agudeza visual',
      step: FlowStep.acuity,
      illustration: const LandoltIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: [
        'Tápate el ojo ${widget.eye.coveredAdjective} con la palma de la '
            'mano, sin apretarlo. Mantén el teléfono a 40 cm, como en la '
            'calibración.',
        'En el centro de la pantalla verás un anillo con una abertura (un '
            'corte en el borde).',
        'Abajo hay flechas. Toca la flecha que apunta hacia la abertura.',
        'Los anillos serán cada vez más pequeños. Si no estás seguro, elige '
            'la flecha que te parezca. Toca «No la distingo» solo si no ves '
            'el corte: es normal que los últimos sean difíciles.',
        'Primero harás 2 anillos de práctica. En la práctica te diremos si '
            'acertaste; en la prueba ya no.',
      ],
      example: DirectionAnswerExample(
        orientation: LandoltOrientation.right,
        dpi: widget.dpi,
      ),
      exampleTitle: 'Así se responde',
      primaryLabel: 'Empezar la práctica',
      onPrimary: () => setState(() => _stage = _Stage.distance),
      onExit: widget.onExit,
    ),
    _Stage.distance => widget.distanceCheck(_resume),
    _Stage.practice || _Stage.test => _testView(),
    _Stage.feedback => PracticeFeedback(
      step: FlowStep.acuity,
      correct: _practiceCorrect,
      message: _practiceCorrect
          ? 'Acertaste: la abertura estaba hacia ${_practiceShown.label}.'
          : 'La abertura estaba hacia ${_practiceShown.label}. Busca el '
                'corte del anillo y toca la flecha que apunta hacia él.',
      visual: DirectionAnswerExample(
        orientation: _practiceShown,
        dpi: widget.dpi,
      ),
      nextInfo: _showStage == _Stage.test
          ? 'Terminó la práctica. Ahora empieza la prueba: los anillos se '
                'harán más pequeños y ya no te diremos si aciertas. Mantén '
                'tapado el ojo ${widget.eye.coveredAdjective}.'
          : 'Ahora un anillo más de práctica.',
      continueLabel: _showStage == _Stage.test
          ? 'Empezar la prueba'
          : 'Siguiente práctica',
      onContinue: _afterFeedback,
      onExit: widget.onExit,
    ),
    _Stage.reexplain => InstructionView(
      title: 'Vamos otra vez',
      step: FlowStep.acuity,
      illustration: const LandoltIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: const [
        'Busca el corte del anillo: es un hueco en el borde.',
        'Toca la flecha que apunta hacia ese hueco, como si el anillo '
            'señalara con él.',
        'Mantén el otro ojo tapado y el teléfono a la misma distancia.',
      ],
      primaryLabel: 'Intentar de nuevo',
      onPrimary: _retryPractice,
      onExit: widget.onExit,
    ),
    _Stage.paused => PauseCover(
      step: FlowStep.acuity,
      monitor: widget.monitor,
      demo: widget.demo,
      onContinue: () => setState(() => _stage = _Stage.distance),
      onExit: widget.onExit,
    ),
    _Stage.done => const TestScaffold(body: SizedBox.shrink()),
  };

  String get _progress {
    final c = _engine.current;
    if (c.kind == AcuityTrialKind.practice) {
      return 'Práctica · ${widget.eye.label}';
    }
    // Los controles se cuentan como uno más: no deben distinguirse.
    final n = _engine.trials.where((t) => !t.practice).length + 1;
    return '${widget.eye.label} · Anillo $n'
        '${n <= typicalScoredTrials ? ' de ~$typicalScoredTrials' : ''}';
  }

  Widget _testView() {
    final c = _engine.current;
    return TestScaffold(
      onExit: widget.onExit,
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: TestPrompt(
              question: '¿Hacia dónde está la abertura?',
              detail: _progress,
            ),
          ),
          IconButton(
            tooltip: 'Pausa',
            iconSize: 30,
            color: AppColors.testInk,
            icon: const Icon(Icons.pause_rounded),
            onPressed: _pauseByUser,
          ),
        ],
      ),
      body: _gap != null
          ? const SizedBox.shrink()
          : Center(
              child: Semantics(
                image: true,
                label: 'Anillo de la prueba',
                child: LandoltC(
                  diameterPx: optotypeDiameterPxCenti(c.levelCenti, widget.dpi),
                  orientation: c.orientation,
                ),
              ),
            ),
      footer: AbsorbPointer(
        absorbing: _gap != null,
        child: DirectionPad(
          diagonals: c.choices == 8,
          onDirection: (d) => _answer(LandoltOrientation.values.byName(d.name)),
          onUnsure: () => _answer(null),
        ),
      ),
    );
  }
}
