import 'dart:math' as math;

/// Tres componentes: RGB lineal (0..1), LMS, XYZ o L*a*b*, según el contexto.
typedef Vec3 = (double, double, double);

/// Cromaticidad CIE 1976 (u′, v′) o CIE 1931 (x, y), según el contexto.
typedef Uv = (double, double);

enum Vision { normal, protan, deutan, tritan }

// RGB lineal → LMS de Viénot, Brettel y Mollon (1999).
const _rgbToLms = <double>[
  17.8824, 43.5161, 4.11935, //
  3.45565, 27.1554, 3.86714,
  0.0299566, 0.184309, 1.46709,
];
final _lmsToRgb = _invert(_rgbToLms);

// RGB lineal (sRGB, D65) → XYZ, IEC 61966-2-1.
const _rgbToXyz = <double>[
  0.4124, 0.3576, 0.1805, //
  0.2126, 0.7152, 0.0722,
  0.0193, 0.1192, 0.9505,
];
final _xyzToRgb = _invert(_rgbToXyz);

Vec3 rgbToLms(Vec3 c) => _mul(_rgbToLms, c);
Vec3 lmsToRgb(Vec3 c) => _mul(_lmsToRgb, c);
Vec3 linearToXyz(Vec3 c) => _mul(_rgbToXyz, c);
Vec3 xyzToLinear(Vec3 c) => _mul(_xyzToRgb, c);

/// Color lineal tal como lo percibe un dicrómata: Viénot, Brettel y Mollon
/// 1999 para protán y deután; Brettel, Viénot y Mollon 1997 para tritán.
Vec3 simulate(Vec3 rgb, Vision vision) {
  final (l, m, s) = rgbToLms(rgb);
  return switch (vision) {
    Vision.normal => rgb,
    Vision.protan => lmsToRgb((2.02344 * m - 2.52581 * s, m, s)),
    Vision.deutan => lmsToRgb((l, 0.494207 * l + 1.24827 * s, s)),
    Vision.tritan => lmsToRgb(_tritan(l, m, s)),
  };
}

/// Color lineal tal como lo percibe un tricrómata anómalo de [severity]
/// (0 = normal, 1 = dicrómata): Machado, Oliveira y Fernandes 2009, «A
/// physiologically-based model for simulation of color vision deficiency»,
/// IEEE TVCG 15(6):1291–1298. Matrices de su tabla (RGB lineal, pasos de
/// 0,1), interpoladas linealmente entre pasos como sugieren los autores.
Vec3 simulateAnomalous(Vec3 rgb, Vision vision, double severity) {
  if (vision == Vision.normal || severity <= 0) return rgb;
  final table = _machado[vision]!;
  final s = severity.clamp(0.0, 1.0) * 10;
  final i = s.floor().clamp(0, 9);
  final t = s - i;
  final a = i == 0 ? _identity : table[i - 1];
  final b = table[i];
  return _mul([for (var k = 0; k < 9; k++) a[k] + (b[k] - a[k]) * t], rgb);
}

/// Matriz de Machado et al. 2009 para [vision] y severidad k/10 (k = 1..10).
List<double> machadoMatrix(Vision vision, int tenths) =>
    tenths == 0 ? _identity : _machado[vision]![tenths - 1];

const _identity = <double>[1, 0, 0, 0, 1, 0, 0, 0, 1];

