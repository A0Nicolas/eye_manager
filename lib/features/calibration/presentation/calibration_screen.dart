import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/device_service.dart';
import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/ruler_adjustable.dart';
import 'camera_problem.dart';
import 'confirm_dialog.dart';
import 'hold.dart';
import 'lux_watcher.dart';
import 'ruler_adjust_screen.dart';

/// Calibración: exige distancia y brillo correctos para continuar (la luz se
/// desactivó el 07/12/2026: evaluación en aula). Inicia
/// [monitor], pero no lo detiene ni lo destruye: es de la app.
class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({
    super.key,
    required this.monitor,
    this.device = const DeviceService(),
    required this.onDone,
    required this.onExit,
  });
  final DistanceMonitor monitor;
  final DeviceService device;
  final ValueChanged<CalibrationResult> onDone;
  final VoidCallback onExit;

  /// Tiempo que las tres condiciones deben cumplirse seguidas.
  static const hold = Duration(milliseconds: 1500);

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen>
    with WidgetsBindingObserver {
  /// En ticks de 200 ms: 1 s y 2 s.
  static const _brightnessEvery = 5;
  static const _filtersEvery = 10;

  late final _hold = Hold(CalibrationScreen.hold, _refresh);
  // Luz desactivada: evaluación en aula (decisión 07/12/2026). El sensor de luz marcaba
  // el ritmo de las revisiones de brillo; ahora lo hace un temporizador.
  // late final _light = LuxWatcher(_onTick);
  Timer? _ticker;
  int _ticks = 0;

  double? _brightness;
  bool _brightnessFailed = false;
  bool _checkingBrightness = false;

  /// Filtros de pantalla activos; null mientras no se hayan leído.
  List<String>? _filters;
  int _filterRead = 0;

  bool _started = false;
  bool _cameraStarted = false;
  bool _foreground = true;
  bool _demo = false;
  bool _done = false;

  double? get _distance => switch (widget.monitor.status) {
    DistanceStatus.ok ||
    DistanceStatus.tooClose ||
    DistanceStatus.tooFar => widget.monitor.distanceCm,
    _ => null,
  };

  bool get _distanceOk {
    final cm = _distance;
    return widget.monitor.status == DistanceStatus.ok &&
        cm != null &&
        Protocol.distanceOk(cm);
  }

  bool get _brightnessOk =>
      _brightness != null &&
      Protocol.brightnessOk(_brightness!) &&
      (_filters?.isEmpty ?? false);
  // Luz desactivada: evaluación en aula (decisión 07/12/2026).
  // bool get _allOk => _distanceOk && _light.ok && _brightnessOk;
  bool get _allOk => _distanceOk && _brightnessOk;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.monitor.addListener(_refresh);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.monitor.removeListener(_refresh);
    _pause();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_foreground) return;
      _foreground = true;
      if (_started) _resume();
    } else if (state != AppLifecycleState.inactive) {
      _foreground = false;
      _pause();
    }
  }

  void _begin({required bool demo}) {
    setState(() {
      _started = true;
      _demo = demo;
    });
    if (!demo) _startCamera();
    _resume();
  }

  void _startCamera() {
    _cameraStarted = true;
    widget.monitor.start().ignore();
  }

  void _resume() {
    _ticks = 0;
    _filters = null;
    // _light.start(widget.device);
    _ticker ??= Timer.periodic(LuxWatcher.tick, (_) => _onTick());
    _checkBrightness();
    _checkFilters();
  }

  void _pause() {
    // _light.stop();
    _ticker?.cancel();
    _ticker = null;
    _hold.cancel();
  }

  void _onTick() {
    _ticks++;
    if (_ticks % _brightnessEvery == 0) _checkBrightness();
    if (_ticks % _filtersEvery == 0) _checkFilters();
    _refresh();
  }

  Future<void> _checkFilters() async {
    final read = ++_filterRead;
    List<String> filters;
    try {
      filters = await widget.device.displayFilters();
    } catch (_) {
      filters = const [];
    }
    // Una lectura anterior a otra más reciente no cuenta.
    if (read != _filterRead) return;
    _filters = filters;
    _refresh();
  }

  /// Fija el brillo si hace falta y lee el valor realmente aplicado.
  Future<void> _checkBrightness() async {
    if (_checkingBrightness) return;
    _checkingBrightness = true;
    try {
      var b = await widget.device.brightness();
      // Si la pantalla ya se cerró, el brillo es asunto de la app.
      if (!mounted) return;
      if (!Protocol.brightnessOk(b)) {
        await widget.device.setBrightness(1.0);
        b = await widget.device.brightness();
      }
      // -1: lo controla el sistema, así que no hay medida.
      _brightness = b < 0 ? null : b;
      _brightnessFailed = !Protocol.brightnessOk(b);
    } catch (_) {
      _brightness = null;
      _brightnessFailed = true;
    } finally {
      _checkingBrightness = false;
    }
    _refresh();
  }

  void _refresh() {
    if (!mounted) return;
    _hold.update(_started && _foreground && _allOk);
    setState(() {});
  }

  bool get _canFinish => _demo || (_hold.reached && _allOk);

  void _finish() {
    if (_done || !_canFinish) return;
    _done = true;
    widget.onDone(
      CalibrationResult(
        distanceCm: _distance,
        // Luz desactivada: evaluación en aula (decisión 07/12/2026).
        // lux: _light.lux,
        brightness: _brightness,
        demo: _demo,
      ),
    );
  }

  Future<void> _setDemo(bool on) async {
    if (on &&
        !await showConfirm(
          context,
          title: '¿Activar el modo demo?',
          message:
              'Podrás continuar sin cumplir las condiciones, pero toda la '
              'sesión quedará marcada como NO VÁLIDA.',
          confirmLabel: 'Activar modo demo',
        )) {
      return;
    }
    if (!mounted) return;
    if (!_started) return _begin(demo: on);
    setState(() => _demo = on);
    // Se entró en demo sin pedir la cámara: ahora hace falta.
    if (!on) _startCamera();
  }

  void _openRuler() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          RulerAdjustScreen(monitor: widget.monitor, device: widget.device),
    ),
  );

  @override
  Widget build(BuildContext context) => _started ? _live() : _intro();

  Widget get _demoCard => _DemoCard(value: _demo, onChanged: _setDemo);

  Widget _intro() => FlowScaffold(
    key: const ValueKey('intro'),
    title: 'Prepara el lugar',
    step: FlowStep.calibration,
    onExit: widget.onExit,
    footer: PrimaryButton(
      label: 'Permitir cámara y medir',
      icon: Icons.photo_camera_front_rounded,
      onPressed: () => _begin(demo: false),
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PhoneDistanceIllustration(),
        const SizedBox(height: AppSpacing.md),
        const Text(
          'Vamos a comprobar la distancia y el brillo. Sostén el '
          'teléfono frente a tus ojos, a 40 cm.',
          style: AppText.body,
        ),
        const SizedBox(height: AppSpacing.md),
        const NoticeBanner(
          icon: Icons.photo_camera_front_rounded,
          message:
              'Usaremos la cámara frontal solo para medir la distancia a tu '
              'rostro. No se guarda ni se envía ninguna imagen. El teléfono '
              'te pedirá permiso.',
        ),
        const SizedBox(height: AppSpacing.md),
        const NoticeBanner(
          kind: StatusKind.warning,
          icon: Icons.brightness_6_rounded,
          message:
              'Desactiva Protector ocular, Brillo extra bajo y Ahorro de '
              'energía. La app pedirá el máximo de brillo.',
        ),
        const SizedBox(height: AppSpacing.md),
        _demoCard,
      ],
    ),
  );

  Widget _live() => FlowScaffold(
    key: const ValueKey('live'),
    title: 'Ajusta las condiciones',
    step: FlowStep.calibration,
    onExit: widget.onExit,
    footer: Column(
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            _footerText,
            style: AppText.caption,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PrimaryButton(
          label: _demo ? 'Continuar en modo demo' : 'Continuar',
          onPressed: _canFinish ? _finish : null,
        ),
      ],
    ),
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_cameraStarted) ...[
          DistanceMeter(status: widget.monitor.status, distanceCm: _distance),
          CameraProblem(monitor: widget.monitor, device: widget.device),
        ] else
          const ConditionTile(
            icon: Icons.straighten_rounded,
            title: 'Distancia',
            value: 'Sin medir',
            kind: StatusKind.neutral,
            hint: 'La cámara está apagada porque activaste el modo demo.',
          ),
        const SizedBox(height: AppSpacing.md),
        _brightnessTile(),
        const SizedBox(height: AppSpacing.md),
        // Luz desactivada: evaluación en aula (decisión 07/12/2026).
        // LuxTile(
        //   watcher: _light,
        //   failedHint:
        //       'No se puede leer la luz en este teléfono. Solo puedes '
        //       'continuar en modo demo.',
        // ),
        const SizedBox(height: AppSpacing.lg),
        if (_rulerAdjusted) ...[
          const NoticeBanner(
            icon: Icons.straighten_rounded,
            message:
                'Hay un ajuste con regla activo. Incluye la distancia entre '
                'los ojos de quien lo hizo. Si no fuiste tú, restablécelo.',
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (widget.monitor is RulerAdjustable && _cameraStarted) ...[
          SecondaryButton(
            label: 'Ajustar con regla',
            icon: Icons.straighten_rounded,
            onPressed: _openRuler,
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        _demoCard,
      ],
    ),
  );

  String get _footerText {
    if (_demo) return 'Modo demo: el resultado será NO VÁLIDO.';
    if (_allOk) {
      return _hold.reached
          ? 'Todo listo. Puedes continuar.'
          : 'Muy bien. Mantente así un momento…';
    }
    final missing = [
      if (!_distanceOk) 'la distancia',
      if (!_brightnessOk) 'el brillo',
      // if (!_light.ok) 'la luz', // Luz desactivada: evaluación en aula (decisión 07/12/2026).
    ];
    final last = missing.removeLast();
    return 'Falta: '
        '${missing.isEmpty ? last : '${missing.join(', ')} y $last'}.';
  }

  bool get _rulerAdjusted {
    final Object m = widget.monitor;
    return m is RulerAdjustable && m.rulerAdjusted;
  }

  Widget _brightnessTile() {
    final b = _brightness;
    final requested = b != null && Protocol.brightnessOk(b);
    final filters = [
      for (final f in _filters ?? const <String>[])
        switch (f) {
          'power_save' => 'Ahorro de energía',
          'blue_light' => 'Protector ocular',
          'extra_dim' => 'Brillo extra bajo',
          _ => 'otros filtros de pantalla',
        },
    ];
    final blocked = filters.isNotEmpty || _brightnessFailed;
    return ConditionTile(
      icon: Icons.brightness_6_rounded,
      title: 'Brillo de la pantalla',
      value: requested
          ? 'Brillo solicitado al máximo'
          : _brightnessFailed
          ? 'No se pudo solicitar'
          : 'Solicitando…',
      kind: _brightnessOk
          ? StatusKind.ok
          : blocked
          ? StatusKind.error
          : StatusKind.neutral,
      statusLabel: _brightnessOk ? 'Sin filtros detectados' : null,
      hint: filters.isNotEmpty
          ? 'Altera la pantalla. Desactiva en los ajustes del teléfono: '
                '${filters.join(', ')}.'
          : _brightnessFailed
          ? 'El teléfono no aceptó el brillo máximo. Desactiva el ahorro de '
                'energía.'
          : null,
    );
  }
}

class _DemoCard extends StatelessWidget {
  const _DemoCard({required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: AppCard(
      color: AppColors.surfaceMuted,
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Modo demo', style: AppText.label),
                Text(
                  'Solo para mostrar la app: continúa sin cumplir las '
                  'condiciones y el resultado no es válido.',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}
