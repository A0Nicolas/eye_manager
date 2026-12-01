import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../../core/device_service.dart';
import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../domain/distance_estimator.dart';
import '../domain/ruler_adjustable.dart';
import 'frame.dart';
import 'plugin_sources.dart';

/// Distancia en vivo con la cámara frontal y ML Kit.
///
/// Un único bucle ([_sync]) abre y cierra la cámara hasta igualar el estado
/// deseado, así start, stop, dispose y el ciclo de vida nunca se pisan.
class CameraDistanceMonitor extends DistanceMonitor
    with WidgetsBindingObserver
    implements RulerAdjustable {
  CameraDistanceMonitor({
    this.device = const DeviceService(),
    FrameSource Function()? source,
    EyeDetector Function()? detector,
    Duration Function()? clock,
  }) : _newSource = source ?? PluginFrameSource.new,
       _newDetector = detector ?? MlKitEyeDetector.new {
    final watch = Stopwatch()..start();
    _clock = clock ?? () => watch.elapsed;
  }

  /// Entre inicios de medición: como máximo unas 6,6 por segundo.
  static const interval = Duration(milliseconds: 150);

  /// Sin una medida nueva en este tiempo, la anterior caduca.
  static const expiry = Duration(milliseconds: 1200);

  /// Sin fotogramas en este tiempo, la cámara se considera averiada.
  static const watchdog = Duration(seconds: 5);
  static const _maxDetectErrors = 5;

  final DeviceService device;
  final FrameSource Function() _newSource;
  final EyeDetector Function() _newDetector;
  late final Duration Function() _clock;
  final _estimator = DistanceEstimator();

  DistanceStatus _status = DistanceStatus.starting;
  double? _cm;
  double? _optics;
  bool _rulerAdjusted = false;
  EyeSample? _eyes;

  bool _observing = false;
  bool _wanted = false;
  bool _foreground = true;
  bool _denied = false;
  bool _leftWhileDenied = false;
  bool _failed = false;
  bool _restart = false;
  bool _disposed = false;

  /// La cámara está abierta o abriéndose.
  bool _running = false;

  /// Cambia al invalidar: descarta fotogramas y respuestas de antes.
  int _session = 0;
  FrameSource? _source;
  EyeDetector? _detector;
  Future<void>? _syncing;
  Future<void>? _detecting;
  Duration? _lastStart;
  int _detectErrors = 0;
  Timer? _expiryTimer;
  Timer? _watchdogTimer;

  @override
  DistanceStatus get status => _status;

  @override
  double? get distanceCm => _cm;

  @override
  EyeSample? get eyes => _eyes;

  @override
  bool get needsCalibration => _running && _estimator.focalRatio == null;

  @override
  bool get rulerAdjusted => _rulerAdjusted;

  @override
  bool acceptsFocalRatio(double ratio) =>
      DistanceEstimator.acceptableRatio(ratio, optics: _optics);

  bool get _shouldRun =>
      _wanted && _foreground && !_denied && !_failed && !_disposed;

  /// Idempotente. Tras un error o un permiso negado, vuelve a intentarlo.
  @override
  Future<void> start() {
    if (_disposed) return Future.value();
    if (!_observing) {
      _observing = true;
      final binding = WidgetsBinding.instance..addObserver(this);
      _foreground = !_isBackground(binding.lifecycleState);
    }
    _wanted = true;
    if (_running && _status == DistanceStatus.error) _restart = true;
    _denied = false;
    _failed = false;
    return _sync();
  }

  @override
  Future<void> stop() {
    if (_disposed) return _syncing ?? Future.value();
    _wanted = false;
    _denied = false;
    _failed = false;
    return _sync();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _wanted = false;
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _invalidate();
    _sync().ignore();
    super.dispose();
  }

  static bool _isBackground(AppLifecycleState? s) =>
      s == AppLifecycleState.hidden ||
      s == AppLifecycleState.paused ||
      s == AppLifecycleState.detached;

  /// inactive no cierra la cámara: lo provoca el propio diálogo de permiso.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isBackground(state)) {
      _foreground = false;
      if (_denied) _leftWhileDenied = true;
      if (_running) {
        _invalidate();
        // Aunque se vuelva antes de terminar de cerrar, hay que reabrir.
        _restart = true;
        _set(DistanceStatus.starting);
      }
      _sync().ignore();
    } else if (state == AppLifecycleState.resumed) {
      final returned = !_foreground;
      _foreground = true;
      // Solo se reintenta al volver de otra app (ajustes): no al cerrarse el
      // diálogo de permiso, que lo mostraría otra vez.
      if (_leftWhileDenied) _denied = false;
      if (returned) _failed = false;
      _sync().ignore();
    }
  }

  // Apertura y cierre -------------------------------------------------------

  Future<void> _sync() => _syncing ??= _reconcile();

  Future<void> _reconcile() async {
    // Garantiza que _syncing quede asignado antes de avanzar.
    await null;
    while (true) {
      if (_running && (!_shouldRun || _restart)) {
        await _close();
      } else if (!_running && _shouldRun) {
        await _open();
      } else {
        break;
      }
    }
    _syncing = null;
    if (!_wanted) _set(DistanceStatus.starting);
  }

  Future<void> _open() async {
    _restart = false;
    _leftWhileDenied = false;
    final session = ++_session;
    _estimator.clear();
    _lastStart = null;
    _detectErrors = 0;
    _set(DistanceStatus.starting);
    await _loadRatio();
    // Se detuvo mientras tanto: no hay que pedir el permiso.
    if (!_shouldRun || session != _session) return;
    _running = true;
    // Avisa de si hay un ajuste con regla activo.
    _set(DistanceStatus.starting);
    try {
      final source = _source = _newSource();
      _detector = _newDetector();
      await source.open(
        onFrame: (f) => _onFrame(session, f),
        onError: () {
          if (session != _session) return;
          _estimator.clear();
          _set(DistanceStatus.error);
        },
      );
      if (session == _session) _armWatchdog(session);
    } on CameraPermissionDenied {
      await _close();
      _denied = true;
      _set(DistanceStatus.noPermission);
    } catch (e) {
      debugPrint('CameraDistanceMonitor: $e');
      await _close();
      _failed = true;
      _set(DistanceStatus.error);
    }
  }

  Future<void> _close() async {
    _invalidate();
    final source = _source, detector = _detector, detecting = _detecting;
    _source = null;
    _detector = null;
    _set(DistanceStatus.starting);
    await _quietly(() => source?.close());
    // El detector no se cierra con una detección a medias.
    await _quietly(() => detecting?.timeout(const Duration(seconds: 2)));
    _detecting = null;
    await _quietly(() => detector?.close().timeout(const Duration(seconds: 2)));
    _running = false;
  }

  /// Descarta las medidas y cualquier respuesta pendiente de esta sesión.
  void _invalidate() {
    _session++;
    _expiryTimer?.cancel();
    _watchdogTimer?.cancel();
    _estimator.clear();
  }

  static Future<void> _quietly(Future<void>? Function() job) async {
    try {
      await job();
    } catch (e) {
      debugPrint('CameraDistanceMonitor al cerrar: $e');
    }
  }

  // Medición ----------------------------------------------------------------

  void _onFrame(int session, CameraFrame frame) {
    if (session != _session || _detecting != null) return;
    final now = _clock();
    final last = _lastStart;
    if (last != null && now - last < interval) return;
    _lastStart = now;
    _armWatchdog(session);
    late final Future<void> job;
    job = _detect(session, frame).whenComplete(() {
      if (identical(_detecting, job)) _detecting = null;
    });
    _detecting = job;
  }

  Future<void> _detect(int session, CameraFrame frame) async {
    final FaceSample? face;
    try {
      face = await _detector!.detect(frame);
    } catch (e) {
      if (session != _session) return;
      debugPrint('CameraDistanceMonitor: $e');
      if (++_detectErrors >= _maxDetectErrors) {
        _expiryTimer?.cancel();
        _estimator.clear();
        _set(DistanceStatus.error);
      }
      return;
    }
    if (session != _session) return;
    _detectErrors = 0;
    final verdict = face == null
        ? SampleVerdict.invalid
        : _estimator.add(face, _clock());
    switch (verdict) {
      case SampleVerdict.invalid:
        // Un fallo suelto no borra la medida: caduca con el temporizador.
        if (!(_expiryTimer?.isActive ?? false)) _set(DistanceStatus.noFace);
      case SampleVerdict.turned:
        _armExpiry(session);
        _set(DistanceStatus.faceTurned);
      case SampleVerdict.accepted:
        _armExpiry(session);
        _publish();
    }
  }

  void _publish() {
    if (_estimator.focalRatio == null) return _set(DistanceStatus.error);
    final cm = _estimator.distanceCm;
    if (cm == null) {
      // Aún faltan muestras: se conserva el motivo que se estaba mostrando.
      return _set(
        _measured(_status) || _status == DistanceStatus.error
            ? DistanceStatus.starting
            : _status,
      );
    }
    _set(
      Protocol.distanceOk(cm)
          ? DistanceStatus.ok
          : cm < Protocol.targetDistanceCm
          ? DistanceStatus.tooClose
          : DistanceStatus.tooFar,
    );
  }

  void _armExpiry(int session) {
    _expiryTimer?.cancel();
    _expiryTimer = Timer(expiry, () {
      if (session != _session) return;
      _estimator.clear();
      _set(DistanceStatus.noFace);
    });
  }

  void _armWatchdog(int session) {
    _watchdogTimer?.cancel();
    _watchdogTimer = Timer(watchdog, () {
      if (session != _session) return;
      _estimator.clear();
      _set(DistanceStatus.error);
    });
  }

  static bool _measured(DistanceStatus s) =>
      s == DistanceStatus.ok ||
      s == DistanceStatus.tooClose ||
      s == DistanceStatus.tooFar;

  void _set(DistanceStatus s) {
    _status = s;
    _cm = _measured(s) ? _estimator.distanceCm : null;
    _eyes = _estimator.eyes;
    if (!_disposed) notifyListeners();
  }

  // Ajuste con regla --------------------------------------------------------

  Future<void> _loadOptics() async {
    try {
      _optics = (await device.frontCameraOptics())?.focalRatio ?? _optics;
    } catch (_) {}
  }

  Future<void> _loadRatio() async {
    await _loadOptics();
    double? saved;
    try {
      saved = await device.loadFocalRatio();
    } catch (_) {}
    _rulerAdjusted = saved != null && acceptsFocalRatio(saved);
    _estimator.focalRatio = _rulerAdjusted ? saved : _optics;
  }

  @override
  Future<bool> saveFocalRatio(double ratio) async {
    if (_optics == null) await _loadOptics();
    if (!acceptsFocalRatio(ratio)) return false;
    try {
      await device.saveFocalRatio(ratio);
    } catch (_) {
      return false;
    }
    _estimator.focalRatio = ratio;
    _rulerAdjusted = true;
    _reapply();
    return true;
  }

  @override
  Future<bool> resetFocalRatio() async {
    try {
      await device.saveFocalRatio(null);
    } catch (_) {
      return false;
    }
    await _loadRatio();
    _reapply();
    return true;
  }

  /// La ventana guarda píxeles: basta con recalcular con el nuevo ratio.
  void _reapply() {
    if (_disposed) return;
    _estimator.eyes != null ? _publish() : notifyListeners();
  }
}
