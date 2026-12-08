import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';

// Observador simulado que responde el catálogo completo.
//
// Percibe cada punto con la simulación de su visión: Viénot 1999 (protán y
// deután) o Brettel 1997 (tritán) si la severidad es 1 (dicrómata), y
// Machado, Oliveira y Fernandes 2009 si es menor (tricrómata anómalo).
// Ve una figura si la cromaticidad media de sus puntos se separa de la del
// fondo al menos [observerChromaticThreshold], o si su claridad media se
// separa al menos [observerLightnessThreshold] (el control acromático).
// Es un observador ideal y sin ruido: responde siempre igual.

/// Umbral cromático: 0,012 u′v′, 1,2 veces el límite normal Trivector del
/// CCT para protán y deután (< 0,0100; Regan 1994, citado por Hasrod y Rubin
/// 2019). Un observador normal algo peor que el promedio, como en un móvil
/// sin calibrar. Regla propia de las pruebas.
const double observerChromaticThreshold = 0.012;

/// Umbral de claridad: 10 unidades L*, la mitad del recorrido de L* del
/// ruido de luminancia (≈ 19 L* entre los niveles 0,16 y 0,35): una
/// diferencia menor se pierde en el ruido. Regla propia de las pruebas.
const double observerLightnessThreshold = 10;

/// Color lineal percibido por [vision] con [severity] (1 = dicrómata).
Vec3 perceive(Vec3 rgb, Vision vision, double severity) => severity >= 1
    ? simulate(rgb, vision)
    : simulateAnomalous(rgb, vision, severity);

/// Contraste percibido (Δu′v′, ΔL*) entre los puntos de la clase [mask] y
/// los del fondo (máscara 0).
(double, double) perceivedContrast(
  Plate p,
  int mask,
  Vision vision,
  double severity,
) {
  (double, double, double) mean(int m) {
    var (u, w, l, n) = (0.0, 0.0, 0.0, 0);
    for (final d in p.dots) {
      if (d.mask != m) continue;
      final c = perceive(argbToLinear(d.argb), vision, severity);
      final (du, dv) = linearToUv(c);
      u += du;
      w += dv;
      l += toLab(c).$1;
      n++;
    }
    return (u / n, w / n, l / n);
  }

  final a = mean(mask), b = mean(0);
  return (
    math.sqrt(math.pow(a.$1 - b.$1, 2) + math.pow(a.$2 - b.$2, 2)),
    (a.$3 - b.$3).abs(),
  );
}

class SimulatedObserver {
  const SimulatedObserver(this.vision, {this.severity = 1});
  final Vision vision;
  final double severity;

  bool sees(Plate p, int mask) {
    if (!p.dots.any((d) => d.mask == mask)) return false;
    final (chroma, lightness) = perceivedContrast(p, mask, vision, severity);
    return chroma >= observerChromaticThreshold ||
        lightness >= observerLightnessThreshold;
  }

  /// Cribado: la cifra principal si la ve; si no, la alternativa de la
  /// transformación si la ve; si no, «No veo número» (null).
  int? readNumber(Plate p) {
    if (sees(p, firstFigure)) return p.spec.number;
    if (p.spec.kind == PlateKind.transformation && sees(p, secondFigure)) {
      return p.spec.altNumber;
    }
    return null;
  }

  /// Escalera: cuadrantes de las figuras que ve.
  Set<int> tap(Plate p) => {
    for (final (i, f) in p.spec.figures.indexed)
      if (sees(p, 1 << i)) f.quadrant,
  };

  /// Responde la lámina actual de [exam].
  void answer(ColorExam exam) {
    final plate = Plate.generate(exam.current);
    if (exam.current.kind.quadrants) {
      exam.answerTaps(tap(plate), rtMs: 1500);
    } else {
      exam.answerNumber(readNumber(plate), rtMs: 1500);
    }
  }
}

/// Resultado de un observador simulado que responde un catálogo completo
/// generado con [seed]. [severity] < 1 usa la simulación de anómalos de
/// Machado et al. 2009; 1, la de dicrómatas. Sirve también para generar PDF
/// de muestra.
ColorResult simulatedColorResult({
  required Vision vision,
  double severity = 1,
  int seed = 0,
}) {
  final exam = ColorExam(math.Random(seed));
  final observer = SimulatedObserver(vision, severity: severity);
  while (!exam.done) {
    observer.answer(exam);
  }
  return exam.result;
}
