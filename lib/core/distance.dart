import 'package:flutter/widgets.dart';

enum DistanceStatus {
  starting,
  ok,
  tooClose,
  tooFar,
  faceTurned,
  noFace,
  noPermission,
  error,
}

/// Medición de distancia en vivo. La implementa features/calibration.
abstract class DistanceMonitor extends ChangeNotifier {
  DistanceStatus get status;

  /// Mediana reciente en cm; null si no hay una medida vigente.
  double? get distanceCm;

  Future<void> start();
  Future<void> stop();
}

/// Construye la pantalla que exige distancia correcta antes de medir un ojo.
typedef DistanceCheckBuilder = Widget Function(VoidCallback onReady);
