import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';

enum PauseCause {
  /// Demasiado cerca o demasiado lejos.
  distance,

  /// La cámara no mide: error, sin permiso o sin terminar de iniciar.
  unmeasured,

  /// La app pasó a segundo plano.
  background,
}

/// Vigila la distancia y el segundo plano mientras hay un estímulo a la vista.
/// En demo solo pausa por segundo plano. No arranca ni detiene el monitor.
class DistanceGuard with WidgetsBindingObserver {
  DistanceGuard({
    required this._monitor,
    required this.demo,
    required this.onPause,
    this.onUnwatched,
    this.onReturn,
  }) {
    _monitor.addListener(_check);
    WidgetsBinding.instance.addObserver(this);
  }

  /// Tiempo fuera de rango, o con la cámara en error, que pausa la prueba.
  static const pauseDelay = Duration(milliseconds: 800);

  /// Tiempo sin que la cámara termine de iniciar que pausa la prueba.
  static const startingDelay = Duration(seconds: 2);

  DistanceMonitor _monitor;
  bool demo;
  final ValueChanged<PauseCause> onPause;

  /// Hubo un momento sin medida de distancia.
  final VoidCallback? onUnwatched;

  /// Volvió al rango antes de pausar: el estímulo pudo verse de cerca.
  final VoidCallback? onReturn;

  /// Salió del rango y aún no se ha medido que volviera. Perder el rostro no
  /// la termina: acercarse mucho lo saca del encuadre.
  bool _excursion = false;

  bool _active = false;
  Timer? _badTimer;
  Timer? _cameraTimer;

  /// Solo vigila mientras está activo; se desactiva al pausar.
  set active(bool value) {
    _active = value;
    _excursion = false;
    _check();
  }

  /// Vuelve a evaluar con el monitor y el modo vigentes.
  void update(DistanceMonitor monitor, bool demo) {
    if (monitor != _monitor) {
      _monitor.removeListener(_check);
      _monitor = monitor..addListener(_check);
    }
    this.demo = demo;
    _check();
  }

  /// No se aceptan respuestas dadas fuera de rango.
  bool get acceptsAnswers => demo || !(_excursion || _outOfRange);

  bool get _outOfRange =>
      _monitor.status == DistanceStatus.tooClose ||
      _monitor.status == DistanceStatus.tooFar;

  void _check() {
    if (!_active) return _cancel();
    final status = _monitor.status;
    final failed =
        status == DistanceStatus.error || status == DistanceStatus.noPermission;
    if (failed ||
        status == DistanceStatus.noFace ||
        status == DistanceStatus.faceTurned) {
      onUnwatched?.call();
    }
    var returned = false;
    if (_outOfRange) {
      _excursion = true;
    } else if (status == DistanceStatus.ok && _excursion) {
      _excursion = false;
      returned = true;
    }
    // Dos temporizadores: si la cámara alterna entre error e inicio, el
    // segundo no se reinicia y la prueba acaba pausándose.
    _badTimer = _run(_badTimer, !demo && (_excursion || failed), pauseDelay);
    _cameraTimer = _run(
      _cameraTimer,
      !demo && (failed || status == DistanceStatus.starting),
      startingDelay,
    );
    if (returned && !demo) onReturn?.call();
  }

  Timer? _run(Timer? timer, bool on, Duration delay) {
    if (on) return timer ?? Timer(delay, _timeout);
    timer?.cancel();
    return null;
  }

  void _timeout() {
    if (_excursion) return _pause(PauseCause.distance);
    onUnwatched?.call();
    _pause(PauseCause.unmeasured);
  }

  void _pause(PauseCause cause) {
    active = false;
    onPause(cause);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_active &&
        state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive) {
      _pause(PauseCause.background);
    }
  }

  void _cancel() {
    _badTimer?.cancel();
    _cameraTimer?.cancel();
    _badTimer = _cameraTimer = null;
  }

  void dispose() {
    _cancel();
    _active = false;
    _monitor.removeListener(_check);
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// Tapa que oculta el estímulo durante una pausa. "Continuar" siempre está
/// disponible y debe llevar a la comprobación de distancia.
class PauseCover extends StatelessWidget {
  const PauseCover({
    super.key,
    required this.step,
    required this.monitor,
    required this.demo,
    required this.onContinue,
    required this.onExit,
  });
  final FlowStep step;
  final DistanceMonitor monitor;
  final bool demo;
  final VoidCallback onContinue;
  final VoidCallback onExit;

  @override
  Widget build(BuildContext context) => FlowScaffold(
    title: 'Prueba en pausa',
    step: step,
    onExit: onExit,
    footer: PrimaryButton(label: 'Continuar', onPressed: onContinue),
    body: Column(
      children: [
        // En demo la cámara puede estar apagada.
        if (!demo) ...[
          ListenableBuilder(
            listenable: monitor,
            builder: (_, _) => DistanceMeter(
              status: monitor.status,
              distanceCm: monitor.distanceCm,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        NoticeBanner(
          message:
              'Destapa los dos ojos y toca «Continuar». Comprobaremos la '
              'distancia a ${Protocol.targetDistanceCm.round()} cm y la prueba '
              'seguirá donde la dejaste.',
        ),
      ],
    ),
  );
}
