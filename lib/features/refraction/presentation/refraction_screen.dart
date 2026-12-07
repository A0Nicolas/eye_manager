import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../acuity/presentation/distance_guard.dart';
import '../domain/refraction.dart';
import 'stimuli.dart';

enum _Stage { distance, dialIntro, dial, duoIntro, duo, paused, done }

/// Dial astigmático (3 veces, girado) y duocromática (4 veces, alternando
/// el lado del rojo) de un ojo. No arranca ni detiene [monitor].
class RefractionScreen extends StatefulWidget {
  const RefractionScreen({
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
  });

  /// false = la distancia ya se comprobó para este ojo (justo antes, en la
  /// agudeza): empieza por las instrucciones. Toda pausa vuelve a comprobarla.
  final bool checkFirst;
  final Random? random;
  final Eye eye;

  /// Puntos por pulgada reales: los estímulos tienen tamaño físico.
  final double dpi;
  final DistanceMonitor monitor;
  final bool demo;
  final Widget Function(VoidCallback onReady) distanceCheck;
  final ValueChanged<RefractionResult> onDone;
  final VoidCallback onExit;

  @override
  State<RefractionScreen> createState() => _RefractionScreenState();
}

class _RefractionScreenState extends State<RefractionScreen> {
  late var _stage = widget.checkFirst ? _Stage.distance : _Stage.dialIntro;
  late final _random = widget.random ?? Random();
  late final _rotations = dialOrder(_random);
  late final _redOnLeft = duoRedOnLeft(_random);
  final _dialMeridians = <int?>[];
  final _duoAnswers = <DuochromeAnswer>[];

  /// Diámetro de las líneas del último dial mostrado, en mm.
  double? _dialMm;

  /// Blanco breve entre presentaciones para que se note el cambio.
  bool _blank = false;
  Timer? _blankTimer;

  void _go(_Stage from, _Stage to) {
    if (!mounted || _stage != from) return;
    setState(() => _stage = to);
    _lockInput();
    _guard.active = to == _Stage.dial || to == _Stage.duo;
  }

  void _lockInput() {
    _lock?.cancel();
    _lock = Timer(_lockTime, () => _lock = null);
  }

  /// Siguiente presentación de la misma etapa, tras un blanco.
  void _nextPresentation() {
    _lockInput();
    _blankTimer?.cancel();
    setState(() => _blank = true);
    _blankTimer = Timer(_lockTime, () {
      if (mounted) setState(() => _blank = false);
    });
  }

  /// Tras cada cambio se ignoran los toques: un toque doble no debe responder
  /// la pantalla siguiente.
  static const _lockTime = Duration(milliseconds: 300);
  Timer? _lock;

  void _tapTo(_Stage from, _Stage to) {
    if (_lock == null) _go(from, to);
  }

  /// Adónde ir tras comprobar la distancia.
  var _next = _Stage.dialIntro;

  late final _guard = DistanceGuard(
    monitor: widget.monitor,
    demo: widget.demo,
    // Siempre con un ojo tapado.
    monocular: true,
    onPause: (_) => setState(() {
      _next = _stage;
      _stage = _Stage.paused;
      _blankTimer?.cancel();
      _blank = false;
    }),
  );

  @override
  void initState() {
    super.initState();
    _guard.active = false;
    if (!widget.checkFirst) _lockInput();
  }

  @override
  void didUpdateWidget(RefractionScreen old) {
    super.didUpdateWidget(old);
    _guard.update(widget.monitor, widget.demo);
  }

  @override
  void dispose() {
    _lock?.cancel();
    _blankTimer?.cancel();
    _guard.dispose();
    super.dispose();
  }

  bool _accepts(_Stage stage) =>
      _stage == stage && _lock == null && !_blank && _guard.acceptsAnswers;

  void _answerDial(int? hour) {
    if (!_accepts(_Stage.dial)) return;
    hapticTap();
    final rotation = _rotations[_dialMeridians.length];
    _dialMeridians.add(hour == null ? null : dialMeridianDeg(hour, rotation));
    if (_dialMeridians.length < _rotations.length) {
      _nextPresentation();
    } else {
      _go(_Stage.dial, _Stage.duoIntro);
    }
  }

  void _answerDuo(DuochromeAnswer answer) {
    if (!_accepts(_Stage.duo)) return;
    hapticTap();
    _duoAnswers.add(answer);
    if (_duoAnswers.length < duoPresentations) {
      _nextPresentation();
      return;
    }
    _go(_Stage.duo, _Stage.done);
    widget.onDone(
      refractionResult(
        widget.eye,
        dialMeridians: _dialMeridians,
        duochromeAnswers: _duoAnswers,
        dialLineArcmin: drawnDialLineArcmin(widget.dpi),
        dialDiameterMm: _dialMm,
      ),
    );
  }

  bool get _redLeft =>
      _redOnLeft[min(_duoAnswers.length, duoPresentations - 1)];

