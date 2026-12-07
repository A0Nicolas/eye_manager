import 'dart:math' as math;

typedef _Point = (double, double);

/// Semigrosor del trazo: unas 3 filas de puntos grandes por trazo, para que la
/// cifra se lea entre el ruido de luminancia.
const _halfStroke = 0.155;

/// ¿(x, y) cae dentro del trazo del [digit]? Dígito propio centrado en el
/// origen, con y hacia abajo, de unos ±0,56 de ancho por ±0,78 de alto.
bool digitContains(int digit, double x, double y) {
  if (x.abs() > 0.6 || y.abs() > 0.8) return false;
  for (final line in _digits[digit]) {
    for (var i = 1; i < line.length; i++) {
      if (_distanceSquared(x, y, line[i - 1], line[i]) <=
          _halfStroke * _halfStroke) {
        return true;
      }
    }
  }
  return false;
}

/// Escala y desplazamiento horizontal de cada cifra en un número de 2 cifras.
const double twoDigitScale = 0.64;
const double twoDigitOffset = 0.40;

/// Posición de una cifra dentro de un número.
enum DigitSlot { single, left, right }

/// ¿(x, y) del disco unidad cae en la cifra [digit] colocada en [slot]?
bool slotContains(int digit, DigitSlot slot, double x, double y) =>
    switch (slot) {
      DigitSlot.single => digitContains(digit, x, y),
      DigitSlot.left => digitContains(
        digit,
        (x + twoDigitOffset) / twoDigitScale,
        y / twoDigitScale,
      ),
      DigitSlot.right => digitContains(
        digit,
        (x - twoDigitOffset) / twoDigitScale,
        y / twoDigitScale,
      ),
    };

/// ¿(x, y) del disco unidad cae en el número [number] (0..99)? Las cifras de
/// un número de 2 cifras van reducidas, a izquierda y derecha.
bool numberContains(int number, double x, double y) => number < 10
    ? slotContains(number, DigitSlot.single, x, y)
    : slotContains(number ~/ 10, DigitSlot.left, x, y) ||
          slotContains(number % 10, DigitSlot.right, x, y);

double _distanceSquared(double x, double y, _Point a, _Point b) {
  final dx = b.$1 - a.$1;
  final dy = b.$2 - a.$2;
  final t = (((x - a.$1) * dx + (y - a.$2) * dy) / (dx * dx + dy * dy)).clamp(
    0.0,
    1.0,
  );
  final ex = x - a.$1 - t * dx;
  final ey = y - a.$2 - t * dy;
  return ex * ex + ey * ey;
}

/// Arco de elipse en grados; 270 es arriba.
List<_Point> _arc(
  double cx,
  double cy,
  double rx,
  double ry,
  double from,
  double to,
) {
  final n = ((to - from).abs() / 15).ceil();
  return [
    for (var i = 0; i <= n; i++)
      (
        cx + rx * math.cos((from + (to - from) * i / n) * math.pi / 180),
        cy + ry * math.sin((from + (to - from) * i / n) * math.pi / 180),
      ),
  ];
}

final List<List<List<_Point>>> _digits = () {
  final six = [
    _arc(0.40, 0.22, 0.77, 0.84, 260, 180),
    _arc(0, 0.25, 0.37, 0.37, 0, 360),
  ];
  return [
    [_arc(0, 0, 0.37, 0.62, 0, 360)],
    // Sin base: con el trazo grueso, la base lo confundía con el 2.
    [
      [(-0.24, -0.36), (0.06, -0.62), (0.06, 0.62)],
    ],
    [
      [..._arc(0, -0.28, 0.36, 0.34, 190, 400), (-0.36, 0.62), (0.38, 0.62)],
    ],
    [
      _arc(-0.02, -0.31, 0.34, 0.31, 205, 450),
      _arc(-0.02, 0.31, 0.38, 0.31, 270, 515),
    ],
    [
      [(0.16, 0.62), (0.16, -0.62), (-0.40, 0.22), (0.42, 0.22)],
    ],
    [
      [
        (0.32, -0.62),
        (-0.26, -0.62),
        (-0.32, -0.03),
        ..._arc(-0.02, 0.22, 0.38, 0.40, 218, 510),
      ],
    ],
    six,
    [
      [(-0.36, -0.62), (0.36, -0.62), (0.02, 0.0), (-0.08, 0.62)],
    ],
    [_arc(0, -0.32, 0.31, 0.30, 0, 360), _arc(0, 0.28, 0.37, 0.34, 0, 360)],
    [
      for (final line in six) [for (final (x, y) in line) (-x, -y)],
    ],
  ];
}();
