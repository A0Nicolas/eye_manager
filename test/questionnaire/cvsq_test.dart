import 'package:eye_manager/features/questionnaire/domain/cvsq.dart';
import 'package:flutter_test/flutter_test.dart';

const never = (frequency: CvsqFrequency.never, intensity: null);

CvsqAnswer a(CvsqFrequency f, CvsqIntensity? i) => (frequency: f, intensity: i);

List<CvsqAnswer> answers(Map<int, CvsqAnswer> some) => [
  for (var i = 0; i < 16; i++) some[i] ?? never,
];

void main() {
  test('16 ítems en el orden del artículo', () {
    expect(cvsqItems, hasLength(16));
    expect(cvsqItems.first, 'Ardor');
    expect(cvsqItems[8], 'Sequedad');
    expect(cvsqItems.last, 'Dolor de cabeza');
    expect(cvsqItems.toSet(), hasLength(16));
  });

  test('códigos del artículo', () {
    expect([for (final f in CvsqFrequency.values) f.code], [0, 1, 2]);
    expect([for (final i in CvsqIntensity.values) i.code], [1, 2]);
  });

  test('recodificación: 0 → 0, 1 o 2 → 1, 4 → 2', () {
    const o = CvsqFrequency.occasionally, f = CvsqFrequency.often;
    const m = CvsqIntensity.moderate, i = CvsqIntensity.intense;
    // Esperados escritos a mano a partir de la tabla del artículo.
    expect(cvsqItemScore(never), 0);
    expect(cvsqItemScore(a(CvsqFrequency.never, i)), 0);
    expect(cvsqItemScore(a(o, m)), 1); // 1 × 1 = 1
    expect(cvsqItemScore(a(o, i)), 1); // 1 × 2 = 2
    expect(cvsqItemScore(a(f, m)), 1); // 2 × 1 = 2
    expect(cvsqItemScore(a(f, i)), 2); // 2 × 2 = 4
  });

  test('sin intensidad con frecuencia distinta de nunca', () {
    expect(
      () => cvsqItemScore(a(CvsqFrequency.often, null)),
      throwsArgumentError,
    );
  });

  test('total: mínimo, máximo y 16 respuestas', () {
    expect(cvsqScore(answers({})), 0);
    expect(
      cvsqScore(List.filled(16, a(CvsqFrequency.often, CvsqIntensity.intense))),
      cvsqMaxScore,
    );
    expect(cvsqMaxScore, 32);
    expect(() => cvsqScore(answers({}).sublist(1)), throwsArgumentError);
  });

  test('corte en 6: 5 no, 6 sí', () {
    final two = a(CvsqFrequency.often, CvsqIntensity.intense);
    final one = a(CvsqFrequency.occasionally, CvsqIntensity.moderate);
    final five = answers({0: two, 1: two, 2: one});
    final six = answers({0: two, 1: two, 2: one, 3: one});
    expect(cvsqScore(five), 5);
    expect(cvsqScore(six), 6);
    expect(cvsqPositive(5), isFalse);
    expect(cvsqPositive(6), isTrue);
    expect(cvsqCutoff, 6);
  });

  test('resultado: lentes puestos solo si usa lentes', () {
    final r = questionnaireResult(
      ageRange: AgeRange.from40,
      wearsCorrection: false,
      correctionOn: true,
      answers: answers({}),
    );
    expect(r.correctionOn, isNull);
    expect(r.score, 0);
    expect(r.positive, isFalse);
    expect(r.answers, hasLength(16));
  });
}