const _machado = <Vision, List<List<double>>>{
  Vision.protan: [
    [
      0.856167,
      0.182038,
      -0.038205,
      0.029342,
      0.955115,
      0.015544,
      -0.002880,
      -0.001563,
      1.004443,
    ],
    [
      0.734766,
      0.334872,
      -0.069637,
      0.051840,
      0.919198,
      0.028963,
      -0.004928,
      -0.004209,
      1.009137,
    ],
    [
      0.630323,
      0.465641,
      -0.095964,
      0.069181,
      0.890046,
      0.040773,
      -0.006308,
      -0.007724,
      1.014032,
    ],
    [
      0.539009,
      0.579343,
      -0.118352,
      0.082546,
      0.866121,
      0.051332,
      -0.007136,
      -0.011959,
      1.019095,
    ],
    [
      0.458064,
      0.679578,
      -0.137642,
      0.092785,
      0.846313,
      0.060902,
      -0.007494,
      -0.016807,
      1.024301,
    ],
    [
      0.385450,
      0.769005,
      -0.154455,
      0.100526,
      0.829802,
      0.069673,
      -0.007442,
      -0.022190,
      1.029632,
    ],
    [
      0.319627,
      0.849633,
      -0.169261,
      0.106241,
      0.815969,
      0.077790,
      -0.007025,
      -0.028051,
      1.035076,
    ],
    [
      0.259411,
      0.923008,
      -0.182420,
      0.110296,
      0.804340,
      0.085364,
      -0.006276,
      -0.034346,
      1.040622,
    ],
    [
      0.203876,
      0.990338,
      -0.194214,
      0.112975,
      0.794542,
      0.092483,
      -0.005222,
      -0.041043,
      1.046265,
    ],
    [
      0.152286,
      1.052583,
      -0.204868,
      0.114503,
      0.786281,
      0.099216,
      -0.003882,
      -0.048116,
      1.051998,
    ],
  ],
  Vision.deutan: [
    [
      0.866435,
      0.177704,
      -0.044139,
      0.049567,
      0.939063,
      0.011370,
      -0.003453,
      0.007233,
      0.996220,
    ],
    [
      0.760729,
      0.319078,
      -0.079807,
      0.090568,
      0.889315,
      0.020117,
      -0.006027,
      0.013325,
      0.992702,
    ],
    [
      0.675425,
      0.433850,
      -0.109275,
      0.125303,
      0.847755,
      0.026942,
      -0.007950,
      0.018572,
      0.989378,
    ],
    [
      0.605511,
      0.528560,
      -0.134071,
      0.155318,
      0.812366,
      0.032316,
      -0.009376,
      0.023176,
      0.986200,
    ],
    [
      0.547494,
      0.607765,
      -0.155259,
      0.181692,
      0.781742,
      0.036566,
      -0.010410,
      0.027275,
      0.983136,
    ],
    [
      0.498864,
      0.674741,
      -0.173604,
      0.205199,
      0.754872,
      0.039929,
      -0.011131,
      0.030969,
      0.980162,
    ],
    [
      0.457771,
      0.731899,
      -0.189670,
      0.226409,
      0.731012,
      0.042579,
      -0.011595,
      0.034333,
      0.977261,
    ],
    [
      0.422823,
      0.781057,
      -0.203881,
      0.245752,
      0.709602,
      0.044646,
      -0.011843,
      0.037423,
      0.974421,
    ],
    [
      0.392952,
      0.823610,
      -0.216562,
      0.263559,
      0.690210,
      0.046232,
      -0.011910,
      0.040281,
      0.971630,
    ],
    [
      0.367322,
      0.860646,
      -0.227968,
      0.280085,
      0.672501,
      0.047413,
      -0.011820,
      0.042940,
      0.968881,
    ],
  ],
  Vision.tritan: [
    [
      0.926670,
      0.092514,
      -0.019184,
      0.021191,
      0.964503,
      0.014306,
      0.008437,
      0.054813,
      0.936750,
    ],
    [
      0.895720,
      0.133330,
      -0.029050,
      0.029997,
      0.945400,
      0.024603,
      0.013027,
      0.104707,
      0.882266,
    ],
    [
      0.905871,
      0.127791,
      -0.033662,
      0.026856,
      0.941251,
      0.031893,
      0.013410,
      0.148296,
      0.838294,
    ],
    [
      0.948035,
      0.089490,
      -0.037526,
      0.014364,
      0.946792,
      0.038844,
      0.010853,
      0.193991,
      0.795156,
    ],
    [
      1.017277,
      0.027029,
      -0.044306,
      -0.006113,
      0.958479,
      0.047634,
      0.006379,
      0.248708,
      0.744913,
    ],
    [
      1.104996,
      -0.046633,
      -0.058363,
      -0.032137,
      0.971635,
      0.060503,
      0.001336,
      0.317922,
      0.680742,
    ],
    [
      1.193214,
      -0.109812,
      -0.083402,
      -0.058496,
      0.979410,
      0.079086,
      -0.002346,
      0.403492,
      0.598854,
    ],
    [
      1.257728,
      -0.139648,
      -0.118081,
      -0.078003,
      0.975409,
      0.102594,
      -0.003316,
      0.501214,
      0.502102,
    ],
    [
      1.278864,
      -0.125333,
      -0.153531,
      -0.084748,
      0.957674,
      0.127074,
      -0.000989,
      0.601151,
      0.399838,
    ],
    [
      1.255528,
      -0.076749,
      -0.178779,
      -0.078411,
      0.930809,
      0.147602,
      0.004733,
      0.691367,
      0.303900,
    ],
  ],
};

