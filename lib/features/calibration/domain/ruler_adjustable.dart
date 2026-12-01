import 'distance_estimator.dart';

/// Monitor de distancia que admite el ajuste con regla.
abstract interface class RulerAdjustable {
  /// Distancia entre ojos vigente, en píxeles; null si no hay rostro válido.
  EyeSample? get eyes;

  /// La cámara funciona, pero no hay ratio focal: hace falta la regla.
  bool get needsCalibration;

  /// Se está midiendo con un ajuste con regla, no con la óptica.
  bool get rulerAdjusted;

  /// El ratio es creíble para este teléfono.
  bool acceptsFocalRatio(double ratio);

  /// Guarda el ajuste y lo aplica. false si no es creíble o no se pudo guardar.
  Future<bool> saveFocalRatio(double ratio);

  /// Borra el ajuste y vuelve al valor de la óptica. false si no se pudo.
  Future<bool> resetFocalRatio();
}
