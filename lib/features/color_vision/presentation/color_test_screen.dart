import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/color_exam.dart';
import '../domain/plates.dart';
import 'color_inputs.dart';
import 'plate_view.dart';

/// Pausa en blanco entre estímulos: evita que un toque doble responda dos.
const Duration plateGap = Duration(milliseconds: 500);

enum _Stage {
  platesIntro,
  demo,
  demoDone,
  plates,
  ladderIntro,
  ladderDemo,
  ladderDemoDone,
  ladder,
  done;

  bool get showsStimulus =>
      this == demo || this == plates || this == ladderDemo || this == ladder;
  bool get quadrants => this == ladderDemo || this == ladder;

  /// Las prácticas no tienen límite de tiempo: se aprende sin prisa.
  bool get timed => this == plates || this == ladder;
}

const _shapeNames = {
  FigureShape.circle: 'un círculo',
  FigureShape.cross: 'una cruz',
  FigureShape.triangle: 'un triángulo',
};

/// Lámina de ejemplo de las instrucciones de la escalera: dos figuras por
/// luminancia, que ve todo el mundo.
const PlateSpec ladderExampleSpec = PlateSpec.ladderDemo(
  seed: 11,
  figures: [
    PlateFigure(
      quadrant: 1,
      axis: PlateAxis.achromatic,
      shape: FigureShape.circle,
    ),
    PlateFigure(
      quadrant: 2,
      axis: PlateAxis.achromatic,
      shape: FigureShape.cross,
    ),
  ],
);

/// Prueba de visión del color en dos bloques, cada uno con sus
/// instrucciones y su práctica: cribado con números (láminas
/// pseudoisocromáticas generadas) y escalera de saturación por eje, donde se
/// tocan los cuadrantes con figura.
class ColorTestScreen extends StatefulWidget {
  const ColorTestScreen({
    super.key,
    required this.onDone,
    required this.onExit,
    this.random,
    this.dpi,
    @visibleForTesting this.now,
  });
  final ValueChanged<ColorResult> onDone;
  final VoidCallback onExit;
  final math.Random? random;

  /// Ya no se usa: era el tamaño de la C de la prueba de anillos (CCT),
  /// retirada en la fase 3. Se conserva para no romper a quien lo pasa.
  final double? dpi;

  /// Reloj monótono; solo se sustituye en pruebas.
  final Duration Function()? now;

  @override
  State<ColorTestScreen> createState() => _ColorTestScreenState();
}