// Brettel 1997, tritán: se conserva L y M y se sustituye S por el valor del
// semiplano que contiene el neutro y el estímulo ancla: 660 nm para los
// colores más rojos que el neutro (L/M mayor) y 485 nm para el resto.
// Cromaticidades CIE 1931 del lugar espectral.
final _whiteLms = rgbToLms((1, 1, 1));
final _normal660 = _cross(_whiteLms, _xyLms((0.72997, 0.27003)));
final _normal485 = _cross(_whiteLms, _xyLms((0.06871, 0.20072)));

Vec3 _tritan(double l, double m, double s) {
  final reddish = l * _whiteLms.$2 - m * _whiteLms.$1 >= 0;
  final n = reddish ? _normal660 : _normal485;
  return (l, m, -(n.$1 * l + n.$2 * m) / n.$3);
}

Vec3 _xyLms(Uv xy) =>
    rgbToLms(xyzToLinear((xy.$1 / xy.$2, 1, (1 - xy.$1 - xy.$2) / xy.$2)));

Vec3 _cross(Vec3 a, Vec3 b) => (
  a.$2 * b.$3 - a.$3 * b.$2,
  a.$3 * b.$1 - a.$1 * b.$3,
  a.$1 * b.$2 - a.$2 * b.$1,
);

/// Luminancia relativa de un color RGB lineal (Y de CIE XYZ, blanco = 1).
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

// --- Espacios de cromaticidad ------------------------------------------

/// (x, y) de un XYZ.
Uv xyzToXy(Vec3 c) {
  final s = c.$1 + c.$2 + c.$3;
  return (c.$1 / s, c.$2 / s);
}

/// XYZ de una cromaticidad (x, y) con luminancia [y].
Vec3 xyYToXyz(Uv xy, double y) =>
    (y * xy.$1 / xy.$2, y, y * (1 - xy.$1 - xy.$2) / xy.$2);

/// (u′, v′) de un XYZ.
Uv xyzToUv(Vec3 c) {
  final d = c.$1 + 15 * c.$2 + 3 * c.$3;
  return (4 * c.$1 / d, 9 * c.$2 / d);
}

/// (u′, v′) de una cromaticidad (x, y).
Uv xyToUv(Uv xy) {
  final d = -2 * xy.$1 + 12 * xy.$2 + 3;
  return (4 * xy.$1 / d, 9 * xy.$2 / d);
}

/// XYZ de una cromaticidad (u′, v′) con luminancia [y].
Vec3 uvYToXyz(Uv uv, double y) => (
  y * 9 * uv.$1 / (4 * uv.$2),
  y,
  y * (12 - 3 * uv.$1 - 20 * uv.$2) / (4 * uv.$2),
);

/// RGB lineal de (u′, v′, Y); puede salir de la gama (ver [inGamut]).
Vec3 uvYToLinear(Uv uv, double y) => xyzToLinear(uvYToXyz(uv, y));

/// (u′, v′) de un color RGB lineal.
Uv linearToUv(Vec3 c) => xyzToUv(linearToXyz(c));

/// ¿Cabe en sRGB sin recorte?
bool inGamut(Vec3 c, [double eps = 1e-9]) =>
    c.$1 >= -eps &&
    c.$2 >= -eps &&
    c.$3 >= -eps &&
    c.$1 <= 1 + eps &&
    c.$2 <= 1 + eps &&
    c.$3 <= 1 + eps;

double uvDistance(Uv a, Uv b) =>
    math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2));

// --- Líneas de confusión (Cambridge Colour Test) -----------------------

