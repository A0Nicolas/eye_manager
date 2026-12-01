/// Agudeza visual (Dart puro). Agudezas en décimas de LogMAR enteras.
library;

import 'dart:math' as math;

const double testDistanceMm = 400;
const int firstLineTenths = 10;
const int optotypesPerLine = 5;
const int hitsToPass = 3;

/// Hasta esta línea la abertura mide menos de 2 px en el teléfono de prueba.
const int limitedResolutionMaxTenths = 2;

/// Diámetro del optotipo en píxeles físicos: 5′ × 10^LogMAR a 40 cm.
double optotypeDiameterPx(int tenths, double dpi) =>
    2 *
    testDistanceMm *
    math.tan(5 / 60 * math.pi / 180 / 2) *
    math.pow(10, tenths / 10) *
    dpi /
    25.4;

/// Snellen 20/x con los valores normalizados de la escala, para 0..10.
String snellen(int tenths) {
  const x = [20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200];
  return '20/${x[tenths]}';
}

/// Dirección de la abertura.
enum LandoltOrientation { up, right, down, left }

/// Orientaciones al azar, sin más de dos iguales seguidas.
class OrientationSequence {
  OrientationSequence([math.Random? random])
    : _random = random ?? math.Random();
  final math.Random _random;
  LandoltOrientation? _last;
  bool _repeated = false;

  LandoltOrientation next() {
    final options = [
      for (final o in LandoltOrientation.values)
        if (!(_repeated && o == _last)) o,
    ];
    final o = options[_random.nextInt(options.length)];
    _repeated = o == _last;
    return _last = o;
  }
}

/// Escalera de 1,0 a 0,0 en pasos de 0,1. Inmutable.
class AcuityStaircase {
  const AcuityStaircase() : this._(firstLineTenths, 0, 0, null, false);

  const AcuityStaircase._(
    this.lineTenths,
    this.index,
    this.hits,
    this.resultTenths,
    this.finished,
  );

  /// Línea en curso.
  final int lineTenths;

  /// Optotipos ya respondidos en la línea, 0..4.
  final int index;
  final int hits;

  /// Última línea aprobada. null = ninguna (peor que 1,0).
  final int? resultTenths;
  final bool finished;

  /// Registra una respuesta. "No la distingo" es [correct] = false.
  AcuityStaircase answer({required bool correct}) {
    if (finished) throw StateError('La prueba ya terminó');
    final h = hits + (correct ? 1 : 0);
    if (index + 1 < optotypesPerLine) {
      return AcuityStaircase._(lineTenths, index + 1, h, resultTenths, false);
    }
    if (h < hitsToPass) {
      return AcuityStaircase._(lineTenths, index, h, resultTenths, true);
    }
    return lineTenths == 0
        ? AcuityStaircase._(0, index, h, 0, true)
        : AcuityStaircase._(lineTenths - 1, 0, 0, lineTenths, false);
  }
}