  @override
  Widget build(BuildContext context) => switch (_stage) {
    _Stage.distance => widget.distanceCheck(() => _go(_Stage.distance, _next)),
    _Stage.dialIntro => InstructionView(
      title: 'Dial de líneas',
      step: FlowStep.refraction,
      illustration: const DialIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: const [
        'Verás 12 grupos de tres líneas finas, numerados como un reloj. '
            'Mira el círculo blanco del centro.',
        'Lo normal es verlas todas iguales. Si un grupo se ve más negro o '
            'nítido, elígelo; si no, toca «Todas iguales».',
        'Se repite 3 veces con el dial un poco girado.',
      ],
      primaryLabel: 'Ver las líneas',
      onPrimary: () => _tapTo(_Stage.dialIntro, _Stage.dial),
      onExit: widget.onExit,
    ),
    _Stage.dial => _testScreen(
      question:
          'Dial ${min(_dialMeridians.length + 1, _rotations.length)} de '
          '${_rotations.length}. ¿Qué grupo ves más negro?',
      stimulus: LayoutBuilder(
        builder: (context, box) {
          final side = min(
            _stimulusSide(context),
            min(box.maxWidth, box.maxHeight),
          );
          final dpr = MediaQuery.devicePixelRatioOf(context);
          // Se registra el diámetro real: en pantallas pequeñas no llega a
          // 60 mm.
          _dialMm =
              AstigmaticDial.diameter(side, widget.dpi, dpr) *
              dpr /
              widget.dpi *
              25.4;
          return SizedBox.square(
            dimension: side,
            child: _blank || _dialMeridians.length >= _rotations.length
                ? null
                : AstigmaticDial(
                    dpi: widget.dpi,
                    rotationDeg: _rotations[_dialMeridians.length],
                  ),
          );
        },
      ),
      answers: [
        _button('Todas iguales', () => _answerDial(null)),
        for (final row in [dialHours.take(3), dialHours.skip(3)])
          _row([
            for (final h in row)
              _button(dialLineLabel(h), () => _answerDial(h)),
          ]),
      ],
    ),
    _Stage.duoIntro => InstructionView(
      title: 'Rojo y verde',
      step: FlowStep.refraction,
      illustration: const DuochromeIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: const [
        'Verás los mismos anillos negros pequeños sobre rojo y sobre verde.',
        'Lo normal es verlos igual de nítidos: en ese caso toca «Iguales». '
            'Elige un color solo si allí se ven más nítidos, no más '
            'brillantes.',
        'Se repite 4 veces y los colores cambian de lado. Es una prueba '
            'experimental.',
      ],
      primaryLabel: 'Ver los anillos',
      onPrimary: () => _tapTo(_Stage.duoIntro, _Stage.duo),
      onExit: widget.onExit,
    ),
    _Stage.duo => _testScreen(
      question:
          'Rojo y verde ${min(_duoAnswers.length + 1, duoPresentations)} de '
          '$duoPresentations. ¿Dónde ves los anillos más nítidos?',
      stimulus: Builder(
        builder: (context) => SizedBox(
          height: _stimulusSide(context),
          child: _blank
              ? null
              : DuochromePanel(dpi: widget.dpi, redOnLeft: _redLeft),
        ),
      ),
      top: Row(
        children: [
          for (final label
              in _redLeft
                  ? ['Izquierda: rojo', 'Derecha: verde']
                  : ['Izquierda: verde', 'Derecha: rojo'])
            Expanded(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: AppText.label.copyWith(color: AppColors.testInk),
              ),
            ),
        ],
      ),
      answers: [
        // Cada botón bajo el lado de su color.
        _row([
          for (final red in _redLeft ? [true, false] : [false, true])
            red
                ? _button('Lado rojo', () => _answerDuo(DuochromeAnswer.red))
                : _button(
                    'Lado verde',
                    () => _answerDuo(DuochromeAnswer.green),
                  ),
        ]),
        _button('Iguales', () => _answerDuo(DuochromeAnswer.equal)),
      ],
    ),
    _Stage.paused => PauseCover(
      step: FlowStep.refraction,
      monitor: widget.monitor,
      demo: widget.demo,
      onContinue: () => _go(_Stage.paused, _Stage.distance),
      onExit: widget.onExit,
    ),
    _Stage.done => const TestScaffold(body: SizedBox.shrink()),
  };

  /// Alto reservado para pregunta y respuestas, con letra ampliada.
  static const double _chrome = 9 * AppSpacing.xxl;

  /// Depende solo de la pantalla, no del tamaño de letra.
  double _stimulusSide(BuildContext context) {
    final s = MediaQuery.paddingOf(context)
        .deflateSize(MediaQuery.sizeOf(context));
    return min(s.width - 2 * AppSpacing.md, max(s.height - _chrome, 0));
  }

  /// La letra de controles se limita a 1,3 para que no reduzca el estímulo.
  Widget _testScreen({
    required String question,
    required Widget stimulus,
    required List<Widget> answers,
    Widget? top,
  }) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Theme(
      data: Theme.of(context).copyWith(splashFactory: NoSplash.splashFactory),
      child: TestScaffold(
        onExit: widget.onExit,
        header: Text(
          '${widget.eye.label}. $question',
          style: AppText.label.copyWith(color: AppColors.testInk),
        ),
        body: Column(
          children: [
            ?top,
            Expanded(child: Center(child: stimulus)),
          ],
        ),
        footer: Column(spacing: AppSpacing.sm, children: answers),
      ),
    ),
  );

  Widget _button(String label, VoidCallback onPressed) =>
      SecondaryButton(label: label, onPressed: onPressed);

  Widget _row(List<Widget> children) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [for (final c in children) Expanded(child: c)],
    ),
  );
}
