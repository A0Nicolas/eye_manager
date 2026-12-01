import 'dart:math' as math;

/// Tres componentes: RGB lineal (0..1), LMS o L*a*b*, según el contexto.
typedef Vec3 = (double, double, double);

enum Vision { normal, protan, deutan }

// RGB lineal → LMS de Viénot, Brettel y Mollon (1999).
const _rgbToLms = <double>[
  17.8824, 43.5161, 4.11935, //
  3.45565, 27.1554, 3.86714,
  0.0299566, 0.184309, 1.46709,
];
final _lmsToRgb = _invert(_rgbToLms);

Vec3 rgbToLms(Vec3 c) => _mul(_rgbToLms, c);
Vec3 lmsToRgb(Vec3 c) => _mul(_lmsToRgb, c);

/// Color lineal tal como lo percibe un dicrómata (Viénot 1999).
Vec3 simulate(Vec3 rgb, Vision vision) {
  final (l, m, s) = rgbToLms(rgb);
  return switch (vision) {
    Vision.normal => rgb,
    Vision.protan => lmsToRgb((2.02344 * m - 2.52581 * s, m, s)),
    Vision.deutan => lmsToRgb((l, 0.494207 * l + 1.24827 * s, s)),
  };
}

/// Luminancia relativa de un color RGB lineal.
double luminance(Vec3 c) => 0.2126 * c.$1 + 0.7152 * c.$2 + 0.0722 * c.$3;

Vec3 argbToLinear(int argb) => (
  _decode(argb >> 16 & 0xFF),
  _decode(argb >> 8 & 0xFF),
  _decode(argb & 0xFF),
);

int linearToArgb(Vec3 c) =>
    0xFF000000 | _encode(c.$1) << 16 | _encode(c.$2) << 8 | _encode(c.$3);

/// L*a*b* (D65) de un color RGB lineal.
Vec3 toLab(Vec3 c) {
  double f(double t) =>
      t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
  final x = f((0.4124 * c.$1 + 0.3576 * c.$2 + 0.1805 * c.$3) / 0.9505);
  final y = f(luminance(c));
  final z = f((0.0193 * c.$1 + 0.1192 * c.$2 + 0.9505 * c.$3) / 1.089);
  return (116 * y - 16, 500 * (x - y), 200 * (y - z));
}

double _decode(int v) {
  final c = v / 255;
  return c <= 0.04045
      ? c / 12.92
      : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
}

int _encode(double v) {
  final c = v.clamp(0.0, 1.0);
  final e = c <= 0.0031308
      ? 12.92 * c
      : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;
  return (e * 255).round();
}

Vec3 _mul(List<double> m, Vec3 v) => (
  m[0] * v.$1 + m[1] * v.$2 + m[2] * v.$3,
  m[3] * v.$1 + m[4] * v.$2 + m[5] * v.$3,
  m[6] * v.$1 + m[7] * v.$2 + m[8] * v.$3,
);

List<double> _invert(List<double> m) {
  final c0 = m[4] * m[8] - m[5] * m[7];
  final c1 = m[5] * m[6] - m[3] * m[8];
  final c2 = m[3] * m[7] - m[4] * m[6];
  final d = m[0] * c0 + m[1] * c1 + m[2] * c2;
  return [
    c0 / d,
    (m[2] * m[7] - m[1] * m[8]) / d,
    (m[1] * m[5] - m[2] * m[4]) / d,
    c1 / d,
    (m[0] * m[8] - m[2] * m[6]) / d,
    (m[2] * m[3] - m[0] * m[5]) / d,
    c2 / d,
    (m[1] * m[6] - m[0] * m[7]) / d,
    (m[0] * m[4] - m[1] * m[3]) / d,
  ];
}
