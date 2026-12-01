import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/device_service.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/lux_filter.dart';

/// Luz ambiental filtrada. El canal nativo admite un solo oyente: iniciar un
/// vigilante detiene al anterior antes de suscribirse.
class LuxWatcher {
  LuxWatcher(this.onTick);

  /// Se llama en cada muestra y al fallar el sensor.
  final void Function() onTick;

  static const tick = Duration(milliseconds: 200);
  static LuxWatcher? _active;

  final _filter = LuxFilter();
  StreamSubscription<double>? _sub;
  Timer? _timer;

  /// Último valor del sensor, que solo avisa cuando cambia.
  double? _last;
  bool _failed = false;

  /// No hay sensor, o dejó de funcionar.
  bool get failed => _failed;
  double? get lux => _failed ? null : _filter.lux;
  bool get ok => lux != null && Protocol.luxOk(lux!);
  bool get running => _timer != null;

  /// No hace nada si ya está en marcha.
  void start(DeviceService device) {
    if (running) return;
    _active?.stop();
    _active = this;
    _filter.clear();
    _last = null;
    _failed = false;
    _timer = Timer.periodic(tick, (_) {
      final v = _last;
      if (v != null) _filter.add(v);
      onTick();
    });
    try {
      _sub = device.lux().listen((v) {
        _failed = false;
        _last = v;
      }, onError: (Object _) => _fail());
    } catch (_) {
      _failed = true;
    }
  }

  void _fail() {
    if (!running) return;
    _failed = true;
    _last = null;
    _filter.clear();
    onTick();
  }

  void stop() {
    if (identical(_active, this)) _active = null;
    _timer?.cancel();
    _timer = null;
    _sub?.cancel().ignore();
    _sub = null;
  }
}

/// Condición de luz con el motivo por el que no se cumple.
class LuxTile extends StatelessWidget {
  const LuxTile({super.key, required this.watcher, required this.failedHint});
  final LuxWatcher watcher;
  final String failedHint;

  @override
  Widget build(BuildContext context) {
    final v = watcher.lux;
    final low = v != null && v < Protocol.minLux;
    final range =
        'Debe haber entre ${Protocol.minLux.round()} y '
        '${Protocol.maxLux.round()} lx.';
    final (kind, value, label, hint) = watcher.failed
        ? (StatusKind.error, 'Sin sensor', null, failedHint)
        : v == null
        ? (
            StatusKind.neutral,
            'Sin dato',
            null,
            'Esperando al sensor de luz. No lo tapes: está junto a la cámara.',
          )
        : watcher.ok
        ? (StatusKind.ok, '${Protocol.shownLux(v)} lx', null, null)
        : (
            StatusKind.warning,
            '${Protocol.shownLux(v)} lx',
            low ? 'Poca luz' : 'Mucha luz',
            low
                ? 'Enciende otra lámpara o acércate a una ventana. $range'
                : 'Aléjate de la ventana o de la lámpara. $range',
          );
    return ConditionTile(
      icon: Icons.wb_sunny_rounded,
      title: 'Luz del lugar',
      value: value,
      kind: kind,
      statusLabel: label,
      hint: hint,
    );
  }
}