class _ColorTestScreenState extends State<ColorTestScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _stopwatch = Stopwatch()..start();
  late final math.Random _random = widget.random ?? math.Random();
  late final ColorExam _exam = ColorExam(_random);
  late final Plate _example = Plate.generate(ladderExampleSpec);
  late final Ticker _ticker;
  final _elapsed = ValueNotifier(Duration.zero);

  _Stage _stage = _Stage.platesIntro;

  /// Lámina a la vista; null durante la transición en blanco y tras el
  /// tiempo de observación.
  Plate? _plate;

  /// Cifras escritas en la lámina actual (cribado).
  final List<int> _entry = [];

  /// Cuadrantes marcados en la lámina actual (escalera).
  final Set<int> _taps = {};

  /// Corrección de la última práctica (texto) y si acertó.
  String _practiceMessage = '';
  bool _practiceCorrect = false;

  /// Cambia con cada estímulo e interrupción: invalida los avisos tardíos.
  int _turn = 0;
  bool _accepting = false;
  bool _paused = false;
  bool _covered = false;
  Duration _startedAt = Duration.zero;
  Timer? _timer;

  Duration get _sinceStart =>
      (widget.now?.call() ?? _stopwatch.elapsed) - _startedAt;

  PlateSpec get _spec => switch (_stage) {
    _Stage.demo => _exam.demo,
    _Stage.ladderDemo => _exam.ladderDemo,
    _ => _exam.current,
  };

  Duration get _limit => _stage.quadrants
      ? ColorProtocol.ladderTimeLimit
      : ColorProtocol.timeLimit;

  Duration get _grace => _stage.quadrants
      ? ColorProtocol.ladderAnswerGrace
      : ColorProtocol.answerGrace;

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

  /// Oculta la lámina y pausa. Si ya se había visto (o se estaba
  /// respondiendo), se cambia por otra del mismo tipo y nivel.
  void _interrupt() {
    if (!_stage.showsStimulus || _paused) return;
    final seen = _accepting || _plate != null;
    _clearStimulus();
    _paused = true;
    if (!seen) return;
    switch (_stage) {
      case _Stage.demo:
        _exam.replaceDemo();
      case _Stage.ladderDemo:
        _exam.replaceLadderDemo();
      default:
        _exam.replaceCurrent();
    }
  }

  void _clearStimulus() {
    _turn++;
    _timer?.cancel();
    _ticker.stop();
    _accepting = false;
    _plate = null;
    _entry.clear();
    _taps.clear();
  }

  /// Entra en [stage], o en su lámina siguiente, pasando por el blanco.
  void _enter(_Stage stage) {
    setState(() {
      _clearStimulus();
      _stage = stage;
      _paused = false;
    });
    _elapsed.value = Duration.zero;
    if (stage.showsStimulus) _prepare(_turn);
  }

  /// Genera la lámina con el blanco ya en pantalla y la muestra al terminar.
  void _prepare(int turn) => _afterFrames(2, turn, () {
    final plate = Plate.generate(_spec);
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
    _startedAt += _sinceStart;
    if (!_stage.timed) return;
    _timer = Timer(_limit, _hidePlate);
    _ticker.start();
  }

  /// Fin del tiempo de observación: se oculta la lámina y queda un margen
  /// para terminar de responder.
  void _hidePlate() {
    if (!mounted) return;
    setState(() => _plate = null);
    _timer = Timer(_grace, _expire);
  }

  /// Fin del tiempo: lo que haya escrito o marcado cuenta como respuesta.
  void _expire() {
    if (_stage.quadrants) {
      _taps.isEmpty
          ? _finishLadder(expired: true)
          : _finishLadder(taps: {..._taps}, force: true);
    } else {
      _entry.isEmpty
          ? _finishPlate(expired: true)
          : _finishPlate(number: _entryNumber, force: true);
    }
  }

  int get _entryNumber => _entry.fold(0, (a, d) => a * 10 + d);

  int get _rtMs => _sinceStart.inMilliseconds;

  bool _late(bool force, bool empty) =>
      !force && empty && _sinceStart >= _limit + _grace;

  void _digit(int d) {
    if (!_accepting) return;
    setState(() => _entry.add(d));
    if (_entry.length >= _spec.slots) _finishPlate(number: _entryNumber);
  }

  void _finishPlate({int? number, bool expired = false, bool force = false}) {
    if (!_accepting) return;
    if (_stage == _Stage.demo) {
      final expected = _exam.demo.number;
      _practiceCorrect = number == expected;
      _practiceMessage = _practiceCorrect
          ? 'Acertaste: la lámina tenía el número $expected.'
          : number == null
          ? 'La lámina tenía el número $expected. Mira los puntos de otro '
                'color que forman el número.'
          : 'La lámina tenía el número $expected y escribiste $number. '
                'Mira con calma los puntos de otro color que forman el '
                'número.';
      _exam.replaceDemo();
      _enter(_Stage.demoDone);
      return;
    }
    if (expired || _late(force, _entry.isEmpty)) {
      _exam.timeout(rtMs: _rtMs);
    } else {
      _exam.answerNumber(number, rtMs: _rtMs);
    }
    _next();
  }

  void _toggle(int q) {
    if (!_accepting) return;
    setState(() => _taps.contains(q) ? _taps.remove(q) : _taps.add(q));
  }

  void _finishLadder({
    Set<int> taps = const {},
    bool expired = false,
    bool force = false,
  }) {
    if (!_accepting) return;
    if (_stage == _Stage.ladderDemo) {
      final figures = _exam.ladderDemo.figures;
      final expected = {for (final f in figures) f.quadrant};
      final where = [
        for (final f in figures)
          '${_shapeNames[f.shape]} ${_quadrantPhrase(f.quadrant)}',
      ].join(' y ');
      _practiceCorrect =
          expected.length == taps.length && expected.containsAll(taps);
      _practiceMessage = _practiceCorrect
          ? 'Acertaste: había $where.'
          : 'Había $where. Marca solo los cuadrantes donde ves una figura y '
                'luego toca «Listo».';
      _exam.replaceLadderDemo();
      _enter(_Stage.ladderDemoDone);
      return;
    }
    if (expired || _late(force, taps.isEmpty && _taps.isEmpty)) {
      _exam.timeout(rtMs: _rtMs);
    } else {
      _exam.answerTaps(taps, rtMs: _rtMs);
    }
    _next();
  }

  void _next() {
    if (_exam.done) {
      _enter(_Stage.done);
      widget.onDone(_exam.result);
    } else if (_stage == _Stage.plates && _exam.screeningDone) {
      _enter(_Stage.ladderIntro);
    } else {
      _enter(_stage);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_paused) {
      return _page(
        title: 'Prueba en pausa',
        text:
            'Tus respuestas se conservan. Si estabas viendo una lámina, la '
            'cambiaremos por otra. Vuelve a ponerte a 40 cm y toca '
            '«Continuar».',
        primary: 'Continuar',
        onPrimary: () => _enter(_stage),
      );
    }
    return switch (_stage) {
      _Stage.platesIntro => InstructionView(
        title: 'Visión del color: números',
        step: FlowStep.color,
        illustration: const PlatesIllustration(),
        points: const [
          'Destapa los dos ojos: esta prueba se hace con ambos ojos '
              'abiertos. Mantén el teléfono a 40 cm, de frente.',
          'Verás un círculo lleno de puntos de colores. Algunos puntos, de '
              'otro color, forman un número de 1 o 2 cifras.',
          'Escribe el número con el teclado de abajo. Las casillas de '
              'arriba te dicen cuántas cifras tiene.',
          'Si solo ves una cifra, tócala y luego «Listo». Si no ves ningún '
              'número, toca «No veo número»: en algunas láminas es lo '
              'esperado.',
          'En la prueba, cada lámina se ve 3 segundos y luego se oculta; '
              'tendrás unos segundos más para escribir. Un círculo con '
              'números te muestra el tiempo que queda.',
          'Primero harás una práctica sin límite de tiempo, que no cuenta.',
        ],
        notice:
            'Apaga el protector ocular y los demás filtros de pantalla: '
            'cambian los colores.',
        noticeKind: StatusKind.warning,
        primaryLabel: 'Hacer la práctica',
        onPrimary: () => _enter(_Stage.demo),
        onExit: widget.onExit,
      ),
      _Stage.demoDone => _feedback(
        next:
            'Ahora vienen ${ColorProtocol.screeningPlates} láminas seguidas. '
            'Cada una se ve 3 segundos y luego se oculta, así que mírala '
            'enseguida. Responde una sola vez: ya no te diremos si '
            'aciertas.',
        primary: 'Empezar las láminas',
        onPrimary: () => _enter(_Stage.plates),
        repeatLabel: 'Repetir la práctica',
        onRepeat: () => _enter(_Stage.demo),
      ),
      _Stage.ladderIntro => InstructionView(
        title: 'Visión del color: figuras',
        step: FlowStep.color,
        illustration: SizedBox(
          height: 150,
          child: Semantics(
            label:
                'Ejemplo: lámina con un círculo arriba a la derecha y una '
                'cruz abajo a la izquierda',
            child: PlateView(plate: _example),
          ),
        ),
        points: const [
          'Sigue con los dos ojos abiertos y el teléfono a 40 cm.',
          'Ahora no hay números: verás figuras simples hechas de puntos de '
              'color (un círculo, una cruz o un triángulo). En el ejemplo '
              'hay un círculo arriba a la derecha y una cruz abajo a la '
              'izquierda.',
          'Imagina la lámina dividida en 4 partes: arriba izquierda, arriba '
              'derecha, abajo izquierda y abajo derecha. Puede haber figuras '
              'en ninguna, una o dos partes.',
          'Abajo hay un botón para cada parte. Toca cada parte donde veas una '
              'figura (queda marcada con ✓; tócala otra vez para quitarla) y '
              'luego «Listo». Si no ves ninguna, toca «No veo ninguna».',
          'En la prueba tendrás 5 segundos para mirar y 4 más para '
              'responder. Algunas figuras son muy tenues: es normal no verlas '
              'todas.',
          'Primero harás una práctica sin límite de tiempo, que no cuenta.',
        ],
        primaryLabel: 'Hacer la práctica',
        onPrimary: () => _enter(_Stage.ladderDemo),
        onExit: widget.onExit,
      ),
      _Stage.ladderDemoDone => _feedback(
        next:
            'Ahora vienen ${ColorProtocol.ladderPlates} láminas seguidas. '
            'Marca solo las partes donde veas una figura; si no ves ninguna, '
            'toca «No veo ninguna». Ya no te diremos si aciertas.',
        primary: 'Empezar las figuras',
        onPrimary: () => _enter(_Stage.ladder),
        repeatLabel: 'Repetir la práctica',
        onRepeat: () => _enter(_Stage.ladderDemo),
      ),
      _Stage.demo || _Stage.plates => _buildPlate(),
      _Stage.ladderDemo || _Stage.ladder => _buildLadder(),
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

  /// Corrección de la práctica y qué viene después.
  Widget _feedback({
    required String next,
    required String primary,
    required VoidCallback onPrimary,
    required String repeatLabel,
    required VoidCallback onRepeat,
  }) => FlowScaffold(
    title: _practiceCorrect ? '¡Muy bien!' : 'Fíjate en esto',
    step: FlowStep.color,
    onExit: widget.onExit,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: primary,
          icon: Icons.arrow_forward_rounded,
          onPressed: onPrimary,
        ),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: repeatLabel,
          icon: Icons.replay_rounded,
          onPressed: onRepeat,
        ),
      ],
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NoticeBanner(
          kind: _practiceCorrect ? StatusKind.ok : StatusKind.info,
          icon: _practiceCorrect
              ? Icons.check_circle_rounded
              : Icons.lightbulb_rounded,
          message: _practiceMessage,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(next, style: AppText.body),
      ],
    ),
  );

  static String _quadrantPhrase(int q) => switch (q) {
    0 => 'arriba a la izquierda',
    1 => 'arriba a la derecha',
    2 => 'abajo a la izquierda',
    _ => 'abajo a la derecha',
  };

  Widget _ring() => RepaintBoundary(
    child: ValueListenableBuilder(
      valueListenable: _elapsed,
      builder: (context, elapsed, _) {
        final limit = _limit.inMicroseconds;
        final left = math.max(0, limit - elapsed.inMicroseconds);
        return CountdownRing(
          remaining: left / limit,
          seconds: (left / Duration.microsecondsPerSecond).ceil(),
          size: AppSpacing.control,
        );
      },
    ),
  );

  Widget _buildPlate() => _test(
    header: Row(
      children: [
        if (_stage.timed) ...[_ring(), const SizedBox(width: AppSpacing.md)],
        Expanded(
          child: TestPrompt(
            question: '¿Qué número ves?',
            detail: _stage == _Stage.demo
                ? 'Práctica, sin límite de tiempo'
                : 'Lámina ${_exam.blockIndex} de '
                      '${ColorProtocol.screeningPlates}',
          ),
        ),
        if (_plate != null) EntrySlots(slots: _spec.slots, digits: _entry),
      ],
    ),
    footer: PlateKeypad(
      enabled: _accepting,
      onDigit: _digit,
      onNone: () => _finishPlate(),
      onDone: _entry.isEmpty ? null : () => _finishPlate(number: _entryNumber),
    ),
    body: _plate == null ? null : PlateView(plate: _plate!),
  );

  Widget _buildLadder() => _test(
    header: Row(
      children: [
        if (_stage.timed) ...[_ring(), const SizedBox(width: AppSpacing.md)],
        Expanded(
          child: TestPrompt(
            question: '¿Dónde ves figuras?',
            detail: _stage == _Stage.ladderDemo
                ? 'Práctica, sin límite de tiempo'
                : 'Lámina ${_exam.blockIndex} de '
                      '${ColorProtocol.ladderPlates}',
          ),
        ),
      ],
    ),
    footer: QuadrantPad(
      enabled: _accepting,
      selected: _taps,
      onToggle: _toggle,
      onNone: () => _finishLadder(),
      onDone: _taps.isEmpty ? null : () => _finishLadder(taps: {..._taps}),
    ),
    body: _plate == null ? null : PlateView(plate: _plate!),
  );

  /// Pantalla de estímulo. No escala la letra, para que la lámina mida lo
  /// mismo con cualquier ajuste del sistema.
  Widget _test({
    required Widget header,
    required Widget footer,
    required Widget? body,
  }) => MediaQuery.withNoTextScaling(
    child: TestScaffold(
      onExit: widget.onExit,
      header: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.control),
        child: Align(alignment: Alignment.centerLeft, child: header),
      ),
      footer: footer,
      body: body == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: body,
            ),
    ),
  );
}
