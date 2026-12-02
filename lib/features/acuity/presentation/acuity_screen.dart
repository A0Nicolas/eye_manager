import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/acuity.dart';
import 'distance_guard.dart';
import 'landolt_c.dart';

enum _Stage { intro, practice, distance, test, paused, done }

/// Agudeza de un ojo. No arranca ni detiene [monitor]: debe estar midiendo.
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

  /// Pausa en blanco antes de cada optotipo.
  static const gap = Duration(milliseconds: 300);

  @override
  State<AcuityScreen> createState() => _AcuityScreenState();
}

class _AcuityScreenState extends State<AcuityScreen> {
  late final _sequence = OrientationSequence(widget.random);
  late LandoltOrientation _orientation = _sequence.next();
  var _staircase = const AcuityStaircase();
  var _stage = _Stage.intro;
  var _retry = false;
  var _faceLost = false;
  var _pauses = 0;

  /// Intervalo en blanco con la entrada bloqueada: evita el toque doble.
  Timer? _gap;

  late final _guard = DistanceGuard(
    monitor: widget.monitor,
    demo: widget.demo,
    onPause: _pause,
    onUnwatched: () => _faceLost = true,
    onReturn: () {
      if (mounted && _stage == _Stage.test) setState(_present);
    },
  );

  @override
  void initState() {
    super.initState();
    _guard.active = false;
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

  void _pause(PauseCause cause) {
    _gap?.cancel();
    _gap = null;
    setState(() {
      _stage = _Stage.paused;
      if (cause == PauseCause.distance) _pauses++;
    });
  }

  void _startTest() {
    if (!mounted || _stage != _Stage.distance) return;
    setState(() {
      _stage = _Stage.test;
      _present();
    });
    _guard.active = true;
  }

  /// Presenta un optotipo nuevo tras el intervalo. También al reanudar: el
  /// interrumpido pudo verse de cerca, así que nunca se vuelve a mostrar.
  void _present() {
    _gap?.cancel();
    _gap = Timer(
      AcuityScreen.gap,
      () => setState(() {
        _gap = null;
        _orientation = _sequence.next();
      }),
    );
  }

  /// null = "No la distingo".
  void _practiceAnswer(LandoltOrientation? answer) {
    if (_stage != _Stage.practice) return;
    setState(() {
      if (answer == null || answer == _orientation) {
        _stage = _Stage.distance;
      } else {
        _retry = true;
      }
    });
  }

  void _answer(LandoltOrientation? answer) {
    if (_stage != _Stage.test || _gap != null || !_guard.acceptsAnswers) return;
    setState(() {
      _staircase = _staircase.answer(correct: answer == _orientation);
      if (_staircase.finished) {
        _stage = _Stage.done;
        _guard.active = false;
      } else {
        _present();
      }
    });
    if (_stage == _Stage.done) {
      widget.onDone(
        AcuityResult(
          eye: widget.eye,
          // Escalera por líneas hasta que T2 la reemplace: décimas × 10.
          logMarCenti: switch (_staircase.resultTenths) {
            final t? => t * 10,
            null => null,
          },
          faceLost: _faceLost,
          distancePauses: _pauses,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => switch (_stage) {
    _Stage.intro => InstructionView(
      title: 'Agudeza visual',
      step: FlowStep.acuity,
      illustration: const LandoltIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: const [
        'Verás un anillo con una abertura.',
        'Toca la flecha que indica hacia dónde está la abertura.',
        'Los anillos serán cada vez más pequeños. Si no ves la abertura, toca '
            '«No la distingo».',
      ],
      primaryLabel: 'Practicar',
      onPrimary: () => setState(() => _stage = _Stage.practice),
      onExit: widget.onExit,
    ),
    _Stage.practice => TestScaffold(
      onExit: widget.onExit,
      header: _header(
        _retry
            ? 'Práctica. Busca el corte del anillo e inténtalo otra vez'
            : 'Práctica. ¿Hacia dónde está la abertura?',
      ),
      body: _optotype(
        2 * AppSpacing.xxl * MediaQuery.devicePixelRatioOf(context),
      ),
      footer: _pad(_practiceAnswer),
    ),
    _Stage.distance => widget.distanceCheck(_startTest),
    _Stage.test => _test(),
    _Stage.paused => PauseCover(
      step: FlowStep.acuity,
      monitor: widget.monitor,
      demo: widget.demo,
      onContinue: () => setState(() => _stage = _Stage.distance),
      onExit: widget.onExit,
    ),
    _Stage.done => const TestScaffold(body: SizedBox.shrink()),
  };

  Widget _test() => TestScaffold(
    onExit: widget.onExit,
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header(
          '${widget.eye.label} · Figura ${_staircase.index + 1} '
          'de $optotypesPerLine',
        ),
        if (_staircase.lineTenths <= limitedResolutionMaxTenths)
          Text(
            'Resolución de pantalla limitada en este tamaño',
            style: AppText.caption.copyWith(color: AppColors.testInk),
          ),
      ],
    ),
    body: _gap != null
        ? const SizedBox.shrink()
        : _optotype(optotypeDiameterPx(_staircase.lineTenths, widget.dpi)),
    footer: AbsorbPointer(absorbing: _gap != null, child: _pad(_answer)),
  );

  Widget _header(String text) =>
      Text(text, style: AppText.label.copyWith(color: AppColors.testInk));

  Widget _optotype(double px) => Center(
    child: Semantics(
      image: true,
      label: 'Anillo de la prueba',
      child: LandoltC(diameterPx: px, orientation: _orientation),
    ),
  );

  Widget _pad(void Function(LandoltOrientation?) answer) => DirectionPad(
    onDirection: (d) => answer(switch (d) {
      OptotypeDirection.up => LandoltOrientation.up,
      OptotypeDirection.right => LandoltOrientation.right,
      OptotypeDirection.down => LandoltOrientation.down,
      OptotypeDirection.left => LandoltOrientation.left,
    }),
    onUnsure: () => answer(null),
  );
}
