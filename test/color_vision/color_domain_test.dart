import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/cct.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/plate_metrics.dart';

/// Láminas puntuables de 3 pruebas completas, por tipo.
final _byKind = () {
  final m = {for (final k in PlateKind.values) k: <Plate>[]};
  for (var s = 0; s < 3; s++) {
    final exam = ColorExam(math.Random(s));
    m[PlateKind.demo]!.add(Plate.generate(exam.demo));
    for (final spec in exam.scored) {
      m[spec.kind]!.add(Plate.generate(spec));
    }
  }
  return m;
}();

const _dichromats = [Vision.protan, Vision.deutan];

double _max(Iterable<double> v) => v.reduce(math.max);
double _min(Iterable<double> v) => v.reduce(math.min);

void _report(String name, Iterable<double> values) {
  // ignore: avoid_print
  print(
    '$name: min ${_min(values).toStringAsFixed(3)}  '
    'max ${_max(values).toStringAsFixed(3)}',
  );
}

Iterable<(int, int, double, double, double)> _raw(Plate p) =>
    p.dots.map((d) => (d.argb, d.mask, d.x, d.y, d.r));

PlateSummary _summaryOf(List<PlateSpec> specs, int? Function(PlateSpec) a) {
  final exam = _ExamDriver(specs);
  return exam.run(a);
}

/// Recorre un ColorExam real respondiendo con [answer].
class _ExamDriver {
  _ExamDriver(this.specs);
  final List<PlateSpec> specs;
  PlateSummary run(int? Function(PlateSpec) answer) {
    final exam = ColorExam(math.Random(7));
    while (!exam.done) {
      exam.answer(answer(exam.current));
    }
    return exam.summary;
  }
}

/// Observador ideal del CCT: acierta por encima de su umbral en cada eje y
/// adivina (1 de 4) por debajo.
CctResult _observe(int seed, Map<ConfusionAxis, int> thresholds) {
  final random = math.Random(seed + 1000);
  final test = CctTest(math.Random(seed));
  var guard = 0;
  while (!test.done) {
    final t = test.current;
    final sees = t.level >= thresholds[t.axis]!;
    final gap = sees
        ? t.gap
        : CctGap.values[random.nextInt(CctGap.values.length)];
    test.answer(gap);
    expect(++guard, lessThan(400));
  }
  return test.result;
}

