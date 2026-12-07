import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/cct.dart';
import '../domain/color_exam.dart';
import '../domain/plates.dart';
import 'cct_view.dart';
import 'color_inputs.dart';
import 'plate_view.dart';

/// Pausa en blanco entre estímulos: evita que un toque doble responda dos.
const Duration plateGap = Duration(milliseconds: 500);

enum _Stage {
  platesIntro,
  demo,
  demoDone,
  plates,
  cctIntro,
  cct,
  done;

  bool get showsStimulus => this == demo || this == plates || this == cct;
  bool get timed => this == demo || this == plates;
}

/// Prueba de visión del color en dos bloques: láminas pseudoisocromáticas
/// generadas (demostración y 18 láminas) y prueba adaptativa de la C
/// (estilo Cambridge Colour Test). Cada bloque tiene sus instrucciones.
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

  /// Densidad real de la pantalla, para que la C mida 4,3° a 40 cm. null =
  /// la C ocupa el espacio disponible.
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
  late final CctTest _cct = CctTest(_random);
  late final Ticker _ticker;
  final _elapsed = ValueNotifier(Duration.zero);

  _Stage _stage = _Stage.platesIntro;

  /// Estímulo a la vista; null durante la transición en blanco.
  Plate? _plate;
  List<CctDot>? _cctDots;

  /// Cifras escritas en la lámina actual.
  final List<int> _entry = [];

  /// Cambia con cada estímulo e interrupción: invalida los avisos tardíos.
  int _turn = 0;
  bool _accepting = false;
  bool _paused = false;
  bool _covered = false;
  Duration _startedAt = Duration.zero;
  Timer? _timer;

  Duration get _sinceStart =>
      (widget.now?.call() ?? _stopwatch.elapsed) - _startedAt;

  bool get _visible => _plate != null || _cctDots != null;

  PlateSpec get _spec => _stage == _Stage.demo ? _exam.demo : _exam.current;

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

  /// Oculta el estímulo y pausa. Si ya se había visto, se cambia por otro.
  void _interrupt() {
    if (!_stage.showsStimulus || _paused) return;
    final seen = _visible;
    _clearStimulus();
    _paused = true;
    if (!seen) return;
    switch (_stage) {
      case _Stage.demo:
        _exam.replaceDemo();
      case _Stage.plates:
        _exam.replaceCurrent();
      default:
        _cct.replaceCurrent();
    }
  }

  void _clearStimulus() {
    _turn++;
    _timer?.cancel();
    _ticker.stop();
    _accepting = false;
    _plate = null;
    _cctDots = null;
    _entry.clear();
  }

  /// Entra en [stage], o en su estímulo siguiente, pasando por el blanco.
  void _enter(_Stage stage) {
    setState(() {
      _clearStimulus();
      _stage = stage;
      _paused = false;
    });
    _elapsed.value = Duration.zero;
    if (stage.showsStimulus) _prepare(_turn);
  }

  /// Genera el estímulo con el blanco ya en pantalla y lo muestra al terminar.
  void _prepare(int turn) => _afterFrames(2, turn, () {
    final Plate? plate;
    final List<CctDot>? dots;
    if (_stage == _Stage.cct) {
      final t = _cct.current;
      plate = null;
      dots = cctDots(seed: t.seed, axis: t.axis, level: t.level, gap: t.gap);
    } else {
      plate = Plate.generate(_spec);
      dots = null;
    }
    _timer = Timer(plateGap, () {
      setState(() {
        _plate = plate;
        _cctDots = dots;
      });
      // El primer cuadro lo pinta; en el segundo ya se envió a la pantalla.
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
    _timer = Timer(ColorProtocol.timeLimit, _hidePlate);
    _ticker.start();
  }

  /// Fin de los 3 s de observación: se oculta la lámina y queda un margen
  /// para terminar de escribir.
  void _hidePlate() {
    if (!mounted) return;
    setState(() => _plate = null);
    _timer = Timer(ColorProtocol.answerGrace, _expire);
  }

  /// Fin del tiempo: si escribió alguna cifra, cuenta como su respuesta.
  void _expire() {
    if (_entry.isEmpty) {
      _finishPlate(expired: true);
    } else {
      _finishPlate(number: _entryNumber, force: true);
    }
  }

  int get _entryNumber => _entry.fold(0, (a, d) => a * 10 + d);

  void _digit(int d) {
    if (!_accepting) return;
    setState(() => _entry.add(d));
    if (_entry.length >= _spec.slots) _finishPlate(number: _entryNumber);
  }

  void _finishPlate({int? number, bool expired = false, bool force = false}) {
    if (!_accepting) return;
    if (_stage == _Stage.demo) {
      _exam.replaceDemo();
      _enter(_Stage.demoDone);
      return;
    }
    final late =
        !force &&
        _sinceStart >= ColorProtocol.timeLimit + ColorProtocol.answerGrace;
    if (expired || (late && _entry.isEmpty)) {
      _exam.timeout();
    } else {
      _exam.answer(number);
    }
    _enter(_exam.done ? _Stage.cctIntro : _Stage.plates);
  }

  void _answerCct(CctGap? gap) {
    if (!_accepting) return;
    _cct.answer(gap);
    _cct.done ? _complete() : _enter(_Stage.cct);
  }

  void _complete() {
    _enter(_Stage.done);
    widget.onDone(colorResultOf(_exam.summary, _cct.result));
  }

  @override
  Widget build(BuildContext context) {
    if (_paused) {
      return _page(
        title: 'Prueba en pausa',
        text:
            'Tus respuestas se conservan. Si estabas viendo una imagen, la '
            'cambiaremos por otra. Vuelve a ponerte a 40 cm y continúa.',
        primary: 'Continuar',
        onPrimary: () => _enter(_stage),
      );
    }
    return switch (_stage) {
      _Stage.platesIntro => InstructionView(
        title: 'Visión del color: láminas',
        step: FlowStep.color,
        illustration: const PlatesIllustration(),
        points: const [
          'Mantén ambos ojos abiertos y el teléfono a 40 cm, de frente.',
          'Cada lámina tiene un número de 1 o 2 cifras formado por puntos. '
              'Escríbelo en el teclado; las casillas de arriba indican '
              'cuántas cifras tiene.',
          'Tienes 3 segundos por lámina. Si solo ves una cifra, tócala y '
              'toca «Listo». Si no ves nada, toca «No veo número»: en '
              'algunas láminas es lo esperado.',
          'Primero verás una lámina de demostración, que no cuenta.',
        ],
        notice:
            'Apaga el protector ocular y los demás filtros de pantalla: '
            'cambian los colores.',
        noticeKind: StatusKind.warning,
        primaryLabel: 'Ver la demostración',
        onPrimary: () => _enter(_Stage.demo),
        onExit: widget.onExit,
      ),
      _Stage.demoDone => _page(
        title: 'Demostración terminada',
        text:
            'Ahora verás ${ColorProtocol.scoredPlates} láminas seguidas, con '
            '3 segundos para cada una. Responde con un solo intento.',
        primary: 'Comenzar las láminas',
        onPrimary: () => _enter(_Stage.plates),
        secondary: SecondaryButton(
          label: 'Repetir la demostración',
          icon: Icons.replay_rounded,
          onPressed: () => _enter(_Stage.demo),
        ),
      ),
      _Stage.cctIntro => InstructionView(
        title: 'Visión del color: anillos',
        step: FlowStep.color,
        illustration: const LandoltIllustration(),
        points: const [
          'Verás un anillo de puntos de color con una abertura arriba, '
              'abajo, a la izquierda o a la derecha.',
          'Toca la flecha hacia donde está la abertura. Si no ves el '
              'anillo, toca «No la veo».',
          'El color se irá haciendo más tenue: es normal dejar de verlo. '
              'No hay límite de tiempo, pero responde con tu primera '
              'impresión.',
          'Dura unos 3 minutos.',
        ],
        primaryLabel: 'Comenzar los anillos',
        onPrimary: () => _enter(_Stage.cct),
        onExit: widget.onExit,
      ),
      _Stage.demo || _Stage.plates => _buildPlate(),
      _Stage.cct => _buildCct(),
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

  Widget _buildPlate() => _test(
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
            _stage == _Stage.demo
                ? 'Demostración'
                : 'Lámina ${_exam.index + 1} de '
                      '${ColorProtocol.scoredPlates}',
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

  Widget _buildCct() => _test(
    header: _headerText('¿Hacia dónde está la abertura?'),
    footer: GapPad(
      enabled: _accepting,
      onGap: _answerCct,
      onNone: () => _answerCct(null),
    ),
    body: _cctDots == null
        ? null
        : CctView(
            dots: _cctDots!,
            diameterPx: widget.dpi == null
                ? null
                : cctFieldDiameterPx(widget.dpi!),
          ),
  );

  Widget _headerText(String text) =>
      Text(text, style: AppText.label.copyWith(color: AppColors.testInk));

  /// Pantalla de estímulo. No escala la letra, para que el estímulo mida lo
  /// mismo con cualquier ajuste del sistema.
  Widget _test({
    required Widget header,
    required Widget footer,
    required Widget? body,
  }) => MediaQuery.withNoTextScaling(
    child: TestScaffold(
      onExit: widget.onExit,
      header: SizedBox(
        height: AppSpacing.control,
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
