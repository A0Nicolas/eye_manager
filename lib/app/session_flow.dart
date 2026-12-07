import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/device_service.dart';
import '../core/distance.dart';
import '../core/models.dart';
import '../design/design.dart';
import '../features/acuity/presentation/acuity_screen.dart';
import '../features/calibration/data/camera_distance_monitor.dart';
import '../features/calibration/presentation/calibration_screen.dart';
import '../features/calibration/presentation/distance_check_view.dart';
import '../features/color_vision/presentation/color_test_screen.dart';
import '../features/history/data/exporter.dart';
import '../features/history/data/session_repository.dart';
import '../features/questionnaire/presentation/questionnaire_screen.dart';
import '../features/refraction/presentation/refraction_screen.dart';
import '../features/result/presentation/result_screen.dart';
import '../features/sync/data/sync_service.dart';

/// Código anónimo: sin relación con datos personales.
String newSessionCode([Random? random]) {
  // Sin caracteres que se confundan entre sí (0/O, 1/I).
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return 'EM-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';
}

enum _Stage {
  questionnaire,
  calibration,
  // Un solo cambio de ojo: las dos pruebas del derecho y luego las del
  // izquierdo.
  acuityRight,
  refractionRight,
  acuityLeft,
  refractionLeft,
  colorCheck,
  color,
  result,
}

/// Recorre preguntas → calibración → agudeza y refracción de cada ojo →
/// color → resultado. Es dueño
/// de la sesión y de la cámara; al salir libera cámara y brillo.
class SessionFlow extends StatefulWidget {
  const SessionFlow({
    super.key,
    this.device = const DeviceService(),
    this.monitor,
    this.repository,
    this.exporter,
    this.userId,
    this.sync,
  });
  final DeviceService device;

  /// Dónde se guarda el resultado; null = no se guarda.
  final SessionRepository? repository;

  /// null oculta el botón de compartir PDF.
  final ReportExporter? exporter;

  /// Cuenta abierta: la sesión se guarda a su nombre. null = sin cuenta, la
  /// sesión nunca se envía.
  final String? userId;

  /// Envío al servidor tras guardar; null = no se envía (sin cuenta, modo
  /// demo o pruebas). Si falla, la sesión queda pendiente.
  final SyncService? sync;

  /// Solo para pruebas.
  final DistanceMonitor? monitor;

  @override
  State<SessionFlow> createState() => _SessionFlowState();
}

class _SessionFlowState extends State<SessionFlow> {
  late final DistanceMonitor _monitor =
      widget.monitor ?? CameraDistanceMonitor(device: widget.device);
  final _session = SessionResult(code: newSessionCode(), date: DateTime.now());
  var _stage = _Stage.questionnaire;
  double? _dpi;
  bool _failed = false;
  bool _exiting = false;
  var _saveState = SaveState.notSaved;

  /// La sesión anterior se destruye al acabar su transición: no debe deshacer
  /// lo que ya pidió la nueva.
  static int _active = 0;

  bool get _demo => _session.calibration?.demo ?? false;

  @override
  void initState() {
    super.initState();
    _active++;
    widget.device.keepScreenOn(true).ignore();
    _loadDpi();
  }

