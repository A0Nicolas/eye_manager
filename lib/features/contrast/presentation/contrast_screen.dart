import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../acuity/domain/acuity.dart';
import '../../acuity/presentation/distance_guard.dart';
import '../../acuity/presentation/landolt_c.dart';
import '../domain/contrast.dart';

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

/// Sensibilidad al contraste de un ojo: C de 2,85° cada vez más clara. No
/// arranca ni detiene [monitor]: debe estar midiendo.
class ContrastScreen extends StatefulWidget {
  const ContrastScreen({
    super.key,
    required this.eye,
    required this.dpi,
    required this.monitor,
    required this.demo,
    required this.distanceCheck,
    required this.onDone,
    required this.onExit,
    this.checkFirst = true,
    this.random,
    this.debugOnTest,
  });
  final Eye eye;

  /// Densidad física real de la pantalla: la C tiene tamaño físico.
  final double dpi;
  final DistanceMonitor monitor;
  final bool demo;
  final Widget Function(VoidCallback onReady) distanceCheck;
  final ValueChanged<ContrastResult> onDone;
  final VoidCallback onExit;

  /// false = la distancia ya se comprobó para este ojo (justo antes, en la
  /// agudeza): tras las instrucciones empieza sin comprobarla. Toda pausa
  /// vuelve a comprobarla.
  final bool checkFirst;
  final Random? random;

  /// Solo para pruebas: da acceso a la prueba para saber qué se muestra.
  @visibleForTesting
  final ValueChanged<ContrastTest>? debugOnTest;

  /// Pausa en blanco antes de cada C.
  static const gap = Duration(milliseconds: 300);

  @override
  State<ContrastScreen> createState() => _ContrastScreenState();
}

class _ContrastScreenState extends State<ContrastScreen> {
  late final _test = ContrastTest(random: widget.random);
  var _stage = _Stage.intro;
  var _faceLost = false;
  var _pauses = 0;
  var _afterPause = false;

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

  _Stage get _showStage =>
      _test.current.practice ? _Stage.practice : _Stage.test;

  @override
  void initState() {
    super.initState();
    _guard.active = false;
    widget.debugOnTest?.call(_test);
  }

  @override
  void didUpdateWidget(ContrastScreen old) {
    super.didUpdateWidget(old);
    _guard.update(widget.monitor, widget.demo);
  }

  @override
  void dispose() {
    _gap?.cancel();
    _guard.dispose();
    super.dispose();
  }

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

  void _start() {
    if (_stage != _Stage.intro) return;
    setState(() => _stage = _Stage.distance);
    if (!widget.checkFirst) _resume();
  }

  /// Tras comprobar la distancia: empieza o reanuda donde iba.
  void _resume() {
    if (!mounted || _stage != _Stage.distance) return;
    setState(() {
      _stage = _showStage;
      // La C interrumpida pudo verse fuera de distancia: se reemplaza.
      if (_afterPause) _test.reshow();
      _present();
    });
    _total.start();
    _guard.active = true;
  }

  void _reshow() {
    _test.reshow();
    _present();
  }

  void _present() {
    _gap?.cancel();
    _rt
      ..stop()
      ..reset();
    _gap = Timer(ContrastScreen.gap, () {
      if (!mounted) return;
      setState(() => _gap = null);
      _rt.start();
    });
  }

