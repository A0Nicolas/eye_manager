import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/color_exam.dart';
import '../domain/plates.dart';
import 'plate_view.dart';

/// Pausa en blanco entre láminas: evita que un toque doble responda dos.
const Duration plateGap = Duration(milliseconds: 500);

enum _Stage {
  instructions,
  practice,
  practiceDone,
  scored,
  classificationIntro,
  classification,
  done;

  bool get showsPlate =>
      this == practice || this == scored || this == classification;
  bool get timed => this == practice || this == scored;
}

/// Prueba de visión cromática: instrucciones, práctica, 21 láminas y, si hace
/// falta, láminas de clasificación.
class ColorTestScreen extends StatefulWidget {
  const ColorTestScreen({
    super.key,
    required this.onDone,
    required this.onExit,
    this.random,
    @visibleForTesting this.now,
  });
  final ValueChanged<ColorResult> onDone;
  final VoidCallback onExit;
  final math.Random? random;

  /// Reloj monótono; solo se sustituye en pruebas.
  final Duration Function()? now;

  @override
  State<ColorTestScreen> createState() => _ColorTestScreenState();
}

class _ColorTestScreenState extends State<ColorTestScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _stopwatch = Stopwatch()..start();
  late final ColorExam _exam = ColorExam(widget.random ?? math.Random());
  late final Ticker _ticker;
  final _elapsed = ValueNotifier(Duration.zero);

  _Stage _stage = _Stage.instructions;

  /// Lámina a la vista; null durante la transición en blanco.
  Plate? _plate;

  /// Cambia con cada lámina e interrupción: invalida los avisos tardíos.
  int _turn = 0;
  bool _accepting = false;
  bool _paused = false;
  bool _covered = false;
  Duration _startedAt = Duration.zero;
  Timer? _timer;

  Duration get _sinceStart =>
      (widget.now?.call() ?? _stopwatch.elapsed) - _startedAt;

  @override
  void initState() {
    super.initState();
    // Solo refresca el anillo; el límite lo fijan el reloj y el temporizador.
    _ticker = createTicker((_) => _elapsed.value = _sinceStart);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Un diálogo encima (por ejemplo, el de salida) también interrumpe.
    final covered = ModalRoute.isCurrentOf(context) == false;
    if (covered && !_covered) _interrupt();
    _covered = covered;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) setState(_interrupt);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _ticker.dispose();
    _elapsed.dispose();
    super.dispose();
  }

  /// Oculta la lámina y pausa. Si ya se había visto, se cambia por otra.
  void _interrupt() {
    if (!_stage.showsPlate || _paused) return;
    final seen = _plate != null;
    _clearPlate();
    _paused = true;
    if (!seen) return;
    switch (_stage) {
      case _Stage.practice:
        _exam.replacePractice();
      case _Stage.scored:
        _exam.replaceScored();
      default:
        _exam.replaceClassification();
    }
  }

  void _clearPlate() {
    _turn++;
    _timer?.cancel();
    _ticker.stop();
    _accepting = false;
    _plate = null;
  }

  /// Entra en [stage], o en su lámina siguiente, pasando por el blanco.
  void _enter(_Stage stage) {
    setState(() {
      _clearPlate();
      _stage = stage;
      _paused = false;
    });
    _elapsed.value = Duration.zero;
    if (stage.showsPlate) _prepare(_turn);
  }

  /// Genera la lámina con el blanco ya en pantalla y la muestra al terminarlo.
  void _prepare(int turn) => _afterFrames(2, turn, () {
    final plate = Plate.generate(switch (_stage) {
      _Stage.practice => _exam.practice,
      _Stage.scored => _exam.scored[_exam.scoredIndex],
      _ => _exam.classification[_exam.classificationIndex],
    });
    _timer = Timer(plateGap, () {
      setState(() => _plate = plate);
      // El primer cuadro la pinta; en el segundo ya se envió a la pantalla.
      _afterFrames(2, turn, _start);
    });
  });

  void _afterFrames(int frames, int turn, VoidCallback action) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || turn != _turn) return;
      frames > 1 ? _afterFrames(frames - 1, turn, action) : action();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  void _start() {
    setState(() => _accepting = true);
    if (!_stage.timed) return;
    _startedAt += _sinceStart;
    _timer = Timer(ColorProtocol.timeLimit, () => _finishPlate(expired: true));
    _ticker.start();
  }

  void _finishPlate({int? digit, bool expired = false}) {
    if (!_accepting) return;
    if (_stage == _Stage.practice) {
      _exam.replacePractice();
      _enter(_Stage.practiceDone);
      return;
    }
    if (expired || _sinceStart >= ColorProtocol.timeLimit) {
      _exam.timeout();
    } else {
      _exam.answer(digit);
    }
    if (!_exam.scoredDone) {
      _enter(_Stage.scored);
    } else if (_exam.needsClassification) {
      _enter(_Stage.classificationIntro);
    } else {
      _complete();
    }
  }

  void _classify(ClassificationAnswer answer) {
    if (!_accepting) return;
    _exam.classifyCurrent(answer);
    _exam.classificationDone ? _complete() : _enter(_Stage.classification);
  }

  void _complete() {
    _enter(_Stage.done);
    widget.onDone(_exam.result);
  }

  @override
  Widget build(BuildContext context) {
    if (_paused) {
      return _page(
        title: 'Prueba en pausa',
        text:
            'Tus respuestas se conservan. Si estabas viendo una lámina, la '
            'cambiaremos por otra. Vuelve a ponerte a 40 cm y continúa.',
        primary: 'Continuar',
        onPrimary: () => _enter(_stage),
      );
    }
    return switch (_stage) {
      _Stage.instructions => InstructionView(
        title: 'Visión del color',
        step: FlowStep.color,
        illustration: const PlatesIllustration(),
        points: const [
          'Mantén ambos ojos abiertos y el teléfono a 40 cm, de frente.',
          'Cada lámina tiene un número formado por puntos. Tócalo en el '
              'teclado.',
          'Tienes 3 segundos por lámina. Si no lo distingues, toca '
              '«No veo número».',
          'Primero harás una lámina de práctica, que no cuenta.',
        ],
        notice:
            'Apaga el protector ocular y los demás filtros de pantalla: '
            'cambian los colores.',
        noticeKind: StatusKind.warning,
        primaryLabel: 'Hacer la práctica',
        onPrimary: () => _enter(_Stage.practice),
        onExit: widget.onExit,
      ),
      _Stage.practiceDone => _page(
        title: 'Práctica terminada',
        text:
            'Ahora verás ${ColorProtocol.scoredPlates} láminas seguidas, con '
            '3 segundos para cada una. Responde con un solo toque.',
        primary: 'Comenzar la prueba',
        onPrimary: () => _enter(_Stage.scored),
        secondary: SecondaryButton(
          label: 'Repetir la práctica',
          icon: Icons.replay_rounded,
          onPressed: () => _enter(_Stage.practice),
        ),
      ),
      _Stage.classificationIntro => _page(
        title: 'Últimas láminas',
        text:
            'Quedan ${ColorProtocol.classificationPlates} láminas, sin límite '
            'de tiempo. En cada una, indica qué número ves con más claridad.',
        primary: 'Continuar',
        onPrimary: () => _enter(_Stage.classification),
      ),
      _Stage.practice || _Stage.scored => _buildTimed(),
      _Stage.classification => _buildClassification(),
      _Stage.done => const TestScaffold(body: SizedBox.shrink()),
    };
  }

  Widget _page({
    required String title,
    required String text,
    required String primary,
    required VoidCallback onPrimary,
    Widget? secondary,
  }) => FlowScaffold(
    title: title,
    step: FlowStep.color,
    onExit: widget.onExit,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(label: primary, onPressed: onPrimary),
        if (secondary != null) ...[
          const SizedBox(height: AppSpacing.sm),
          secondary,
        ],
      ],
    ),
    body: Text(text, style: AppText.body),
  );

  Widget _buildTimed() => _test(
    header: Row(
      children: [
        RepaintBoundary(
          child: ValueListenableBuilder(
            valueListenable: _elapsed,
            builder: (context, elapsed, _) {
              final limit = ColorProtocol.timeLimit.inMicroseconds;
              final left = math.max(0, limit - elapsed.inMicroseconds);
              return CountdownRing(
                remaining: left / limit,
                seconds: (left / Duration.microsecondsPerSecond).ceil(),
                size: AppSpacing.control,
              );
            },
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _headerText(
            _stage == _Stage.practice
                ? 'Práctica'
                : 'Lámina ${_exam.scoredIndex + 1} de '
                      '${ColorProtocol.scoredPlates}',
          ),
        ),
      ],
    ),
    footer: NumericKeypad(
      enabled: _accepting,
      onDigit: (digit) => _finishPlate(digit: digit),
      onNone: _finishPlate,
    ),
  );

  Widget _buildClassification() {
    final spec = _exam.classification[_exam.classificationIndex];
    Widget option(ClassificationAnswer answer, String label) => ChoiceTile(
      label: label,
      selected: false,
      onTap: _accepting ? () => _classify(answer) : null,
    );
    // Durante el blanco no se anuncian los dígitos.
    Widget digit(ClassificationAnswer answer, int d) =>
        Expanded(child: option(answer, _plate == null ? '' : 'El $d'));
    final digits = [
      digit(ClassificationAnswer.protanDigit, spec.digit),
      const SizedBox(width: AppSpacing.sm),
      digit(ClassificationAnswer.deutanDigit, spec.secondDigit!),
    ];
    return _test(
      header: _headerText('¿Qué número ves con más claridad?'),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: spec.firstOnLeft ? digits : digits.reversed.toList()),
          const SizedBox(height: AppSpacing.sm),
          option(ClassificationAnswer.both, 'Ambos por igual'),
          const SizedBox(height: AppSpacing.sm),
          option(ClassificationAnswer.none, 'Ninguno'),
        ],
      ),
    );
  }

  Widget _headerText(String text) =>
      Text(text, style: AppText.label.copyWith(color: AppColors.testInk));

  /// Pantalla de estímulo. No escala la letra, para que la lámina mida lo mismo
  /// con cualquier ajuste del sistema.
  Widget _test({required Widget header, required Widget footer}) =>
      MediaQuery.withNoTextScaling(
        child: TestScaffold(
          onExit: widget.onExit,
          header: SizedBox(
            height: AppSpacing.control,
            child: Align(alignment: Alignment.centerLeft, child: header),
          ),
          footer: footer,
          body: _plate == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  child: PlateView(plate: _plate!),
                ),
        ),
      );
}
