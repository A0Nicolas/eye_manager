import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/cct.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/plate_metrics.dart';

/// Láminas de 3 catálogos completos (con sus prácticas), por tipo.
final _byKind = () {
  final m = {for (final k in PlateKind.values) k: <Plate>[]};
  for (var s = 0; s < 3; s++) {
    final exam = ColorExam(math.Random(s));
    m[PlateKind.demo]!.add(Plate.generate(exam.demo));
    m[PlateKind.ladderDemo]!.add(Plate.generate(exam.ladderDemo));
    for (final spec in exam.items) {
      m[spec.kind]!.add(Plate.generate(spec));
    }
  }
  return m;
}();

const _dichromats = [Vision.protan, Vision.deutan];

/// Láminas con figuras en cuadrantes.
Iterable<Plate> get _ladderPlates => [
  ..._byKind[PlateKind.redGreenLadder]!,
  ..._byKind[PlateKind.tritanLadder]!,
  ..._byKind[PlateKind.ladderDemo]!,
];

/// Bit de máscara de la figura de [axis] en [p].
int _maskOf(Plate p, PlateAxis axis) =>
    1 << p.spec.figures.indexWhere((f) => f.axis == axis);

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

/// Lámina de escalera con una figura de [axis] por el lado [side] al nivel
/// [delta], y un control acromático.
Plate _ladderPlate(PlateAxis axis, int side, double delta, {int seed = 5}) =>
    Plate.generate(
      PlateSpec.ladder(
        kind: axis == PlateAxis.tritan
            ? PlateKind.tritanLadder
            : PlateKind.redGreenLadder,
        seed: seed,
        level: 1,
        delta: delta,
        figures: [
          PlateFigure(
            quadrant: 0,
            axis: axis,
            shape: FigureShape.circle,
            side: side,
          ),
          const PlateFigure(
            quadrant: 3,
            axis: PlateAxis.achromatic,
            shape: FigureShape.triangle,
          ),
        ],
      ),
    );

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
        _byKind[PlateKind.redGreenLadder]!.first,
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
      List<(double, double, double)> places(PlateSpec spec) => [
        for (final d in Plate.generate(spec).dots) (d.x, d.y, d.r),
      ];
      expect(
        places(PlateSpec.vanishing(seed: 4, number: 1, delta: 0.03)),
        places(PlateSpec.vanishing(seed: 4, number: 8, delta: 0.03)),
      );
      PlateSpec ladder(int q, FigureShape shape) => PlateSpec.ladder(
        kind: PlateKind.redGreenLadder,
        seed: 4,
        level: 2,
        delta: 0.03,
        figures: [
          PlateFigure(quadrant: q, axis: PlateAxis.protan, shape: shape),
        ],
      );
      expect(
        places(ladder(0, FigureShape.circle)),
        places(ladder(3, FigureShape.cross)),
      );
      expect(
        places(ladder(0, FigureShape.circle)),
        places(PlateSpec.blank(seed: 4)),
      );
    });

    test('cifras con suficientes puntos', () {
      for (final kind in [
        PlateKind.demo,
        PlateKind.vanishing,
        PlateKind.transformation,
      ]) {
        for (final p in _byKind[kind]!) {
          final n = p.dots.where((d) => d.mask & firstFigure != 0).length;
          expect(
            n,
            inInclusiveRange(40, p.dots.length * 2 ~/ 3),
            reason: '$kind',
          );
        }
      }
    });

    test('figuras: en su cuadrante, sin tocar los bordes, con 30 puntos o '
        'más', () {
      for (final p in _ladderPlates) {
        for (final (i, f) in p.spec.figures.indexed) {
          final dots = p.dots.where((d) => d.mask == 1 << i).toList();
          expect(dots.length, greaterThanOrEqualTo(30), reason: '${f.shape}');
          for (final d in dots) {
            expect(quadrantOf(d.x, d.y), f.quadrant);
            expect(d.x.abs(), greaterThan(0.05));
            expect(d.y.abs(), greaterThan(0.05));
          }
        }
        expect(
          p.spec.figures.map((f) => f.quadrant).toSet().length,
          p.spec.figures.length,
        );
      }
      for (final p in _byKind[PlateKind.blank]!) {
        expect(p.dots.every((d) => d.mask == 0), isTrue);
      }
      // Las 3 formas caben en cualquier cuadrante.
      for (final shape in FigureShape.values) {
        for (var q = 0; q < 4; q++) {
          final p = Plate.generate(
            PlateSpec.ladder(
              kind: PlateKind.redGreenLadder,
              seed: 9,
              level: 1,
              delta: 0.02,
              figures: [
                PlateFigure(quadrant: q, axis: PlateAxis.deutan, shape: shape),
              ],
            ),
          );
          final n = p.dots.where((d) => d.mask == firstFigure).length;
          expect(n, greaterThanOrEqualTo(30), reason: '$shape $q');
        }
      }
    });

    test('todos los colores caben en sRGB sin recorte', () {
      for (final plates in _byKind.values) {
        for (final plate in plates) {
          final spec = plate.spec;
          final masks = plate.dots.map((d) => d.mask).toSet();
          for (final mask in masks) {
            for (var level = 0; level < noiseLevels; level++) {
              for (final jitter in [-1.0, 0.0, 1.0]) {
                for (final alt in [false, true]) {
                  expect(
                    inGamut(spec.colorOf(mask, level, jitter, alt), 1e-6),
                    isTrue,
                    reason: '${spec.kind} ${spec.level} $mask $level',
                  );
                }
              }
            }
          }
        }
      }
    });

    // En visión normal la cifra no se delata por luminancia. En la escalera,
    // la luminancia se iguala para el dicrómata que debe perder cada figura
    // (como en KAMS): para él, la figura no se delata por brillo.
    test('la luminancia no delata la figura', () {
      for (final kind in [PlateKind.vanishing, PlateKind.transformation]) {
        for (final p in _byKind[kind]!) {
          for (final mask in [firstFigure, secondFigure]) {
            if (!p.dots.any((d) => d.mask == mask)) continue;
            expect(
              luminanceAccuracy(p, Vision.normal, mask),
              lessThan(0.65),
              reason: '$kind $mask',
            );
          }
        }
      }
      for (final p in _byKind[PlateKind.vanishing]!) {
        for (final v in _dichromats) {
          expect(luminanceAccuracy(p, v), lessThan(0.65), reason: '$v');
        }
      }
      final ladder = [
        ..._byKind[PlateKind.redGreenLadder]!,
        ..._byKind[PlateKind.tritanLadder]!,
      ];
      for (final p in ladder) {
        for (final (axis, v) in [
          (PlateAxis.protan, Vision.protan),
          (PlateAxis.deutan, Vision.deutan),
          (PlateAxis.tritan, Vision.tritan),
        ]) {
          if (!p.spec.figures.any((f) => f.axis == axis)) continue;
          final mask = _maskOf(p, axis);
          final f = labs(p, mask, v), b = labs(p, 0, v);
          double meanL(List<Vec3> c) =>
              c.map((x) => x.$1).reduce((a, y) => a + y) / c.length;
          final lightness = b.map((x) => x.$1);
          final step = (_max(lightness) - _min(lightness)) / (noiseLevels - 1);
          expect((meanL(f) - meanL(b)).abs(), lessThan(step / 2));
          expect(luminanceAccuracy(p, v, mask), lessThan(0.72));
        }
      }
      // La figura tritán apenas cambia Y: tampoco se delata en visión normal.
      for (final p in _byKind[PlateKind.tritanLadder]!) {
        expect(
          luminanceAccuracy(p, Vision.normal, _maskOf(p, PlateAxis.tritan)),
          lessThan(0.65),
        );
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

    test('escalera rojo-verde: cada figura la pierde solo su dicrómata', () {
      final other = <double>[];
      for (final p in _byKind[PlateKind.redGreenLadder]!) {
        for (final (axis, loses, keeps) in [
          (PlateAxis.protan, Vision.protan, Vision.deutan),
          (PlateAxis.deutan, Vision.deutan, Vision.protan),
        ]) {
          final mask = _maskOf(p, axis);
          final normal = uvContrast(p, Vision.normal, mask);
          expect(normal, closeTo(p.spec.delta, 0.002));
          expect(uvContrast(p, loses, mask) / normal, lessThan(0.05));
          // Figuras pequeñas (30–80 puntos): el mejor de 216 cortes acierta
          // algo por azar, así que el límite es más holgado que en las cifras.
          expect(colorAccuracy(p, loses, mask), lessThan(0.95));
          // El otro dicrómata conserva un residuo (≈ 8° entre las líneas
          // protán y deután): la ve solo en los niveles altos, como en el
          // HRR.
          final residual = uvContrast(p, keeps, mask) / normal;
          expect(residual, greaterThan(0.12), reason: '$keeps');
          other.add(residual);
          expect(
            uvContrast(p, Vision.tritan, mask) / normal,
            greaterThan(0.85),
          );
        }
      }
      _report('escalera RG, residuo para el otro tipo', other);
    });

    test('escalera tritán: la figura la pierde solo el tritán; el control '
        'lo ven todos', () {
      for (final p in _byKind[PlateKind.tritanLadder]!) {
        final mask = _maskOf(p, PlateAxis.tritan);
        final normal = uvContrast(p, Vision.normal, mask);
        expect(normal, closeTo(p.spec.delta, 0.002));
        expect(uvContrast(p, Vision.tritan, mask) / normal, lessThan(0.05));
        for (final v in _dichromats) {
          expect(uvContrast(p, v, mask) / normal, greaterThan(0.85));
          expect(colorAccuracy(p, v, mask), greaterThan(0.99));
        }
        final control = _maskOf(p, PlateAxis.achromatic);
        for (final v in Vision.values) {
          expect(luminanceAccuracy(p, v, control), greaterThan(0.99));
          expect(separation(p, v, control), greaterThan(12));
        }
      }
    });

    test('práctica: dos figuras acromáticas que ve todo el mundo', () {
      for (final p in _byKind[PlateKind.ladderDemo]!) {
        expect(p.spec.figures, hasLength(2));
        for (final mask in [firstFigure, secondFigure]) {
          for (final v in Vision.values) {
            expect(luminanceAccuracy(p, v, mask), greaterThan(0.99));
          }
        }
      }
    });
  });

  group('simulación de anómalos (Machado 2009)', () {
    test('matrices: cada fila suma 1 (conserva el blanco)', () {
      for (final v in [Vision.protan, Vision.deutan, Vision.tritan]) {
        for (var k = 0; k <= 10; k++) {
          final m = machadoMatrix(v, k);
          for (var r = 0; r < 3; r++) {
            expect(
              m[3 * r] + m[3 * r + 1] + m[3 * r + 2],
              closeTo(1, 2e-5),
              reason: '$v $k $r',
            );
          }
        }
      }
    });

    test('severidad 0 = normal; entre pasos se interpola', () {
      const c = (0.4, 0.2, 0.1);
      for (final v in Vision.values) {
        expect(simulateAnomalous(c, v, 0), c);
      }
      final a = simulateAnomalous(c, Vision.protan, 0.2);
      final b = simulateAnomalous(c, Vision.protan, 0.3);
      final mid = simulateAnomalous(c, Vision.protan, 0.25);
      expect(mid.$1, closeTo((a.$1 + b.$1) / 2, 1e-12));
      expect(mid.$2, closeTo((a.$2 + b.$2) / 2, 1e-12));
      expect(mid.$3, closeTo((a.$3 + b.$3) / 2, 1e-12));
    });

    test('el contraste de la figura de su eje baja con la severidad', () {
      for (final (axis, v) in [
        (PlateAxis.protan, Vision.protan),
        (PlateAxis.deutan, Vision.deutan),
        (PlateAxis.tritan, Vision.tritan),
      ]) {
        final p = _ladderPlate(axis, reddish, 0.045);
        final values = [
          for (var k = 0; k <= 10; k++)
            uvContrastWith(
              p,
              (c) => simulateAnomalous(c, v, k / 10),
              firstFigure,
            ),
        ];
        for (var k = 1; k <= 10; k++) {
          expect(values[k], lessThan(values[k - 1]), reason: '$v $k');
        }
        // ignore: avoid_print
        print(
          'Machado ${v.name} Δ0,045: '
          '${values.map((x) => x.toStringAsFixed(4)).join(' ')}',
        );
      }
    });
  });

  group('catálogo de láminas', () {
    final exam = ColorExam(math.Random(3));
    final items = exam.items;

    test('5 de cribado y 18 de escalera, con las prácticas aparte', () {
      expect(items, hasLength(ColorProtocol.totalPlates));
      expect(ColorProtocol.totalPlates, 23);
      final screening = items.take(ColorProtocol.screeningPlates);
      expect(screening.every((s) => !s.kind.quadrants), isTrue);
      expect(
        items
            .skip(ColorProtocol.screeningPlates)
            .every((s) => s.kind.quadrants),
        isTrue,
      );
      expect(exam.demo.kind, PlateKind.demo);
      expect(exam.ladderDemo.kind, PlateKind.ladderDemo);
      int count(PlateKind k) => items.where((s) => s.kind == k).length;
      expect(count(PlateKind.vanishing), 3);
      expect(count(PlateKind.transformation), 2);
      expect(count(PlateKind.redGreenLadder), 10);
      expect(count(PlateKind.tritanLadder), 6);
      expect(count(PlateKind.blank), 2);
      expect(ColorProtocol.scoredItems, 31);
    });

    test('cribado: desaparición con Δ 0,060, 0,060 y 0,030', () {
      final deltas = [
        for (final s in items)
          if (s.kind == PlateKind.vanishing) s.delta,
      ]..sort();
      expect(deltas, [0.030, 0.060, 0.060]);
      for (final s in items.where((s) => s.kind == PlateKind.transformation)) {
        expect(transformationPairs, contains((s.number, s.altNumber)));
      }
    });

    test('Δ reales: crecientes y recortados a la gama', () {
      expect(redGreenLadder, hasLength(5));
      expect(tritanLadder, hasLength(4));
      for (final (levels, nominal) in [
        (redGreenLadder, redGreenLadderNominal),
        (tritanLadder, tritanLadderNominal),
      ]) {
        for (var k = 0; k < levels.length; k++) {
          expect(levels[k].delta, lessThanOrEqualTo(nominal[k] + 1e-12));
          if (k > 0) expect(levels[k].delta, greaterThan(levels[k - 1].delta));
        }
      }
      // L1–L4 y T1–T4 caben enteros; L5 se recorta (lado rojizo, con la
      // luminancia igualada) y L4–L5 no caben por el lado verdoso.
      for (var k = 0; k < 4; k++) {
        expect(redGreenLadder[k].delta, redGreenLadderNominal[k]);
        expect(tritanLadder[k].delta, tritanLadderNominal[k]);
        expect(tritanLadder[k].alternates, isTrue);
      }
      expect(redGreenLadder[4].delta, closeTo(0.0819, 0.0005));
      expect(
        [for (final l in redGreenLadder) l.alternates],
        [true, true, true, false, false],
      );
      // ignore: avoid_print
      print(
        'Δ reales RG: ${redGreenLadder.map((l) => l.delta.toStringAsFixed(4))}'
        '  tritán: ${tritanLadder.map((l) => l.delta.toStringAsFixed(4))}',
      );
    });

    test('rojo-verde: 2 por nivel, protán y deután, lados alternos', () {
      final rg = items.where((s) => s.kind == PlateKind.redGreenLadder);
      for (var level = 1; level <= 5; level++) {
        final plates = rg.where((s) => s.level == level).toList();
        expect(plates, hasLength(2));
        for (final s in plates) {
          expect(s.delta, redGreenLadder[level - 1].delta);
          expect(
            {for (final f in s.figures) f.axis},
            {PlateAxis.protan, PlateAxis.deutan},
          );
          expect(s.occupied, hasLength(2));
        }
        final protanSides = {
          for (final s in plates)
            s.figures.firstWhere((f) => f.axis == PlateAxis.protan).side,
        };
        expect(
          protanSides,
          redGreenLadder[level - 1].alternates
              ? {reddish, greenish}
              : {reddish},
        );
        if (redGreenLadder[level - 1].alternates) {
          for (final s in plates) {
            expect(s.figures[0].side, -s.figures[1].side);
          }
        }
      }
    });

    test('tritán: T1 y T4 por duplicado, cada una con un control', () {
      final tritan = items.where((s) => s.kind == PlateKind.tritanLadder);
      expect([for (final s in tritan) s.level!]..sort(), [1, 1, 2, 3, 4, 4]);
      for (final s in tritan) {
        expect(
          {for (final f in s.figures) f.axis},
          {PlateAxis.tritan, PlateAxis.achromatic},
        );
        expect(s.delta, tritanLadder[s.level! - 1].delta);
      }
    });

    test('blancas intercaladas: nunca al principio, al final ni seguidas', () {
      for (var seed = 0; seed < 30; seed++) {
        final ladder = ColorExam(math.Random(seed)).items
            .skip(ColorProtocol.screeningPlates)
            .toList();
        final blanks = [
          for (final (i, s) in ladder.indexed)
            if (s.kind == PlateKind.blank) i,
        ];
        expect(blanks, hasLength(2));
        expect(blanks.first, greaterThan(0));
        expect(blanks.last, lessThan(ladder.length - 1));
        expect(blanks.last - blanks.first, greaterThan(1));
      }
    });

    test('orden mezclado y reproducible con el mismo Random', () {
      List<String> order(int seed) => [
        for (final s in ColorExam(math.Random(seed)).items)
          '${s.kind.name}${s.level}${s.seed}',
      ];
      expect(order(4), order(4));
      expect(order(4), isNot(order(5)));
      for (var seed = 0; seed < 10; seed++) {
        final levels = [
          for (final s in ColorExam(math.Random(seed)).items)
            if (s.kind == PlateKind.redGreenLadder) s.level!,
        ];
        expect(levels, isNot([...levels]..sort()), reason: 'semilla $seed');
      }
    });

    test('registro crudo de cada respuesta', () {
      final e = ColorExam(math.Random(8));
      final first = e.current;
      e.answerNumber(first.number, rtMs: 1200);
      e.timeout(rtMs: 7000);
      while (!e.screeningDone) {
        e.answerNumber(null);
      }
      final ladder = e.current;
      e.answerTaps({2, 0}, rtMs: 2300);
      final r = e.records;
      expect(r[0].kind.name, first.kind.name);
      expect(r[0].number, first.number);
      expect(r[0].altNumber, first.altNumber);
      expect(r[0].response, first.number);
      expect(r[0].rtMs, 1200);
      expect(r[1].timedOut, isTrue);
      expect(r[1].response, isNull);
      final last = r.last;
      expect(last.kind.name, ladder.kind.name);
      expect(last.number, isNull);
      expect(last.level, ladder.level);
      expect(last.deltaUv, ladder.delta);
      expect(last.figures, [for (final f in ladder.figures) f.record]);
      expect(last.tapped, {0, 2});
      expect(last.rtMs, 2300);
    });

    test('reemplazar la lámina actual: mismo tipo, nivel y ejes', () {
      final e = ColorExam(math.Random(2));
      final number = e.current;
      e.replaceCurrent();
      expect(e.current.kind, number.kind);
      expect(e.current.delta, number.delta);
      expect(e.current.number, isNot(number.number));
      while (!e.screeningDone) {
        e.answerNumber(null);
      }
      while (e.current.kind == PlateKind.blank) {
        e.answerTaps({});
      }
      final old = e.current;
      e.replaceCurrent();
      final now = e.current;
      expect(now.kind, old.kind);
      expect(now.level, old.level);
      expect(now.delta, old.delta);
      expect(now.seed, isNot(old.seed));
      expect(
        [for (final f in now.figures) (f.axis, f.side)],
        [for (final f in old.figures) (f.axis, f.side)],
      );
      expect(now.occupied, isNot(old.occupied));
      final demo = e.demo, practice = e.ladderDemo;
      e.replaceDemo();
      e.replaceLadderDemo();
      expect(e.demo.number, isNot(demo.number));
      expect(e.ladderDemo.seed, isNot(practice.seed));
    });

    test('resultado: aciertos sobre los ítems puntuables', () {
      final e = ColorExam(math.Random(6));
      while (!e.done) {
        final s = e.current;
        s.kind.quadrants ? e.answerTaps(s.occupied) : e.answerNumber(s.number);
      }
      final r = e.result;
      expect((r.correct, r.total), (31, 31));
      expect(r.outcome, ColorOutcome.normal);
      expect(r.type, isNull);
      expect(r.severity, isNull);
      expect(r.records, hasLength(23));
      expect(r.cct, isNull);
      expect(r.plateScores, {
        ColorPlateGroup.vanishing: (correct: 3, total: 3),
        ColorPlateGroup.transformation: (correct: 2, total: 2),
      });
    });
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
}
