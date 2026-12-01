import 'dart:math' as math;

import '../../../core/models.dart';
import 'median.dart';

/// Un rostro detectado en un fotograma. Ángulos en grados.
class FaceSample {
  const FaceSample({
    required this.eyeDistancePx,
    required this.longSidePx,
    required this.yaw,
    required this.pitch,
    required this.roll,
  });
  final double eyeDistancePx;

  /// Lado largo de la imagen analizada, en píxeles.
  final double longSidePx;
  final double? yaw;
  final double? pitch;
  final double? roll;

  /// El giro lateral acorta la distancia entre ojos y la falsea: es el límite
  /// más estricto. Un ángulo desconocido no se da por bueno.
  bool get turned =>
      !_within(yaw, DistanceEstimator.maxYaw) ||
      !_within(pitch, DistanceEstimator.maxPitch) ||
      !_within(roll, DistanceEstimator.maxRoll);

  static bool _within(double? angle, double limit) =>
      angle != null && angle.abs() <= limit;
}

/// Mediana reciente de la distancia entre ojos, para el ajuste con regla.
class EyeSample {
  const EyeSample({
    required this.eyeDistancePx,
    required this.longSidePx,
    required this.stable,
  });
  final double eyeDistancePx;
  final double longSidePx;

  /// Ventana llena y con poca dispersión.
  final bool stable;
}

enum SampleVerdict { accepted, turned, invalid }

/// Distancia al rostro a partir de la separación entre los ojos en la imagen.
/// Distancia = f_px × 63 mm / separación en px, con f_px = ratio × lado largo.
class DistanceEstimator {
  DistanceEstimator({double? focalRatio}) {
    this.focalRatio = focalRatio;
  }

  static const maxYaw = 12.0;
  static const maxPitch = 25.0;
  static const maxRoll = 20.0;

  static const windowSize = 5;
  static const minSamples = 3;

  /// Las muestras más viejas no cuentan para la mediana.
  static const maxAge = Duration(milliseconds: 1500);
  static const _maxSpread = 0.06;

  static const minRatio = 0.4;
  static const maxRatio = 1.6;
  static const _ipdCm = Protocol.interpupillaryMm / 10;

  static bool plausibleRatio(double? r) =>
      r != null && r.isFinite && r >= minRatio && r <= maxRatio;

  /// Un ajuste con regla no puede alejarse más que esto de la óptica.
  static const maxOpticsDeviation = 0.20;

  /// [r] es creíble y, si se conoce la óptica, cercano a ella.
  static bool acceptableRatio(double? r, {double? optics}) =>
      plausibleRatio(r) &&
      (!plausibleRatio(optics) ||
          (r! / optics! - 1).abs() <= maxOpticsDeviation + 1e-9);

  /// Ajuste con regla a 40 cm. null si el valor es absurdo.
  static double? ratioFromRuler({
    required double eyeDistancePx,
    required double longSidePx,
  }) {
    if (!(eyeDistancePx > 0) || !(longSidePx > 0)) return null;
    final r = eyeDistancePx * Protocol.targetDistanceCm / (_ipdCm * longSidePx);
    return plausibleRatio(r) ? r : null;
  }

  double? _ratio;
  double? get focalRatio => _ratio;

  /// Un valor absurdo equivale a no tener calibración.
  set focalRatio(double? r) => _ratio = plausibleRatio(r) ? r : null;

  final _window = <(Duration, FaceSample)>[];

  SampleVerdict add(FaceSample s, Duration at) {
    if (!s.eyeDistancePx.isFinite ||
        s.eyeDistancePx <= 0 ||
        !s.longSidePx.isFinite ||
        s.longSidePx <= s.eyeDistancePx) {
      return SampleVerdict.invalid;
    }
    if (s.turned) {
      clear();
      return SampleVerdict.turned;
    }
    // Con otra resolución los píxeles no son comparables.
    if (_window.isNotEmpty && _window.last.$2.longSidePx != s.longSidePx) {
      clear();
    }
    _window
      ..removeWhere((e) => at - e.$1 > maxAge)
      ..add((at, s));
    if (_window.length > windowSize) _window.removeAt(0);
    return SampleVerdict.accepted;
  }

  EyeSample? get eyes {
    if (_window.length < minSamples) return null;
    final px = _window.map((e) => e.$2.eyeDistancePx).toList();
    final m = median(px)!;
    final spread = (px.reduce(math.max) - px.reduce(math.min)) / m;
    return EyeSample(
      eyeDistancePx: m,
      longSidePx: _window.last.$2.longSidePx,
      stable: px.length == windowSize && spread <= _maxSpread,
    );
  }

  /// null sin muestras suficientes o sin calibración. Se redondea a 0,001 cm
  /// para que el error de coma flotante no decida en los límites.
  double? get distanceCm {
    final e = eyes, r = _ratio;
    if (e == null || r == null) return null;
    final cm = r * e.longSidePx * _ipdCm / e.eyeDistancePx;
    return (cm * 1000).round() / 1000;
  }

  void clear() => _window.clear();
}