  Future<void> _loadDpi() async {
    try {
      final dpi = (await widget.device.screenMetrics()).dpi;
      // Sin un dpi creíble los optotipos tendrían un tamaño falso.
      if (!dpi.isFinite || dpi < 100 || dpi > 1000) throw StateError('dpi');
      if (mounted) setState(() => _dpi = dpi);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _monitor.dispose();
    if (--_active == 0) {
      widget.device.keepScreenOn(false).ignore();
      widget.device.setBrightness(-1).ignore();
    }
    super.dispose();
  }

  void _go(_Stage next) {
    // Solo avanza: un aviso repetido o tardío no repite ni retrocede etapas.
    if (!mounted || next.index <= _stage.index) return;
    setState(() => _stage = next);
    // La cámara solo hace falta hasta empezar la prueba de color.
    if (next == _Stage.color) _monitor.stop().ignore();
    if (next == _Stage.result) _save();
  }

  Future<void> _save() async {
    final repo = widget.repository;
    if (repo == null) return;
    setState(() => _saveState = SaveState.saving);
    try {
      await repo.save(_session, userId: widget.userId);
      if (mounted) setState(() => _saveState = SaveState.saved);
    } catch (_) {
      if (mounted) setState(() => _saveState = SaveState.failed);
      return;
    }
    // Sin esperar: si no hay red, queda pendiente y se reintenta luego.
    if (widget.userId != null) widget.sync?.syncSession(_session).ignore();
  }

  Future<void> _exit() async {
    if (_exiting) return;
    _exiting = true;
    final leave = await showExitDialog(context);
    _exiting = false;
    if (leave && mounted) Navigator.of(context).pop();
  }

  Widget _check(Eye eye, FlowStep step, VoidCallback onReady) =>
      DistanceCheckView(
        step: step,
        device: widget.device,
        monitor: _monitor,
        eye: eye,
        demo: _demo,
        onReady: onReady,
        onExit: _exit,
      );

  Widget _acuity(Eye eye, _Stage next) => AcuityScreen(
    eye: eye,
    dpi: _dpi!,
    monitor: _monitor,
    demo: _demo,
    distanceCheck: (ready) => _check(eye, FlowStep.acuity, ready),
    onExit: _exit,
    onDone: (r) {
      _session.acuity[eye] = r;
      _go(next);
    },
  );

  Widget _refraction(Eye eye, _Stage next) => RefractionScreen(
    eye: eye,
    dpi: _dpi!,
    monitor: _monitor,
    demo: _demo,
    distanceCheck: (ready) => _check(eye, FlowStep.refraction, ready),
    // Viene de la agudeza del mismo ojo: si la distancia sigue bien, no
    // vuelve a pedir taparse el ojo. Si no, la comprueba.
    checkFirst: _monitor.status != DistanceStatus.ok,
    onExit: _exit,
    onDone: (r) {
      _session.refraction[eye] = r;
      _go(next);
    },
  );

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const NoticeBanner(
                  kind: StatusKind.error,
                  message:
                      'No se pudo leer el tamaño real de la pantalla y sin ese '
                      'dato las pruebas no serían confiables.',
                ),
                const SizedBox(height: AppSpacing.lg),
                PrimaryButton(
                  label: 'Volver al inicio',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_dpi == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return KeyedSubtree(
      key: ValueKey(_stage),
      child: switch (_stage) {
        _Stage.questionnaire => QuestionnaireScreen(
          onExit: _exit,
          onDone: (r) {
            _session.questionnaire = r;
            _go(_Stage.calibration);
          },
        ),
        _Stage.calibration => CalibrationScreen(
          monitor: _monitor,
          device: widget.device,
          onExit: _exit,
          onDone: (r) {
            _session.calibration = r;
            _go(_Stage.acuityRight);
          },
        ),
        _Stage.acuityRight => _acuity(Eye.right, _Stage.refractionRight),
        _Stage.refractionRight => _refraction(Eye.right, _Stage.acuityLeft),
        _Stage.acuityLeft => _acuity(Eye.left, _Stage.refractionLeft),
        _Stage.refractionLeft => _refraction(Eye.left, _Stage.colorCheck),
        // La prueba de color usa ambos ojos: vuelve a exigir distancia y luz.
        _Stage.colorCheck => DistanceCheckView(
          step: FlowStep.color,
          device: widget.device,
          monitor: _monitor,
          eye: null,
          coverEye: false,
          demo: _demo,
          onReady: () => _go(_Stage.color),
          onExit: _exit,
        ),
        _Stage.color => ColorTestScreen(
          dpi: _dpi,
          onExit: _exit,
          onDone: (r) {
            _session.color = r;
            _go(_Stage.result);
          },
        ),
        _Stage.result => ResultScreen(
          session: _session,
          saveState: _saveState,
          onSharePdf: switch (widget.exporter) {
            final e? => () => e.sharePdf(_session),
            null => null,
          },
          onRestart: () => Navigator.of(context).pop(),
        ),
      },
    );
  }
}
