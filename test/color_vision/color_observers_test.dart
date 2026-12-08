import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/color_profile.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/observers.dart';

ColorProfile _profile(Vision v, double severity, int seed) => colorProfileOf(
  simulatedColorResult(vision: v, severity: severity, seed: seed),
)!;

void main() {
  group('observadores simulados (catálogo completo)', () {
    const seeds = [0, 1, 2];

    test('visión normal: sin hallazgos, 31 de 31', () {
      for (final seed in seeds) {
        final r = simulatedColorResult(vision: Vision.normal, seed: seed);
        final p = colorProfileOf(r)!;
        expect(p.type, ColorProfileType.none);
        expect(p.outcome, ColorOutcome.normal);
        expect(p.reliable, isTrue);
        expect(p.confidence, ColorConfidence.high);
        expect((r.correct, r.total), (31, 31));
        expect(r.outcome, ColorOutcome.normal);
      }
    });

    test('dicrómatas (Viénot/Brettel): tipo correcto, grado fuerte, '
        'confianza alta', () {
      for (final (v, type, outcome) in [
        (Vision.protan, ColorProfileType.protan, ColorOutcome.redGreenSuspect),
        (Vision.deutan, ColorProfileType.deutan, ColorOutcome.redGreenSuspect),
        (Vision.tritan, ColorProfileType.tritan, ColorOutcome.tritanSuspect),
      ]) {
        for (final seed in seeds) {
          final p = _profile(v, 1, seed);
          expect(p.type, type, reason: '$v $seed');
          expect(p.grade, ColorSeverity.strong, reason: '$v $seed');
          expect(p.confidence, ColorConfidence.high, reason: '$v $seed');
          expect(p.reliable, isTrue, reason: '$v $seed');
          expect(p.outcome, outcome, reason: '$v $seed');
        }
      }
      // El dicrómata rojo-verde lee la cifra alternativa de la
      // transformación y pierde las de desaparición.
      for (final v in [Vision.protan, Vision.deutan]) {
        final p = _profile(v, 1, 0);
        expect(p.alternativeReads, 2);
        expect(p.screeningCorrect, 0);
        final r = simulatedColorResult(vision: v);
        expect(
          r.type,
          v == Vision.protan ? ColorType.protan : ColorType.deutan,
        );
        expect(r.severity, ColorSeverity.strong);
      }
    });

    test('dicrómata: no ve ninguna figura de su eje; el control, siempre', () {
      for (final (v, axis) in [
        (Vision.protan, PlateAxis.protan),
        (Vision.deutan, PlateAxis.deutan),
        (Vision.tritan, PlateAxis.tritan),
      ]) {
        final p = _profile(v, 1, 0);
        expect(p.errorIndex[axis], 100, reason: '$v');
        expect(p.controlMisses, 0);
        expect(p.blankResponses, 0);
        expect(p.falseTaps, 0);
      }
      // El otro tipo rojo-verde se ve en los niveles altos (HRR): su
      // umbral queda al menos 2 niveles por debajo.
      final protan = _profile(Vision.protan, 1, 0);
      expect(protan.thresholdLevel[PlateAxis.deutan], lessThanOrEqualTo(3));
      final deutan = _profile(Vision.deutan, 1, 0);
      expect(deutan.thresholdLevel[PlateAxis.protan], lessThanOrEqualTo(3));
    });

    test('anómalos leves (Machado 0,5–0,6): grado leve o moderado, tipo '
        'correcto o sin tipificar', () {
      for (final (v, type) in [
        (Vision.protan, ColorProfileType.protan),
        (Vision.deutan, ColorProfileType.deutan),
      ]) {
        for (final severity in [0.5, 0.6]) {
          for (final seed in seeds) {
            final p = _profile(v, severity, seed);
            final why = '$v $severity $seed';
            expect(
              p.type,
              anyOf(type, ColorProfileType.redGreenUntyped),
              reason: why,
            );
            expect(
              p.grade,
              anyOf(ColorSeverity.mild, ColorSeverity.moderate),
              reason: why,
            );
            expect(p.outcome, ColorOutcome.redGreenSuspect, reason: why);
            expect(p.reliable, isTrue, reason: why);
          }
        }
      }
    });

    test('anómalos muy leves (Machado 0,3): por debajo de la sensibilidad', () {
      // L1 (Δ 0,020) es 2 veces el límite normal del CCT: un anómalo muy
      // leve falla solo L1 y no llega al corte de déficit.
      for (final v in [Vision.protan, Vision.deutan, Vision.tritan]) {
        final p = _profile(v, 0.3, 0);
        expect(p.type, ColorProfileType.none, reason: '$v');
        expect(p.outcome, ColorOutcome.normal, reason: '$v');
      }
    });

    test('el índice de error del eje sube con la severidad', () {
      for (final (v, axis) in [
        (Vision.protan, PlateAxis.protan),
        (Vision.deutan, PlateAxis.deutan),
      ]) {
        final values = [
          for (final s in [0.0, 0.3, 0.5, 0.7, 0.9, 1.0])
            _profile(v, s, 0).errorIndex[axis]!,
        ];
        for (var i = 1; i < values.length; i++) {
          expect(values[i], greaterThanOrEqualTo(values[i - 1]), reason: '$v');
        }
        expect(values.first, 0);
        expect(values.last, 100);
      }
    });

    test('anómalos fuertes (Machado 0,9): tipo correcto y grado fuerte', () {
      for (final (v, type) in [
        (Vision.protan, ColorProfileType.protan),
        (Vision.deutan, ColorProfileType.deutan),
      ]) {
        final p = _profile(v, 0.9, 0);
        expect(p.type, type, reason: '$v');
        expect(p.grade, ColorSeverity.strong, reason: '$v');
      }
    });
  });
}
