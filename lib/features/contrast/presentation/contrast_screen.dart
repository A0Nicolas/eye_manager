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

enum _Stage { intro, distance, practice, reexplain, test, paused, done }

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
    setState(() {
      _stage = _showStage;
      _present();
    });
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
        'Mantén tapado el ojo ${widget.eye.coveredAdjective}.',
        'Verás un anillo grande con una abertura. Toca la flecha que indica '
            'hacia dónde está abierto.',
        'El anillo se irá aclarando hasta parecerse al fondo. Si dudas, '
            'elige la flecha que te parezca; toca «No la veo» solo si no ves '
            'nada.',
        'Primero haremos 2 de práctica, que no cuentan.',
      ],
      primaryLabel: 'Empezar',
      onPrimary: _start,
      onExit: widget.onExit,
    ),
    _Stage.distance => widget.distanceCheck(_resume),
    _Stage.practice || _Stage.test => _testView(),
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
      return 'Práctica. ¿Hacia dónde está la abertura?';
    }
    return '${widget.eye.label} · Contraste, anillo '
        '${_test.scoredAnswered + 1}';
  }

  Widget _testView() {
    final c = _test.current;
    return TestScaffold(
      onExit: widget.onExit,
      header: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              _progress,
              style: AppText.label.copyWith(color: AppColors.testInk),
            ),
          ),
          IconButton(
            tooltip: 'Pausa',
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
