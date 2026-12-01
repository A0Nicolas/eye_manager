import 'package:flutter/services.dart';

class ScreenMetrics {
  const ScreenMetrics(this.xdpi, this.ydpi);
  final double xdpi;
  final double ydpi;
  double get dpi => (xdpi + ydpi) / 2;
}

class FrontCameraOptics {
  const FrontCameraOptics(this.focalMm, this.sensorWidthMm);
  final double focalMm;
  final double sensorWidthMm;

  /// Focal dividida por el lado largo del sensor. Multiplicada por el lado
  /// LARGO de la imagen en píxeles da f_px.
  double get focalRatio => focalMm / sensorWidthMm;
}

/// Puente con MainActivity.kt.
class DeviceService {
  const DeviceService();
  static const _method = MethodChannel('eye_manager/device');
  static const _light = EventChannel('eye_manager/light');

  Future<ScreenMetrics> screenMetrics() async {
    final m = (await _method.invokeMapMethod<String, double>('screenMetrics'))!;
    return ScreenMetrics(m['xdpi']!, m['ydpi']!);
  }

  /// null si el teléfono no informa la óptica.
  Future<FrontCameraOptics?> frontCameraOptics() async {
    final m = await _method.invokeMapMethod<String, double>('frontCamera');
    return m == null
        ? null
        : FrontCameraOptics(m['focalMm']!, m['sensorWidthMm']!);
  }

  /// Fija el brillo de la ventana (0..1); -1 devuelve el control al sistema.
  Future<void> setBrightness(double value) =>
      _method.invokeMethod('setBrightness', value);

  /// Brillo aplicado a la ventana; -1 si lo controla el sistema.
  Future<double> brightness() async =>
      (await _method.invokeMethod<double>('getBrightness'))!;

  Future<void> keepScreenOn(bool on) =>
      _method.invokeMethod('keepScreenOn', on);

  /// Ajustes del sistema que alteran brillo o color, entre los que se pueden
  /// leer: 'power_save', 'blue_light', 'extra_dim'. Vacía no garantiza que no
  /// haya ninguno.
  Future<List<String>> displayFilters() async =>
      await _method.invokeListMethod<String>('displayFilters') ?? const [];

  /// Abre los ajustes de la app (permiso de cámara negado).
  Future<void> openAppSettings() => _method.invokeMethod('openAppSettings');

  /// Ajuste con regla, persistente (f_px / lado largo en px); null si no hay.
  Future<double?> loadFocalRatio() =>
      _method.invokeMethod<double>('loadFocalRatio');
  Future<void> saveFocalRatio(double? ratio) =>
      _method.invokeMethod('saveFocalRatio', ratio);

  /// Luz ambiental en lux. Emite un error si no hay sensor.
  Stream<double> lux() =>
      _light.receiveBroadcastStream().map((e) => e as double);
}
