import 'package:material_ui/material_ui.dart';

import '../../../core/device_service.dart';
import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import 'camera_problem.dart';
import 'hold.dart';

// import 'lux_watcher.dart'; // Luz desactivada: evaluación en aula (decisión 07/12/2026).

/// Antes de cada prueba: distancia correcta (luz desactivada: evaluación en aula) con ambos ojos destapados
/// y, si [coverEye], la indicación de cuál tapar. Inicia [monitor], pero no lo
/// detiene.
class DistanceCheckView extends StatefulWidget {
  const DistanceCheckView({
    super.key,
    required this.monitor,
    this.eye,
    required this.demo,
    required this.onReady,
    required this.onExit,
    this.device = const DeviceService(),
    this.step = FlowStep.acuity,
    this.coverEye = true,
  }) : assert(!coverEye || eye != null, 'coverEye necesita eye');
  final DistanceMonitor monitor;

  /// Ojo que se va a evaluar. Obligatorio si [coverEye].
  final Eye? eye;
  final bool demo;
  final VoidCallback onReady;
  final VoidCallback onExit;
  final DeviceService device;
  final FlowStep step;

  /// false: prueba con ambos ojos; avisa en cuanto se cumple la espera.
  final bool coverEye;

  static const hold = Duration(seconds: 1);

  @override
  State<DistanceCheckView> createState() => _DistanceCheckViewState();
}

class _DistanceCheckViewState extends State<DistanceCheckView>
    with WidgetsBindingObserver {
  late final _ok = Hold(DistanceCheckView.hold, _pass);

  /// Con un ojo tapado, perder el rostro es normal; moverse de sitio no.
  late final _moved = Hold(DistanceCheckView.hold, () => _setChecked(false));
  // Luz desactivada: evaluación en aula (decisión 07/12/2026).
  // late final _lux = LuxWatcher(_refresh);
  bool _checked = false;
  bool _skipped = false;
  bool _background = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.monitor.addListener(_refresh);
    // Fuera de build: start puede avisar a los oyentes.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fixBrightness();
      _syncLux();
      _refresh();
      // En demo no se pide la cámara; si ya estaba encendida, se usa.
      if (!widget.demo) widget.monitor.start().ignore();
    });
  }

  @override
  void didUpdateWidget(DistanceCheckView old) {
    super.didUpdateWidget(old);
    if (old.monitor != widget.monitor) {
      old.monitor.removeListener(_refresh);
      widget.monitor.addListener(_refresh);
    }
    if (old.eye != widget.eye ||
        old.coverEye != widget.coverEye ||
        old.monitor != widget.monitor) {
      _ok.cancel();
      _moved.cancel();
      _checked = _skipped = _done = false;
      _syncLux();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.monitor.removeListener(_refresh);
    _ok.cancel();
    _moved.cancel();
    // _lux.stop(); // Luz desactivada: evaluación en aula (decisión 07/12/2026).
    super.dispose();
  }

  /// Al salir de la app ya no se sabe a qué distancia está el teléfono.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    final was = _background;
    _background = state != AppLifecycleState.resumed;
    if (_background) {
      _ok.cancel();
      _moved.cancel();
      if (!_skipped) _setChecked(false);
    } else if (was) {
      _fixBrightness();
    }
    _syncLux();
    _refresh();
  }

  void _fixBrightness() => widget.device.setBrightness(1.0).ignore();

  /// La luz solo se vigila con los dos ojos destapados: después, la mano hace
  /// sombra sobre el sensor.
  void _syncLux() {
    // Luz desactivada: evaluación en aula (decisión 07/12/2026).
    // if (_checked || _background || _done) {
    //   _lux.stop();
    // } else {
    //   _lux.start(widget.device);
    // }
  }

  void _pass() => widget.coverEye ? _setChecked(true) : _finish();

  void _setChecked(bool value) {
    if (!mounted) return;
    _ok.cancel();
    _moved.cancel();
    setState(() => _checked = value);
    _syncLux();
  }

  void _refresh() {
    if (!mounted) return;
    final s = widget.monitor.status;
    final cm = widget.monitor.distanceCm;
    final inRange =
        s == DistanceStatus.ok && cm != null && Protocol.distanceOk(cm);
    final out = s == DistanceStatus.tooClose || s == DistanceStatus.tooFar;
    _ok.update(
      !_checked && !_background && !_done && inRange,
      // Luz desactivada: evaluación en aula (decisión 07/12/2026).
      // && (widget.demo || _lux.ok),
    );
    _moved.update(_checked && !_skipped && !_background && !_done && out);
    setState(() {});
  }

  void _skip() {
    _skipped = true;
    _pass();
  }

  void _finish() {
    if (_done) return;
    _done = true;
    _ok.cancel();
    _moved.cancel();
    _syncLux();
    widget.onReady();
  }

  @override
  Widget build(BuildContext context) => _checked ? _cover() : _measure();

  Widget _measure() => FlowScaffold(
    title: 'Comprueba la distancia',
    step: widget.step,
    onExit: widget.onExit,
    footer: widget.demo
        ? SecondaryButton(
            label: 'Saltar (modo demo)',
            icon: Icons.skip_next_rounded,
            onPressed: _skip,
          )
        : null,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.coverEye
              ? 'Con los dos ojos destapados, mira de frente y mantén el '
                    'teléfono a 40 cm. Avanzará solo cuando la distancia sea '
                    'correcta.'
              : 'Esta prueba se hace con ambos ojos abiertos. Mira de frente '
                    'y mantén el teléfono a 40 cm. Avanzará solo cuando la '
                    'distancia sea correcta.',
          style: AppText.body,
        ),
        const SizedBox(height: AppSpacing.md),
        DistanceMeter(
          status: widget.monitor.status,
          distanceCm: widget.monitor.distanceCm,
        ),
        CameraProblem(monitor: widget.monitor, device: widget.device),
        // Luz desactivada: evaluación en aula (decisión 07/12/2026).
        // const SizedBox(height: AppSpacing.md),
        // LuxTile(
        //   watcher: _lux,
        //   failedHint: widget.demo
        //       ? 'No se puede leer la luz. En modo demo puedes continuar.'
        //       : 'No se puede leer la luz, así que no es posible continuar. '
        //             'Sal de la app y vuelve a entrar; si sigue igual, este '
        //             'teléfono solo sirve en modo demo.',
        // ),
      ],
    ),
  );

  Widget _cover() {
    final eye = widget.eye!;
    return InstructionView(
      title: 'Tápate el ojo ${eye.coveredAdjective}',
      step: widget.step,
      onExit: widget.onExit,
      illustration: CoveredEyeIllustration(eye: eye),
      badge: EyeBadge(eye: eye),
      points: const [
        'Cúbrelo con la palma de la mano, sin presionar.',
        'Mantén los dos ojos abiertos y el teléfono a la misma distancia.',
      ],
      notice: widget.demo ? 'Modo demo: el resultado será NO VÁLIDO.' : null,
      noticeKind: StatusKind.warning,
      primaryLabel: 'Ya lo tapé, empezar',
      onPrimary: _finish,
    );
  }
}
