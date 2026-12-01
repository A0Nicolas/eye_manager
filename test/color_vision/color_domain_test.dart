import 'dart:math' as math;

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/plate_metrics.dart';

const _first = ClassificationAnswer.protanDigit;
const _second = ClassificationAnswer.deutanDigit;
const _both = ClassificationAnswer.both;
const _none = ClassificationAnswer.none;

/// Láminas puntuables de 5 pruebas completas.
final _scored = [
  for (var s = 0; s < 5; s++)
    for (final spec in ColorExam(math.Random(s)).scored) Plate.generate(spec),
];
final _classification = [
  for (var s = 0; s < 5; s++)
    for (final spec in ColorExam(math.Random(s)).classification)
      Plate.generate(spec),
];
final _practice = [
  for (var d = 0; d < 10; d++)
    Plate.generate(PlateSpec.practice(seed: d, digit: d)),
];

(double, double, double) _summary(Iterable<double> values) => (
  values.reduce(math.min),
  values.reduce((a, b) => a + b) / values.length,
  values.reduce(math.max),
);

void _report(String name, Iterable<double> values) {
  final (lo, mean, hi) = _summary(values);
  // ignore: avoid_print
  print(
    '$name: min ${lo.toStringAsFixed(2)}  media ${mean.toStringAsFixed(2)}  '
    'max ${hi.toStringAsFixed(2)}',
  );
}

Iterable<(int, int, int, double, double, double)> _raw(Plate p) =>
    p.dots.map((d) => (d.argb, d.group.index, 0, d.x, d.y, d.r));