  /// null = "No la veo".
  void _answer(LandoltOrientation? answer) {
    if (!_showing || _gap != null || !_guard.acceptsAnswers) return;
    hapticTap();
    final shown = _test.current;
    final wasPractice = shown.practice;
    _test.answer(
      answer,
      rtMs: _rt.elapsedMilliseconds,
      afterPause: _afterPause,
    );
    _afterPause = false;
    if (_test.finished) {
      _total.stop();
      _guard.active = false;
      setState(() => _stage = _Stage.done);
      widget.onDone(
        _test.result(
          widget.eye,
          distancePauses: _pauses,
          faceLost: _faceLost,
          durationMs: _total.elapsedMilliseconds,
        ),
      );
      return;
    }
    if (_test.needsReexplain) {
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
    _test.explained();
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
      title: 'Sensibilidad al contraste',
      step: FlowStep.contrast,
      illustration: const LandoltIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: [
        'Mantén tapado el ojo ${widget.eye.coveredAdjective} con la palma, '
            'sin apretarlo, y el teléfono a 40 cm.',
        'Verás un anillo grande con una abertura. Esta vez el tamaño no '
            'cambia: lo que cambia es el color, que se irá aclarando hasta '
            'parecerse al blanco del fondo.',
        'Toca la flecha que apunta hacia la abertura. Solo hay 4 '
            'direcciones: arriba, abajo, izquierda y derecha.',
        'Cuando cueste verlo, fíjate bien y elige la flecha que te parezca. '
            'Toca «No la veo» solo si no ves ningún anillo.',
        'Primero harás 2 anillos de práctica. En la práctica te diremos si '
            'acertaste; en la prueba ya no.',
      ],
      example: DirectionAnswerExample(
        orientation: LandoltOrientation.up,
        dpi: widget.dpi,
      ),
      exampleTitle: 'Así se responde',
      primaryLabel: 'Empezar la práctica',
      onPrimary: _start,
      onExit: widget.onExit,
    ),
    _Stage.distance => widget.distanceCheck(_resume),
    _Stage.practice || _Stage.test => _testView(),
    _Stage.feedback => PracticeFeedback(
      step: FlowStep.contrast,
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
          ? 'Terminó la práctica. Ahora empieza la prueba: el anillo se irá '
                'aclarando y ya no te diremos si aciertas. Si dudas, elige '
                'la flecha que te parezca.'
          : 'Ahora un anillo más de práctica.',
      continueLabel: _showStage == _Stage.test
          ? 'Empezar la prueba'
          : 'Siguiente práctica',
      onContinue: _afterFeedback,
      onExit: widget.onExit,
    ),
    _Stage.reexplain => InstructionView(
      title: 'Vamos otra vez',
      step: FlowStep.contrast,
      illustration: const LandoltIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: [
        'Busca el corte del anillo: es un hueco en el borde.',
        'Toca la flecha que apunta hacia ese hueco, como si el anillo '
            'señalara con él.',
        'Mantén tapado el ojo ${widget.eye.coveredAdjective} y el teléfono a '
            'la misma distancia.',
      ],
      primaryLabel: 'Intentar de nuevo',
      onPrimary: _retryPractice,
      onExit: widget.onExit,
    ),
    _Stage.paused => PauseCover(
      step: FlowStep.contrast,
      monitor: widget.monitor,
      demo: widget.demo,
      onContinue: () => setState(() => _stage = _Stage.distance),
      onExit: widget.onExit,
    ),
    _Stage.done => const TestScaffold(body: SizedBox.shrink()),
  };

  String get _progress {
    if (_test.current.practice) {
      return 'Práctica · ${widget.eye.label}';
    }
    return '${widget.eye.label} · Anillo ${_test.scoredAnswered + 1}';
  }

  Widget _testView() {
    final c = _test.current;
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
      // Blanco puro (RGB 255): el contraste se calcula sobre este fondo.
      body: RepaintBoundary(
        key: const ValueKey('stimulus'),
        child: ColoredBox(
          color: contrastBackground,
          child: _gap != null
              ? const SizedBox.expand()
              : Center(
                  child: Semantics(
                    image: true,
                    label: 'Anillo de la prueba',
                    child: LandoltC(
                      diameterPx: contrastDiameterPx(widget.dpi),
                      orientation: c.orientation,
                      color: Color(c.stimulus.argb),
                    ),
                  ),
                ),
        ),
      ),
      footer: AbsorbPointer(
        absorbing: _gap != null,
        child: DirectionPad(
          diagonals: false,
          unsureLabel: 'No la veo',
          onDirection: (d) => _answer(LandoltOrientation.values.byName(d.name)),
          onUnsure: () => _answer(null),
        ),
      ),
    );
  }
}

/// Fondo de la prueba: blanco puro, sin tintes del tema.
const contrastBackground = Color(0xFFFFFFFF);
