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

/// Dial astigmático y duocromática de un ojo. No arranca ni detiene [monitor].
class RefractionScreen extends StatefulWidget {
  const RefractionScreen({
    super.key,
    required this.eye,
    required this.monitor,
    required this.demo,
    required this.distanceCheck,
    required this.onDone,
    required this.onExit,
  });
  final Eye eye;
  final DistanceMonitor monitor;
  final bool demo;
  final Widget Function(VoidCallback onReady) distanceCheck;
  final ValueChanged<RefractionResult> onDone;
  final VoidCallback onExit;

  @override
  State<RefractionScreen> createState() => _RefractionScreenState();
}

class _RefractionScreenState extends State<RefractionScreen> {
  var _stage = _Stage.distance;
  int? _dialHour;

  void _go(_Stage from, _Stage to) {
    if (!mounted || _stage != from) return;
    setState(() => _stage = to);
    _lock?.cancel();
    _lock = Timer(_lockTime, () => _lock = null);
    _guard.active = to == _Stage.dial || to == _Stage.duo;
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
    onPause: (_) => setState(() {
      _next = _stage;
      _stage = _Stage.paused;
    }),
  );

  @override
  void initState() {
    super.initState();
    _guard.active = false;
  }

  @override
  void didUpdateWidget(RefractionScreen old) {
    super.didUpdateWidget(old);
    _guard.update(widget.monitor, widget.demo);
  }

  @override
  void dispose() {
    _lock?.cancel();
    _guard.dispose();
    super.dispose();
  }

  void _answerDial(int? hour) {
    if (_stage != _Stage.dial || _lock != null || !_guard.acceptsAnswers) {
      return;
    }
    hapticTap();
    _dialHour = hour;
    _go(_Stage.dial, _Stage.duoIntro);
  }

  void _answerDuo(DuochromeAnswer answer) {
    if (_stage != _Stage.duo || _lock != null || !_guard.acceptsAnswers) return;
    hapticTap();
    _go(_Stage.duo, _Stage.done);
    widget.onDone(
      RefractionResult(
        eye: widget.eye,
        dialClockHour: _dialHour,
        duochrome: answer,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => switch (_stage) {
    _Stage.distance => widget.distanceCheck(() => _go(_Stage.distance, _next)),
    _Stage.dialIntro => InstructionView(
      title: 'Dial de líneas',
      step: FlowStep.refraction,
      illustration: const DialIllustration(),
      badge: EyeBadge(eye: widget.eye),
      points: const [
        'Verás líneas numeradas como un reloj. Mira el centro.',
        'Elige la línea que veas más negra y nítida, o «Todas iguales».',
      ],
      primaryLabel: 'Ver las líneas',
      onPrimary: () => _tapTo(_Stage.dialIntro, _Stage.dial),
      onExit: widget.onExit,
    ),
    _Stage.dial => _testScreen(
      question: '¿Qué línea ves más nítida?',
      stimulus: LayoutBuilder(
        builder: (context, box) => SizedBox.square(
          dimension: min(
            _stimulusSide(context),
            min(box.maxWidth, box.maxHeight),
          ),
          child: const AstigmaticDial(),
        ),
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
        'Verás los mismos anillos negros en dos lados: rojo a la izquierda y '
            'verde a la derecha.',
        'Elige el lado donde los anillos se ven más nítidos, no el color más '
            'brillante. Si no notas diferencia, toca «Iguales».',
      ],
      primaryLabel: 'Ver los anillos',
      onPrimary: () => _tapTo(_Stage.duoIntro, _Stage.duo),
      onExit: widget.onExit,
    ),
    _Stage.duo => _testScreen(
      question: '¿En qué lado ves los anillos más nítidos?',
      stimulus: Builder(
        builder: (context) => SizedBox(
          height: _stimulusSide(context),
          child: const DuochromePanel(),
        ),
      ),
      top: Row(
        children: [
          for (final label in ['Izquierda: rojo', 'Derecha: verde'])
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
        _row([
          _button('Lado rojo', () => _answerDuo(DuochromeAnswer.red)),
          _button('Lado verde', () => _answerDuo(DuochromeAnswer.green)),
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
  static const double _chrome = 8.5 * AppSpacing.xxl;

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