void main() {
  group('generador', () {
    test('la misma semilla da la misma lámina y otra semilla no', () {
      PlateSpec spec(int seed) =>
          PlateSpec.scored(seed: seed, digit: 3, palette: 1, inverted: false);
      expect(_raw(Plate.generate(spec(8))), _raw(Plate.generate(spec(8))));
      expect(
        _raw(Plate.generate(spec(8))),
        isNot(_raw(Plate.generate(spec(9)))),
      );
    });

    test('puntos dentro del disco, de varios tamaños y sin solape', () {
      for (final p in [_scored.first, _classification.first, _practice.first]) {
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
      List<(double, double, double)> places(int digit) => [
        for (final d in Plate.generate(
          PlateSpec.scored(seed: 4, digit: digit, palette: 0, inverted: false),
        ).dots)
          (d.x, d.y, d.r),
      ];
      expect(places(1), places(8));
    });

    test('figuras con suficientes puntos, también en la clasificación', () {
      for (final p in [..._scored, ..._practice]) {
        final n = p.dots.where((d) => d.group == DotGroup.first).length;
        expect(n, inInclusiveRange(60, p.dots.length ~/ 2));
      }
      for (final p in _classification) {
        for (final g in [DotGroup.first, DotGroup.second]) {
          final n = p.dots.where((d) => d.group == g);
          expect(n.length, greaterThan(50));
          final left = p.spec.firstOnLeft == (g == DotGroup.first);
          expect(n.every((d) => left ? d.x < 0.06 : d.x > -0.06), isTrue);
        }
      }
    });

    test('todos los colores caben en sRGB sin recorte', () {
      final specs = [
        _practice.first.spec,
        _classification.first.spec,
        for (var i = 0; i < redGreenPalettes.length; i++)
          PlateSpec.scored(seed: 0, digit: 0, palette: i, inverted: false),
      ];
      for (final spec in specs) {
        for (final g in DotGroup.values) {
          for (final light in [-1.0, 0.0, 1.0]) {
            for (final blue in [-1.0, 0.0, 1.0]) {
              final (r, gr, b) = plateColor(spec, g, light, blue);
              for (final c in [r, gr, b]) {
                expect(c, inInclusiveRange(0, 1), reason: '${spec.kind} $g');
              }
            }
          }
        }
      }
    });
  });

  group('simulación', () {
    test('conserva los neutros y los colores de la línea de confusión', () {
      for (final v in [Vision.protan, Vision.deutan]) {
        final (r, g, b) = simulate((0.5, 0.5, 0.5), v);
        for (final c in [r, g, b]) {
          expect(c, closeTo(0.5, 0.01));
        }
      }
      final (l, m, s) = rgbToLms((0.4, 0.3, 0.2));
      for (final (v, other) in [
        (Vision.protan, (l * 1.2, m, s)),
        (Vision.deutan, (l, m * 1.2, s)),
      ]) {
        final a = toLab(simulate((0.4, 0.3, 0.2), v));
        final b = toLab(simulate(lmsToRgb(other), v));
        expect(a.$1, closeTo(b.$1, 1e-6));
        expect(a.$2, closeTo(b.$2, 1e-6));
        expect(a.$3, closeTo(b.$3, 1e-6));
      }
    });

    test(
      'puntuables: visibles con visión normal, perdidas en el dicrómata',
      () {
        for (final v in Vision.values) {
          final sep = _scored.map((p) => separation(p, v));
          final color = _scored.map((p) => colorAccuracy(p, v)).toList();
          _report('puntuables ${v.name} ΔE', sep);
          _report('puntuables ${v.name} color', color);
          if (v == Vision.normal) {
            expect(_summary(sep).$1, greaterThan(40));
            expect(_summary(color).$1, greaterThan(0.99));
          } else {
            expect(_summary(sep).$3, lessThan(10));
            expect(_summary(color).$3, lessThan(0.75));
            for (final p in _scored) {
              expect(
                separation(p, v) / separation(p, Vision.normal),
                lessThan(0.2),
              );
            }
          }
        }
      },
    );

    test('puntuables: la luminancia sola no separa figura y fondo', () {
      for (final v in Vision.values) {
        final lum = _scored.map((p) => luminanceAccuracy(p, v));
        _report('puntuables ${v.name} luminancia', lum);
        expect(_summary(lum).$3, lessThan(0.60));
      }
    });

    test('práctica: visible para todos', () {
      for (final v in Vision.values) {
        final sep = _practice.map((p) => separation(p, v));
        _report('práctica ${v.name} ΔE', sep);
        expect(_summary(sep).$1, greaterThan(60));
        expect(
          _summary(_practice.map((p) => luminanceAccuracy(p, v))).$1,
          greaterThan(0.99),
        );
      }
    });

    test('clasificación: cada dígito lo pierde solo su tipo', () {
      for (final (g, loses, keeps) in [
        (DotGroup.first, Vision.protan, Vision.deutan),
        (DotGroup.second, Vision.deutan, Vision.protan),
      ]) {
        final rows = {
          for (final v in Vision.values)
            v: _classification.map((p) => separation(p, v, g)).toList(),
        };
        for (final v in Vision.values) {
          _report('clasificación ${g.name} ${v.name} ΔE', rows[v]!);
          _report(
            'clasificación ${g.name} ${v.name} luminancia',
            _classification.map((p) => luminanceAccuracy(p, v, g)),
          );
        }
        expect(_summary(rows[Vision.normal]!).$1, greaterThan(40));
        expect(_summary(rows[keeps]!).$1, greaterThan(14));
        expect(_summary(rows[loses]!).$3, lessThan(1));
        for (final p in _classification) {
          expect(luminanceAccuracy(p, loses, g), lessThan(0.55));
          expect(colorAccuracy(p, loses, g), lessThan(0.62));
          expect(colorAccuracy(p, keeps, g), greaterThan(0.95));
        }
      }
    });
  });

  group('prueba', () {
    ColorExam exam([int seed = 1]) => ColorExam(math.Random(seed));

    ColorResult score(int correct) {
      final e = exam();
      for (var i = 0; i < 21; i++) {
        final d = e.scored[i].digit;
        e.answer(i < correct ? d : (d + 1) % 10);
      }
      return e.result;
    }

    test('21 láminas con dígitos repartidos y todas las paletas', () {
      for (var s = 0; s < 20; s++) {
        final specs = exam(s).scored;
        expect(specs.length, 21);
        for (var d = 0; d < 10; d++) {
          expect(
            specs.where((p) => p.digit == d).length,
            inInclusiveRange(2, 3),
          );
        }
        expect(specs.map((p) => p.palette).toSet().length, 3);
        expect(specs.where((p) => p.inverted).length, inInclusiveRange(10, 11));
        expect(specs.map((p) => p.seed).toSet().length, 21);
      }
    });

    test('orden aleatorio, reproducible con el mismo Random', () {
      List<int> order(int s) => [for (final p in exam(s).scored) p.digit];
      expect(order(3), order(3));
      expect({for (var s = 0; s < 20; s++) order(s).join()}.length, 20);
    });

    test('cortes 13/14/16/17', () {
      for (final (n, outcome) in [
        (0, ColorOutcome.redGreenSuspect),
        (13, ColorOutcome.redGreenSuspect),
        (14, ColorOutcome.repeat),
        (16, ColorOutcome.repeat),
        (17, ColorOutcome.normal),
        (21, ColorOutcome.normal),
      ]) {
        final r = score(n);
        expect((r.correct, r.total, r.timeouts), (n, 21, 0));
        expect(r.outcome, outcome, reason: '$n');
        expect(r.type == null, outcome != ColorOutcome.redGreenSuspect);
      }
    });

    test('«No veo número» y sin respuesta son fallos', () {
      final e = exam();
      e.answer(null);
      e.timeout();
      expect(e.result.correct, 0);
      expect(e.result.timeouts, 1);
      expect(e.scoredIndex, 2);
    });

    test('regla de clasificación', () {
      for (final (answers, type) in [
        ([_second, _second, _second, _second], ColorType.protan),
        ([_second, _second, _second, _none], ColorType.protan),
        ([_second, _second, _both, _second], ColorType.protan),
        ([_first, _first, _first, _first], ColorType.deutan),
        ([_first, _none, _first, _first], ColorType.deutan),
        ([_second, _second, _second, _first], ColorType.undetermined),
        ([_first, _first, _first, _second], ColorType.undetermined),
        ([_first, _first, _both, _none], ColorType.undetermined),
        ([_first, _first, _second, _second], ColorType.undetermined),
        ([_both, _both, _both, _both], ColorType.undetermined),
        ([_none, _none, _none, _none], ColorType.undetermined),
        (<ClassificationAnswer>[], ColorType.undetermined),
      ]) {
        expect(classify(answers), type, reason: '$answers');
      }
    });

    test('láminas de clasificación equilibradas y con dígitos distintos', () {
      for (var s = 0; s < 20; s++) {
        final specs = exam(s).classification;
        expect(specs.where((p) => p.firstOnLeft).length, 2);
        expect(specs.length, 4);
        expect(specs.every((p) => p.digit != p.secondDigit), isTrue);
      }
    });

    test('reemplazar cambia el dígito y la semilla, no el tipo', () {
      for (var s = 0; s < 20; s++) {
        final e = exam(s)..timeout();
        final scored = e.scored;
        final cls = e.classification.first;
        final practice = e.practice;
        e
          ..replaceScored()
          ..replaceClassification()
          ..replacePractice();
        expect(e.scored[0], same(scored[0]));
        expect(e.scored[2], same(scored[2]));
        expect(e.scoredIndex, 1);
        expect(e.scored[1].kind, PlateKind.scored);
        expect(e.scored[1].palette, scored[1].palette);
        expect(e.scored[1].inverted, scored[1].inverted);
        for (final (a, b) in [
          (scored[1], e.scored[1]),
          (cls, e.classification.first),
          (practice, e.practice),
        ]) {
          expect(a.kind, b.kind);
          expect(a.digit, isNot(b.digit));
          expect(a.seed, isNot(b.seed));
        }
      }
    });
  });
}