/// Ejes de confusión del Cambridge Colour Test.
enum ConfusionAxis {
  protan((0.747, 0.253)),
  deutan((1.40, -0.40)),
  tritan((0.171, 0.0));

  const ConfusionAxis(this.copunctalXy);

  /// Punto copuntual en CIE 1931 xy. Regan, Reffin y Mollon 1994, Vision
  /// Res 34:1279–1299.
  final Uv copunctalXy;

  /// El mismo punto en u′v′.
  Uv get copunctalUv => xyToUv(copunctalXy);

  /// Dirección unitaria en u′v′ desde [backgroundUv] hacia el punto
  /// copuntual.
  Uv get towardCopunctal {
    final (cu, cv) = copunctalUv;
    final du = cu - backgroundUv.$1, dv = cv - backgroundUv.$2;
    final n = math.sqrt(du * du + dv * dv);
    return (du / n, dv / n);
  }

  /// Lado de la línea con más gama en sRGB (1 = hacia el copuntual): rojizo
  /// en protán y deután, violáceo en tritán. Se calcula con
  /// [referenceLuminances].
  int get gamutSide => _gamutSides[index];

  /// Dirección unitaria por la que se desplazan los estímulos de este eje.
  Uv get direction {
    final (u, v) = towardCopunctal;
    return (gamutSide * u, gamutSide * v);
  }
}

/// Gris de fondo: casi el blanco D65 (0,1978; 0,4683). El CCT usa un fondo
/// neutro de cromaticidad parecida (Regan 1994).
const Uv backgroundUv = (0.198, 0.469);

/// Ruido de luminancia: 6 niveles equiprobables que cubren 2,2:1, como los
/// 7,6–17,0 cd/m² del CCT (Regan 1994). Y relativo al blanco de la pantalla.
const double minNoiseLuminance = 0.16;
const int noiseLevels = 6;
const double noiseRange = 2.2;

/// Luminancias de los 6 niveles, de menor a mayor.
final List<double> referenceLuminances = [
  for (var k = 0; k < noiseLevels; k++)
    minNoiseLuminance * math.pow(noiseRange, k / (noiseLevels - 1)),
];

final List<int> _gamutSides = [
  for (final axis in ConfusionAxis.values)
    _maxAlong(axis.towardCopunctal, referenceLuminances) >=
            _maxAlong(_neg(axis.towardCopunctal), referenceLuminances)
        ? 1
        : -1,
];

Uv _neg(Uv d) => (-d.$1, -d.$2);

/// (u′, v′) desplazado [delta] por la dirección unitaria [dir].
Uv shiftUv(Uv from, Uv dir, double delta) =>
    (from.$1 + dir.$1 * delta, from.$2 + dir.$2 * delta);

/// Color (RGB lineal) a [delta] de [backgroundUv] sobre la línea de
/// confusión de [axis], con luminancia [y]. null si no cabe en sRGB.
Vec3? confusionColor(ConfusionAxis axis, double delta, double y) {
  final c = uvYToLinear(shiftUv(backgroundUv, axis.direction, delta), y);
  return inGamut(c) ? c : null;
}

/// Mayor Δu′v′ por [axis] que cabe en sRGB con todas las [luminances].
double maxDelta(ConfusionAxis axis, [List<double>? luminances]) =>
    _maxAlong(axis.direction, luminances ?? referenceLuminances);

/// Mayor Δu′v′ por la dirección [dir] desde [from] que cabe en sRGB con todas
/// las [luminances] (bisección).
double maxDeltaAlong(Uv dir, List<double> luminances, [Uv? from]) =>
    _maxAlong(dir, luminances, from ?? backgroundUv);

double _maxAlong(Uv dir, List<double> luminances, [Uv from = backgroundUv]) {
  bool fits(double d) =>
      luminances.every((y) => inGamut(uvYToLinear(shiftUv(from, dir, d), y)));
  if (!fits(0)) return 0;
  var lo = 0.0, hi = 0.5;
  for (var i = 0; i < 40; i++) {
    final mid = (lo + hi) / 2;
    fits(mid) ? lo = mid : hi = mid;
  }
  return lo;
}

// --- Auxiliares ---------------------------------------------------------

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
