/// Agudeza visual (Dart puro): optotipo, tamaños y orientaciones.
///
/// La prueba en sí está en acuity_engine.dart.
library;

import 'dart:math' as math;

const double testDistanceMm = 400;

/// Diámetro del optotipo en píxeles físicos: 5′ × 10^LogMAR a 40 cm
/// (Landolt C, ISO 8596). [tenths] en décimas de LogMAR.
double optotypeDiameterPx(int tenths, double dpi) =>
    optotypeDiameterPxCenti(tenths * 10, dpi);

/// Igual que [optotypeDiameterPx], con LogMAR en centésimas.
double optotypeDiameterPxCenti(int centi, double dpi) =>
    2 *
    testDistanceMm *
    math.tan(5 / 60 * math.pi / 180 / 2) *
    math.pow(10, centi / 100) *
    dpi /
    25.4;

/// Abertura de la Landolt C en píxeles físicos: 1/5 del diámetro.
double gapPx(int centi, double dpi) => optotypeDiameterPxCenti(centi, dpi) / 5;

/// Snellen 20/x con los valores normalizados de la escala, para 0..10.
String snellen(int tenths) {
  const x = [20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200];
  return '20/${x[tenths]}';
}

/// Dirección de la abertura, en sentido horario desde arriba.
enum LandoltOrientation {
  up('arriba'),
  upRight('arriba a la derecha'),
  right('la derecha'),
  downRight('abajo a la derecha'),
  down('abajo'),
  downLeft('abajo a la izquierda'),
  left('la izquierda'),
  upLeft('arriba a la izquierda');

  const LandoltOrientation(this.label);

  /// Se lee tras "Abertura hacia".
  final String label;

  /// Ángulo en grados, en sentido horario desde arriba.
  int get degrees => index * 45;

  bool get diagonal => index.isOdd;

  /// Las cuatro direcciones principales, en el orden de la escalera antigua.
  static const cardinal = [up, right, down, left];

  /// Opciones de un ensayo con [choices] 4 u 8.
  static List<LandoltOrientation> options(int choices) => switch (choices) {
    4 => cardinal,
    8 => values,
    _ => throw ArgumentError.value(choices, 'choices', 'debe ser 4 u 8'),
  };
}

/// Orientaciones al azar, sin más de dos iguales seguidas.
class OrientationSequence {
  OrientationSequence([math.Random? random])
    : _random = random ?? math.Random();
  final math.Random _random;
  LandoltOrientation? _last;
  bool _repeated = false;

  /// Siguiente orientación entre [choices] opciones (4 u 8).
  LandoltOrientation next([int choices = 4]) {
    final options = [
      for (final o in LandoltOrientation.options(choices))
        if (!(_repeated && o == _last)) o,
    ];
    final o = options[_random.nextInt(options.length)];
    _repeated = o == _last;
    return _last = o;
  }
}