void main() {
  group('color_math', () {
    test('xy ↔ u′v′ y puntos copuntuales de Regan 1994', () {
      final cases = {
        ConfusionAxis.protan: (0.658, 0.501),
        ConfusionAxis.deutan: (-1.217, 0.783),
        ConfusionAxis.tritan: (0.257, 0.0),
      };
      for (final MapEntry(key: axis, value: (u, v)) in cases.entries) {
        expect(axis.copunctalUv.$1, closeTo(u, 0.001));
        expect(axis.copunctalUv.$2, closeTo(v, 0.001));
      }
      final white = linearToXyz((1, 1, 1));
      final (wx, wy) = xyzToXy(white);
      expect(wx, closeTo(0.3127, 0.001));
      expect(wy, closeTo(0.3290, 0.001));
      final (u, v) = xyzToUv(white);
      expect(uvDistance((u, v), backgroundUv), lessThan(0.001));
      expect(uvDistance(xyToUv((wx, wy)), (u, v)), lessThan(1e-9));
    });

    test('XYZ ↔ RGB lineal y (u′v′, Y) ida y vuelta', () {
      const c = (0.3, 0.5, 0.2);
      final back = xyzToLinear(linearToXyz(c));
      expect(back.$1, closeTo(c.$1, 1e-9));
      expect(back.$2, closeTo(c.$2, 1e-9));
      expect(back.$3, closeTo(c.$3, 1e-9));
      final xyz = linearToXyz(c);
      final again = uvYToXyz(xyzToUv(xyz), xyz.$2);
      expect(again.$1, closeTo(xyz.$1, 1e-9));
      expect(again.$3, closeTo(xyz.$3, 1e-9));
      final xyY = xyYToXyz(xyzToXy(xyz), xyz.$2);
      expect(xyY.$1, closeTo(xyz.$1, 1e-9));
    });

    test('color en la línea de confusión: distancia, luminancia y gama', () {
      for (final axis in ConfusionAxis.values) {
        for (final d in [0.0, 0.01, 0.05]) {
          final c = confusionColor(axis, d, 0.2)!;
          expect(luminance(c), closeTo(0.2, 1e-6));
          expect(uvDistance(linearToUv(c), backgroundUv), closeTo(d, 1e-6));
        }
        final max = maxDelta(axis);
        // ignore: avoid_print
        print('${axis.name}: máximo representable ${(max * 1e4).round()}');
        expect(max, greaterThan(0.06));
        for (final y in referenceLuminances) {
          expect(confusionColor(axis, max * 0.999, y), isNotNull);
        }
        expect(
          referenceLuminances.any(
            (y) => confusionColor(axis, max * 1.01, y) == null,
          ),
          isTrue,
        );
      }
    });

    test('ruido de luminancia: 6 niveles que cubren 2,2:1', () {
      expect(referenceLuminances, hasLength(6));
      expect(
        referenceLuminances.last / referenceLuminances.first,
        closeTo(2.2, 1e-9),
      );
    });

    test('las líneas de Viénot coinciden con las del CCT (< 1°)', () {
      for (final (axis, cone) in [
        (ConfusionAxis.protan, (1.0, 0.0, 0.0)),
        (ConfusionAxis.deutan, (0.0, 1.0, 0.0)),
        (ConfusionAxis.tritan, (0.0, 0.0, 1.0)),
      ]) {
        final (cu, cv) = linearToUv(lmsToRgb(cone));
        final (ru, rv) = axis.copunctalUv;
        final a = math.atan2(cv - backgroundUv.$2, cu - backgroundUv.$1);
        final b = math.atan2(rv - backgroundUv.$2, ru - backgroundUv.$1);
        expect((a - b).abs() * 180 / math.pi, lessThan(1), reason: '$axis');
      }
    });

    test('simulación: conserva neutros y colapsa su línea de confusión', () {
      for (final v in Vision.values) {
        final (r, g, b) = simulate((0.5, 0.5, 0.5), v);
        for (final c in [r, g, b]) {
          expect(c, closeTo(0.5, 0.01), reason: '$v');
        }
      }
      for (final (v, axis) in [
        (Vision.protan, ConfusionAxis.protan),
        (Vision.deutan, ConfusionAxis.deutan),
        (Vision.tritan, ConfusionAxis.tritan),
      ]) {
        final near = linearToUv(simulate(confusionColor(axis, 0, 0.2)!, v));
        final far = linearToUv(simulate(confusionColor(axis, 0.05, 0.2)!, v));
        expect(uvDistance(near, far), lessThan(0.001), reason: '$v');
        // Los otros ejes sí se ven.
        for (final other in ConfusionAxis.values.where((a) => a != axis)) {
          final o = linearToUv(simulate(confusionColor(other, 0.05, 0.2)!, v));
          expect(uvDistance(near, o), greaterThan(0.01), reason: '$v $other');
        }
      }
    });

    test('tritán (Brettel): idempotente y continuo en el neutro', () {
      for (final c in [(0.6, 0.2, 0.3), (0.1, 0.4, 0.8), (0.3, 0.3, 0.3)]) {
        final once = simulate(c, Vision.tritan);
        final twice = simulate(once, Vision.tritan);
        expect(twice.$1, closeTo(once.$1, 1e-9));
        expect(twice.$2, closeTo(once.$2, 1e-9));
        expect(twice.$3, closeTo(once.$3, 1e-9));
      }
      final a = simulate((0.5001, 0.5, 0.5), Vision.tritan);
      final b = simulate((0.4999, 0.5, 0.5), Vision.tritan);
      expect((a.$3 - b.$3).abs(), lessThan(0.001));
    });
  });

  group('láminas: generador', () {
    test('la misma semilla da la misma lámina y otra semilla no', () {
      PlateSpec spec(int seed) =>
          PlateSpec.vanishing(seed: seed, number: 3, delta: 0.06);
      expect(_raw(Plate.generate(spec(8))), _raw(Plate.generate(spec(8))));
      expect(
        _raw(Plate.generate(spec(8))),
        isNot(_raw(Plate.generate(spec(9)))),
      );
    });

    test('puntos dentro del disco, de varios tamaños y sin solape', () {
      for (final p in [
        _byKind[PlateKind.vanishing]!.first,
        _byKind[PlateKind.classification]!.first,
      ]) {
        expect(p.dots.map((d) => d.r).toSet().length, 5);
        expect(p.dots.length, greaterThan(400));
        for (final (i, a) in p.dots.indexed) {
          expect(
            math.sqrt(a.x * a.x + a.y * a.y) + a.r,
            lessThanOrEqualTo(1 + 1e-9),
          );
          for (final b in p.dots.skip(i + 1)) {
            final d = math.sqrt(
              math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2),
            );
            expect(d, greaterThanOrEqualTo(a.r + b.r + dotGap - 1e-9));
          }
        }
      }
    });

    test('la posición y el tamaño no dependen de la figura', () {
      List<(double, double, double)> places(int n) => [
        for (final d in Plate.generate(
          PlateSpec.vanishing(seed: 4, number: n, delta: 0.03),
        ).dots)
          (d.x, d.y, d.r),
      ];
      expect(places(1), places(8));
    });

    test('figuras con suficientes puntos y cifras en su lado', () {
      for (final MapEntry(key: kind, value: plates) in _byKind.entries) {
        for (final p in plates) {
          final n = p.dots.where((d) => d.mask & firstFigure != 0).length;
          expect(
            n,
            inInclusiveRange(40, p.dots.length * 2 ~/ 3),
            reason: '$kind',
          );
        }
      }
      for (final p in _byKind[PlateKind.classification]!) {
        for (final (fig, left) in [
          (firstFigure, p.spec.protanLeft),
          (secondFigure, !p.spec.protanLeft),
        ]) {
          final dots = p.dots.where((d) => d.mask == fig);
          expect(dots.length, greaterThan(40));
          expect(dots.every((d) => left ? d.x < 0 : d.x > 0), isTrue);
        }
      }
    });

    test('todos los colores caben en sRGB sin recorte', () {
      for (final plates in _byKind.values) {
        final spec = plates.first.spec;
        final masks = plates.first.dots.map((d) => d.mask).toSet();
        for (final mask in masks) {
          for (var level = 0; level < noiseLevels; level++) {
            for (final jitter in [-1.0, 0.0, 1.0]) {
              for (final alt in [false, true]) {
                expect(
                  inGamut(spec.colorOf(mask, level, jitter, alt), 1e-6),
                  isTrue,
                  reason: '${spec.kind} $mask $level',
                );
              }
            }
          }
        }
      }
    });

    // En visión normal la figura no se delata por luminancia. Para un
    // dicrómata, Viénot cambia la luminancia de los rojos (el protán los ve
    // más oscuros); solo se exige en las figuras que ese tipo debe perder.
    test('la luminancia no delata la figura', () {
      for (final plates in _byKind.values) {
        for (final p in plates) {
          // Demostración: por luminancia a propósito. Clasificación: Y
          // corregida para el tipo que pierde cada cifra (la visión normal
          // debe leer ambas).
          if (p.spec.kind == PlateKind.demo ||
              p.spec.kind == PlateKind.classification) {
            continue;
          }
          for (final mask in [firstFigure, secondFigure]) {
            if (!p.dots.any((d) => d.mask == mask)) continue;
            expect(
              luminanceAccuracy(p, Vision.normal, mask),
              lessThan(0.65),
              reason: '${p.spec.kind} $mask',
            );
          }
        }
      }
      for (final p in _byKind[PlateKind.vanishing]!) {
        for (final v in _dichromats) {
          expect(luminanceAccuracy(p, v), lessThan(0.65), reason: '$v');
        }
      }
      // A igual Y del CIE, el protán ve más oscura la cifra rojiza que pierde
      // (pérdida de luminancia protán). Como en el CCT, la tapa el ruido:
      // el desplazamiento medio es menor que un escalón de ruido.
      for (final p in _byKind[PlateKind.classification]!) {
        for (final (v, mask) in [
          (Vision.protan, firstFigure),
          (Vision.deutan, secondFigure),
        ]) {
          final f = labs(p, mask, v), b = labs(p, 0, v);
          double meanL(List<Vec3> c) =>
              c.map((x) => x.$1).reduce((a, y) => a + y) / c.length;
          final lightness = b.map((x) => x.$1);
          final step = (_max(lightness) - _min(lightness)) / (noiseLevels - 1);
          expect((meanL(f) - meanL(b)).abs(), lessThan(step), reason: '$v');
          expect(luminanceAccuracy(p, v, mask), lessThan(0.72), reason: '$v');
        }
      }
    });
  });

  group('láminas: simulación de dicrómatas', () {
    test('demostración: la lee todo el mundo por luminancia', () {
      for (final p in _byKind[PlateKind.demo]!) {
        for (final v in Vision.values) {
          expect(luminanceAccuracy(p, v), greaterThan(0.99));
          expect(separation(p, v), greaterThan(12));
        }
      }
    });

    test('desaparición: visible normal, casi nula para protán y deután', () {
      final plates = _byKind[PlateKind.vanishing]!;
      for (final p in plates) {
        final normal = uvContrast(p, Vision.normal);
        expect(normal, closeTo(p.spec.delta, 0.002));
        expect(colorAccuracy(p, Vision.normal), greaterThan(0.99));
        for (final v in _dichromats) {
          // Residuo inevitable de la bisectriz: ≈ sen 8° · Δ = 0,14 Δ,
          // enmascarado por el vaivén tritán.
          expect(uvContrast(p, v) / normal, lessThan(0.18), reason: '$v');
          expect(chromaticSalience(p, v), lessThan(1.0), reason: '$v');
          expect(colorAccuracy(p, v), lessThan(0.75), reason: '$v');
        }
        expect(uvContrast(p, Vision.tritan) / normal, greaterThan(0.9));
      }
      for (final v in Vision.values) {
        _report('desaparición ${v.name} Δu′v′', [
          for (final p in plates) uvContrast(p, v),
        ]);
      }
    });

    test('tritán: desaparece solo con la simulación tritán', () {
      for (final p in _byKind[PlateKind.tritan]!) {
        final normal = uvContrast(p, Vision.normal);
        expect(normal, closeTo(p.spec.delta, 0.002));
        expect(uvContrast(p, Vision.tritan) / normal, lessThan(0.03));
        expect(colorAccuracy(p, Vision.tritan), lessThan(0.95));
        for (final v in _dichromats) {
          expect(uvContrast(p, v) / normal, greaterThan(0.85), reason: '$v');
          expect(colorAccuracy(p, v), greaterThan(0.99), reason: '$v');
        }
      }
    });

    test('clasificación: cada cifra la pierde solo su tipo', () {
      for (final p in _byKind[PlateKind.classification]!) {
        for (final (fig, loses, keeps) in [
          (firstFigure, Vision.protan, Vision.deutan),
          (secondFigure, Vision.deutan, Vision.protan),
        ]) {
          final normal = uvContrast(p, Vision.normal, fig);
          expect(normal, closeTo(classificationDelta, 0.002));
          expect(uvContrast(p, loses, fig) / normal, lessThan(0.02));
          expect(colorAccuracy(p, loses, fig), lessThan(0.9));
          expect(uvContrast(p, keeps, fig) / normal, greaterThan(0.25));
          expect(chromaticSalience(p, keeps, fig), greaterThan(5));
          expect(colorAccuracy(p, keeps, fig), greaterThan(0.99));
        }
      }
    });

    test('transformación: la normal lee A y el rojo-verde lee B', () {
      for (final p in _byKind[PlateKind.transformation]!) {
        // Solo A (1) y solo B (2) contra el fondo (0).
        expect(
          separation(p, Vision.normal, 1),
          greaterThan(2 * separation(p, Vision.normal, 2)),
        );
        expect(
          chromaticSalience(p, Vision.normal, 1),
          greaterThan(2 * chromaticSalience(p, Vision.normal, 2)),
        );
        for (final v in _dichromats) {
          expect(
            uvContrast(p, v, 1) / uvContrast(p, Vision.normal, 1),
            lessThan(0.2),
            reason: '$v',
          );
          expect(
            chromaticSalience(p, v, 2),
            greaterThan(2 * chromaticSalience(p, v, 1)),
            reason: '$v',
          );
          expect(colorAccuracy(p, v, 2), greaterThan(0.99));
        }
        expect(
          uvContrast(p, Vision.tritan, 2) / uvContrast(p, Vision.normal, 2),
          lessThan(0.15),
        );
      }
    });

    test('dígito oculto (aproximación): camuflado en normal, claro en '
        'dicrómata', () {
      for (final p in _byKind[PlateKind.hidden]!) {
        expect(chromaticSalience(p, Vision.normal), lessThan(0.8));
        for (final v in _dichromats) {
          expect(chromaticSalience(p, v), greaterThan(2.5), reason: '$v');
          expect(colorAccuracy(p, v), greaterThan(0.99));
        }
      }
    });
  });

  group('láminas: prueba', () {
    test('18 puntuables: 4 + 6 + 2 + 2 + 4, clasificación al final', () {
      final exam = ColorExam(math.Random(3));
      final kinds = exam.scored.map((s) => s.kind).toList();
      expect(kinds, hasLength(ColorProtocol.scoredPlates));
      expect(ColorProtocol.scoredPlates, 18);
      expect(ColorProtocol.redGreenPlates, 16);
      int count(PlateKind k) => kinds.where((x) => x == k).length;
      expect(count(PlateKind.transformation), 4);
      expect(count(PlateKind.vanishing), 6);
      expect(count(PlateKind.hidden), 2);
      expect(count(PlateKind.tritan), 2);
      expect(count(PlateKind.classification), 4);
      expect(
        kinds.skip(14).every((k) => k == PlateKind.classification),
        isTrue,
      );
      expect(exam.demo.kind, PlateKind.demo);
      expect(exam.demo.slots, 2);
    });

    test('números de 1 y 2 cifras, dos niveles y lados equilibrados', () {
      for (var s = 0; s < 10; s++) {
        final scored = ColorExam(math.Random(s)).scored;
        final vanishing = scored.where((p) => p.kind == PlateKind.vanishing);
        expect(vanishing.where((p) => p.slots == 1).length, 3);
        expect(vanishing.where((p) => p.slots == 2).length, 3);
        expect(
          vanishing.where((p) => p.delta == strongVanishingDelta).length,
          3,
        );
        expect(vanishing.where((p) => p.delta == weakVanishingDelta).length, 3);
        final cls = scored.where((p) => p.kind == PlateKind.classification);
        expect(cls.where((p) => p.protanLeft).length, 2);
        for (final p in cls) {
          expect(p.slots, 2);
          expect(p.number ~/ 10, isNot(p.number % 10));
          expect(p.number % 10, isNot(0));
        }
        for (final p in scored.where(
          (p) => p.kind == PlateKind.transformation,
        )) {
          expect(p.altNumber, isNot(p.number));
          expect(p.altNumber! < 10, p.number < 10);
        }
        expect(
          scored
              .where((p) => p.kind == PlateKind.tritan)
              .map((p) => p.slots)
              .toSet(),
          {1, 2},
        );
      }
    });

    test('orden aleatorio, reproducible con el mismo Random', () {
      List<int> numbers(int s) => [
        for (final p in ColorExam(math.Random(s)).scored) p.number,
      ];
      expect(numbers(5), numbers(5));
      expect(numbers(5), isNot(numbers(6)));
    });

    test('visión normal: 16 de 16 y 2 de 2 tritán', () {
      final s = _summaryOf(const [], (p) => p.normalAnswer);
      expect(s.redGreenCorrect, 16);
      expect(s.redGreenTotal, 16);
      expect(s.scores[ColorPlateGroup.tritan], (correct: 2, total: 2));
      expect(s.redGreenVerdict, ColorOutcome.normal);
      expect(s.tritanSignal, isFalse);
      expect(s.reads.every((r) => r == ClassificationRead.both), isTrue);
    });

    test('dicrómata rojo-verde típico: suspende el cribado', () {
      // Lee B en la transformación, nada en la desaparición, la cifra oculta
      // y solo la cifra que conserva en la clasificación (protán).
      final s = _summaryOf(
        const [],
        (p) => switch (p.kind) {
          PlateKind.transformation => p.altNumber,
          PlateKind.vanishing => null,
          PlateKind.hidden => p.number,
          PlateKind.classification => p.deutanLostDigit,
          _ => p.normalAnswer,
        },
      );
      expect(s.redGreenCorrect, 0);
      expect(s.redGreenVerdict, ColorOutcome.redGreenSuspect);
      expect(classify(s.reads), ColorType.protan);
      expect(s.singleReads, 4);
    });

    test('cortes 13 normal / 11–12 repetir / 10 sospecha', () {
      for (final (wrong, verdict) in [
        (0, ColorOutcome.normal),
        (3, ColorOutcome.normal),
        (4, ColorOutcome.repeat),
        (5, ColorOutcome.repeat),
        (6, ColorOutcome.redGreenSuspect),
      ]) {
        var left = wrong;
        final s = _summaryOf(const [], (p) {
          if (p.kind.redGreen && left > 0) {
            left--;
            return 99;
          }
          return p.normalAnswer;
        });
        expect(s.redGreenCorrect, 16 - wrong);
        expect(s.redGreenVerdict, verdict, reason: '$wrong fallos');
      }
    });

    test('sin respuesta a tiempo: fallo, también en el dígito oculto', () {
      final exam = ColorExam(math.Random(2));
      while (!exam.done) {
        exam.current.kind == PlateKind.hidden
            ? exam.timeout()
            : exam.answer(exam.current.normalAnswer);
      }
      expect(exam.summary.timeouts, 2);
      expect(exam.summary.scores[ColorPlateGroup.hidden]!.correct, 0);
      const hidden = PlateSpec.hidden(seed: 1, number: 4);
      expect(ColorExam.isCorrect(hidden, null, false), isTrue);
      expect(ColorExam.isCorrect(hidden, 4, false), isFalse);
      expect(ColorExam.isCorrect(hidden, null, true), isFalse);
    });

    test('lectura de la clasificación', () {
      // 26 con la protán a la izquierda: el protán pierde el 2 y lee 6.
      const left = PlateSpec.classification(
        seed: 0,
        number: 26,
        protanLeft: true,
      );
      const right = PlateSpec.classification(
        seed: 0,
        number: 26,
        protanLeft: false,
      );
      for (final (spec, response, read) in [
        (left, 26, ClassificationRead.both),
        (left, 6, ClassificationRead.protanOnly),
        (left, 2, ClassificationRead.deutanOnly),
        (left, null, ClassificationRead.none),
        (left, 86, ClassificationRead.protanOnly),
        (left, 27, ClassificationRead.deutanOnly),
        (left, 62, ClassificationRead.none),
        (right, 2, ClassificationRead.protanOnly),
        (right, 6, ClassificationRead.deutanOnly),
        (right, 26, ClassificationRead.both),
      ]) {
        expect(readClassification(spec, response), read, reason: '$response');
      }
    });

    test('regla de clasificación por láminas', () {
      const p = ClassificationRead.protanOnly;
      const d = ClassificationRead.deutanOnly;
      const b = ClassificationRead.both;
      const n = ClassificationRead.none;
      for (final (reads, type) in [
        ([p, p, b, b], ColorType.protan),
        ([d, d, d, n], ColorType.deutan),
        ([p, b, b, b], ColorType.undetermined),
        ([p, p, d, b], ColorType.undetermined),
        ([b, b, b, b], ColorType.undetermined),
      ]) {
        expect(classify(reads), type, reason: '$reads');
      }
    });

    test(
      'reemplazar cambia el número y la semilla, no el tipo ni el nivel',
      () {
        final exam = ColorExam(math.Random(9));
        while (!exam.done) {
          final old = exam.current;
          exam.replaceCurrent();
          final now = exam.current;
          expect(now.kind, old.kind);
          expect(now.delta, old.delta);
          expect(now.slots, old.slots);
          expect(now.protanLeft, old.protanLeft);
          expect(now.number, isNot(old.number));
          expect(now.seed, isNot(old.seed));
          exam.answer(null);
        }
        final demo = exam.demo;
        exam.replaceDemo();
        expect(exam.demo.number, isNot(demo.number));
      },
    );
  });

  group('prueba adaptativa (CCT)', () {
    test('tamaño: C de 4,3° a 40 cm ≈ 30 mm, convertida con el dpi', () {
      expect(cctOuterMm, closeTo(30.03, 0.05));
      expect(
        cctFieldDiameterPx(254),
        closeTo(cctOuterMm * cctFieldScale * 10, 1e-9),
      );
      expect(cctInnerRadius / cctOuterRadius, closeTo(2.2 / 4.3, 1e-9));
      expect(
        2 * cctGapHalfWidth / (2 * cctOuterRadius),
        closeTo(1 / 4.3, 1e-9),
      );
    });

    test('la abertura apunta hacia su orientación', () {
      const mid = (cctOuterRadius + cctInnerRadius) / 2;
      for (final (gap, x, y) in [
        (CctGap.up, 0.0, -mid),
        (CctGap.right, mid, 0.0),
        (CctGap.down, 0.0, mid),
        (CctGap.left, -mid, 0.0),
      ]) {
        expect(cctContains(gap, x, y), isFalse, reason: '$gap');
        expect(cctContains(gap, -x, -y), isTrue, reason: '$gap');
        expect(cctContains(gap, y, x), isTrue, reason: '$gap');
      }
      expect(cctContains(CctGap.up, 0, 0), isFalse);
      expect(cctContains(CctGap.up, 0.99, 0), isFalse);
    });

    test('la C se distingue solo por cromaticidad, sobre su eje', () {
      for (final axis in ConfusionAxis.values) {
        final dots = cctDots(seed: 3, axis: axis, level: 600, gap: CctGap.left);
        Uv mean(bool inC, Vision v) {
          var (u, w, n) = (0.0, 0.0, 0);
          for (final d in dots.where((d) => d.inC == inC)) {
            final (du, dv) = linearToUv(simulate(argbToLinear(d.argb), v));
            u += du;
            w += dv;
            n++;
          }
          return (u / n, w / n);
        }

        final v = Vision.values[axis.index + 1];
        expect(
          uvDistance(mean(true, Vision.normal), mean(false, Vision.normal)),
          closeTo(0.06, 0.003),
        );
        expect(uvDistance(mean(true, v), mean(false, v)), lessThan(0.002));
        expect(dots.where((d) => d.inC).length, greaterThan(60));
      }
    });

    test('empieza en 600 (o el tope) y respeta el tope de la gama', () {
      final s = CctStaircase(ConfusionAxis.protan);
      expect(s.level, 600);
      expect(CctStaircase(ConfusionAxis.tritan, ceiling: 400).level, 400);
      for (var i = 0; i < 10; i++) {
        s.record(false);
      }
      expect(s.level, lessThanOrEqualTo(s.ceiling));
    });

    test(
      'pasos logarítmicos: baja deprisa, luego sube 3 veces lo que baja',
      () {
        final s = CctStaircase(ConfusionAxis.deutan, ceiling: 1000);
        s.record(true);
        expect(s.level, (600 / math.pow(10, 0.15)).round());
        final before = s.level;
        s.record(false); // primera inversión
        expect(s.level, closeTo(before * math.pow(10, 0.15), 1));
        final top = s.level;
        s.record(true);
        expect(s.level, closeTo(top / math.pow(10, 0.05), 1));
        expect(s.reversalLevels, hasLength(2));
      },
    );

    test(
      'observador ideal: converge a su umbral y termina por inversiones',
      () {
        for (var seed = 0; seed < 12; seed++) {
          final truth = {
            ConfusionAxis.protan: 40 + seed * 5,
            ConfusionAxis.deutan: 250,
            ConfusionAxis.tritan: 90,
          };
          final r = _observe(seed, truth);
          for (final axis in ConfusionAxis.values) {
            expect(
              r.of(axis) / truth[axis]!,
              inInclusiveRange(0.7, 1.45),
              reason: 'semilla $seed ${axis.name}',
            );
          }
          expect(r.ceilingHit, isEmpty);
        }
      },
    );

    test('dicrómata: su eje termina en el tope', () {
      final r = _observe(4, {
        ConfusionAxis.protan: 5000,
        ConfusionAxis.deutan: 60,
        ConfusionAxis.tritan: 80,
      });
      expect(r.ceilingHit, {ConfusionAxis.protan});
      expect(r.protan, CctProtocol.ceilingOf(ConfusionAxis.protan));
      expect(r.type, ColorType.protan);
      expect(r.severity, ColorSeverity.strong);
    });

    test('respondedor al azar: los 3 ejes terminan en el tope', () {
      for (var seed = 0; seed < 20; seed++) {
        final random = math.Random(seed + 50);
        final test = CctTest(math.Random(seed));
        while (!test.done) {
          test.answer(CctGap.values[random.nextInt(4)]);
        }
        final r = test.result;
        for (final axis in ConfusionAxis.values) {
          expect(
            r.of(axis),
            greaterThanOrEqualTo(CctProtocol.ceilingOf(axis) * 0.7),
            reason: 'semilla $seed ${axis.name}',
          );
        }
        expect(r.ceilingHit.length, greaterThanOrEqualTo(2), reason: '$seed');
      }
    });

    test('controles: ~10 %, nunca seguidos, al máximo del mejor eje y sin '
        'puntuar', () {
      var controls = 0, total = 0;
      for (var seed = 0; seed < 10; seed++) {
        final test = CctTest(math.Random(seed));
        var lastControl = true;
        while (!test.done) {
          final t = test.current;
          if (t.control) {
            expect(lastControl, isFalse);
            final s = test.staircases[t.axis]!;
            expect(t.level, s.ceiling);
            final levels = {
              for (final x in test.staircases.values) x.axis: x.trials,
            };
            // Fallar el control no mueve ninguna escalera.
            test.answer(null);
            expect({
              for (final x in test.staircases.values) x.axis: x.trials,
            }, levels);
            controls++;
          } else {
            test.answer(t.level >= 80 ? t.gap : null);
          }
          lastControl = t.control;
          total++;
        }
        expect(test.controlsFailed, test.controls);
      }
      expect(controls / total, inInclusiveRange(0.05, 0.15));
    });

    test('duración: un observador normal termina en ≤ 110 ensayos', () {
      for (var seed = 0; seed < 10; seed++) {
        final test = CctTest(math.Random(seed));
        final random = math.Random(seed);
        while (!test.done) {
          final t = test.current;
          test.answer(t.level >= 60 ? t.gap : CctGap.values[random.nextInt(4)]);
        }
        // A ~2 s por ensayo, ≤ 3,7 min; con las láminas, ≤ 6 min.
        expect(test.records.length, lessThanOrEqualTo(110));
      }
    });

    test('clasificación por umbrales (casos a mano)', () {
      for (final (p, d, t, top, type, severity, tritan) in [
        (60, 70, 90, <ConfusionAxis>{}, null, null, false),
        (99, 99, 149, <ConfusionAxis>{}, null, null, false),
        (99, 99, 150, <ConfusionAxis>{}, null, null, true),
        (
          100,
          40,
          80,
          <ConfusionAxis>{},
          ColorType.protan,
          ColorSeverity.mild,
          false,
        ),
        (
          150,
          90,
          80,
          <ConfusionAxis>{},
          ColorType.undetermined,
          ColorSeverity.mild,
          false,
        ),
        (
          80,
          320,
          80,
          <ConfusionAxis>{},
          ColorType.deutan,
          ColorSeverity.moderate,
          false,
        ),
        (
          500,
          300,
          80,
          <ConfusionAxis>{},
          ColorType.undetermined,
          ColorSeverity.strong,
          false,
        ),
        (
          1100,
          200,
          80,
          {ConfusionAxis.protan},
          ColorType.protan,
          ColorSeverity.strong,
          false,
        ),
        (
          200,
          90,
          80,
          <ConfusionAxis>{},
          ColorType.protan,
          ColorSeverity.mild,
          false,
        ),
        (
          201,
          90,
          80,
          <ConfusionAxis>{},
          ColorType.protan,
          ColorSeverity.moderate,
          false,
        ),
        (60, 70, 151, <ConfusionAxis>{}, null, null, true),
      ]) {
        final r = CctResult(protan: p, deutan: d, tritan: t, ceilingHit: top);
        expect(r.type, type, reason: '$p/$d/$t');
        expect(r.severity, severity, reason: '$p/$d/$t');
        expect(r.tritanAbove, tritan, reason: '$p/$d/$t');
      }
    });
  });

  group('resultado del bloque de color', () {
    PlateSummary plates({
      int rgWrong = 0,
      int tritanWrong = 0,
      List<ClassificationRead>? reads,
    }) {
      final scores = <ColorPlateGroup, PlateScore>{
        ColorPlateGroup.transformation: (correct: 4, total: 4),
        ColorPlateGroup.vanishing: (correct: 6 - rgWrong.clamp(0, 6), total: 6),
        ColorPlateGroup.hidden: (correct: 2, total: 2),
        ColorPlateGroup.tritan: (correct: 2 - tritanWrong, total: 2),
        ColorPlateGroup.classification: (
          correct: 4 - (rgWrong - 6).clamp(0, 4),
          total: 4,
        ),
      };
      return PlateSummary(
        scores: scores,
        timeouts: 0,
        reads: reads ?? List.filled(4, ClassificationRead.both),
      );
    }

    const normalCct = CctResult(protan: 50, deutan: 60, tritan: 80);
    const p = ClassificationRead.protanOnly;
    const b = ClassificationRead.both;

    test('casos a mano', () {
      for (final (name, summary, cct, outcome, type, severity) in [
        ('todo normal', plates(), normalCct, ColorOutcome.normal, null, null),
        (
          'protán fuerte',
          plates(rgWrong: 10, reads: [p, p, p, b]),
          const CctResult(
            protan: 1100,
            deutan: 300,
            tritan: 90,
            ceilingHit: {ConfusionAxis.protan},
          ),
          ColorOutcome.redGreenSuspect,
          ColorType.protan,
          ColorSeverity.strong,
        ),
        (
          'CCT moderado basta aunque las láminas pasen',
          plates(),
          const CctResult(protan: 80, deutan: 260, tritan: 90),
          ColorOutcome.redGreenSuspect,
          ColorType.deutan,
          ColorSeverity.moderate,
        ),
        (
          'CCT leve y láminas normales: repetir',
          plates(),
          const CctResult(protan: 130, deutan: 60, tritan: 90),
          ColorOutcome.repeat,
          null,
          null,
        ),
        (
          'CCT leve y láminas suspendidas: sospecha leve',
          plates(rgWrong: 7),
          const CctResult(protan: 130, deutan: 110, tritan: 90),
          ColorOutcome.redGreenSuspect,
          ColorType.undetermined,
          ColorSeverity.mild,
        ),
        (
          'tipo por láminas si el CCT no lo da',
          plates(rgWrong: 8, reads: [p, p, b, b]),
          const CctResult(protan: 150, deutan: 120, tritan: 90),
          ColorOutcome.redGreenSuspect,
          ColorType.protan,
          ColorSeverity.mild,
        ),
        (
          'láminas suspendidas y CCT normal: repetir',
          plates(rgWrong: 8),
          normalCct,
          ColorOutcome.repeat,
          null,
          null,
        ),
        (
          'láminas intermedias: repetir',
          plates(rgWrong: 4),
          normalCct,
          ColorOutcome.repeat,
          null,
          null,
        ),
        (
          'tritán por CCT',
          plates(tritanWrong: 2),
          const CctResult(protan: 60, deutan: 70, tritan: 300),
          ColorOutcome.tritanSuspect,
          null,
          null,
        ),
        (
          'láminas tritán falladas y CCT normal: repetir',
          plates(tritanWrong: 2),
          normalCct,
          ColorOutcome.repeat,
          null,
          null,
        ),
        (
          '2 controles fallados: repetir',
          plates(),
          const CctResult(
            protan: 50,
            deutan: 60,
            tritan: 80,
            controls: 6,
            controlsFailed: 2,
          ),
          ColorOutcome.repeat,
          null,
          null,
        ),
        (
          'sin CCT: láminas suspendidas, gravedad por lecturas sueltas',
          plates(rgWrong: 10, reads: [p, p, b, b]),
          null,
          ColorOutcome.redGreenSuspect,
          ColorType.protan,
          ColorSeverity.strong,
        ),
      ]) {
        final r = colorResultOf(summary, cct);
        expect(r.outcome, outcome, reason: name);
        expect(r.type, type, reason: name);
        expect(r.severity, severity, reason: name);
      }
    });

    test('guarda aciertos por tipo, umbrales y controles', () {
      final r = colorResultOf(
        plates(),
        const CctResult(
          protan: 50,
          deutan: 60,
          tritan: 80,
          controls: 7,
          controlsFailed: 1,
        ),
      );
      expect(r.correct, 16);
      expect(r.total, 16);
      expect(r.plateScores[ColorPlateGroup.tritan], (correct: 2, total: 2));
      expect(r.cct!.tritan, 80);
      expect(r.cctControls, 7);
      expect(r.cctControlsFailed, 1);
      expect(r.cctType, isNull);
    });

    test('sesiones v4 sin resultado guardado: corte 17/13 de 21', () {
      expect(const ColorResult(correct: 17).outcome, ColorOutcome.normal);
      expect(const ColorResult(correct: 14).outcome, ColorOutcome.repeat);
      expect(
        const ColorResult(correct: 13).outcome,
        ColorOutcome.redGreenSuspect,
      );
      expect(
        const ColorResult(
          correct: 2,
          total: 16,
          outcome: ColorOutcome.normal,
        ).outcome,
        ColorOutcome.normal,
      );
    });
  });
}
