import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_profile.dart';
import 'package:eye_manager/features/color_vision/domain/plates.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sesión escrita a mano. Cada lista dice en qué niveles no vio la figura de
/// ese eje: el nivel aparece una vez por lámina fallada (2 láminas por
/// nivel rojo-verde; tritán: T1, T1, T2, T3, T4, T4). En las láminas rojo-
/// verde, la figura protán va en el cuadrante 0 y la deután en el 1; en las
/// tritán, la figura en el 2 y el control en el 3.
List<PlateRecord> _session({
  List<int> p = const [],
  List<int> d = const [],
  List<int> t = const [],
  int screeningWrong = 0,
  int alternative = 0,
  int blankTaps = 0,
  int controlMisses = 0,
  int falseTaps = 0,
  int timedOutRg = 0,
}) {
  bool missed(List<int> misses, int level, int j) =>
      misses.where((l) => l == level).length > j;
  final records = <PlateRecord>[
    for (var i = 0; i < 5; i++)
      if (i < 3)
        PlateRecord(
          kind: PlateRecordKind.vanishing,
          number: 12 + i,
          deltaUv: 0.06,
          response: i < screeningWrong ? null : 12 + i,
        )
      else
        PlateRecord(
          kind: PlateRecordKind.transformation,
          number: 6,
          altNumber: 5,
          deltaUv: 0.045,
          response: i - 3 < alternative
              ? 5
              : i < screeningWrong
              ? null
              : 6,
        ),
  ];
  var falseLeft = falseTaps, timeoutLeft = timedOutRg;
  for (var level = 1; level <= 5; level++) {
    for (var j = 0; j < 2; j++) {
      final timeout = timeoutLeft-- > 0;
      records.add(
        PlateRecord(
          kind: PlateRecordKind.redGreenLadder,
          level: level,
          deltaUv: redGreenLadder[level - 1].delta,
          figures: const [
            (quadrant: 0, axis: PlateAxis.protan),
            (quadrant: 1, axis: PlateAxis.deutan),
          ],
          timedOut: timeout,
          tapped: timeout
              ? const {}
              : {
                  if (!missed(p, level, j)) 0,
                  if (!missed(d, level, j)) 1,
                  if (falseLeft-- > 0) 3,
                },
        ),
      );
    }
  }
  var controlLeft = controlMisses;
  for (final (j, level) in ColorProtocol.tritanLevels.indexed) {
    final k = ColorProtocol.tritanLevels.take(j).where((l) => l == level);
    records.add(
      PlateRecord(
        kind: PlateRecordKind.tritanLadder,
        level: level,
        deltaUv: tritanLadder[level - 1].delta,
        figures: const [
          (quadrant: 2, axis: PlateAxis.tritan),
          (quadrant: 3, axis: PlateAxis.achromatic),
        ],
        tapped: {if (!missed(t, level, k.length)) 2, if (controlLeft-- <= 0) 3},
      ),
    );
  }
  for (var b = 0; b < 2; b++) {
    records.add(
      PlateRecord(
        kind: PlateRecordKind.blank,
        tapped: b < blankTaps ? const {1} : const {},
      ),
    );
  }
  return records;
}

const _all = [1, 1, 2, 2, 3, 3, 4, 4, 5, 5];
const _allT = [1, 1, 2, 3, 4, 4];

typedef _Case = ({
  String name,
  List<PlateRecord> records,
  ColorProfileType type,
  ColorSeverity? grade,
  ColorConfidence confidence,
  bool reliable,
  ColorOutcome outcome,
});

void main() {
  group('perfil de color', () {
    test('sesiones antiguas sin registros: sin perfil', () {
      expect(colorProfileOf(const ColorResult(correct: 18)), isNull);
      expect(
        colorProfileOf(ColorResult(correct: 31, records: _session())),
        isNotNull,
      );
    });

    test('índice de error, umbral, escalera y discordancias', () {
      final p = profileOfRecords(_session(p: _all, d: [1, 1, 2, 2, 3]));
      // IEE = Σ k·errores / Σ k·ítems: 2·(1+2+3+4+5) = 30.
      expect(p.errorIndex, {
        PlateAxis.protan: 100,
        PlateAxis.deutan: 30, // (1+1+2+2+3)/30
        PlateAxis.tritan: 0,
      });
      expect(p.thresholdLevel, {
        PlateAxis.protan: 5,
        PlateAxis.deutan: 3,
        PlateAxis.tritan: null,
      });
      expect(
        [for (final s in p.ladder[PlateAxis.protan]!) s.level],
        [1, 2, 3, 4, 5],
      );
      expect(
        [for (final s in p.ladder[PlateAxis.deutan]!) s.seen],
        [
          [false, false],
          [false, false],
          [false, true],
          [true, true],
          [true, true],
        ],
      );
      expect(
        [for (final s in p.ladder[PlateAxis.tritan]!) s.seen.length],
        [2, 1, 1, 2],
      );
      expect(
        p.ladder[PlateAxis.protan]!.last.deltaUv,
        redGreenLadder.last.delta,
      );
      // n_PD: L3 (la 2.ª), L4 y L5.
      expect((p.protanOnlyMisses, p.deutanOnlyMisses), (5, 0));
      expect(p.ladder.containsKey(PlateAxis.achromatic), isFalse);
    });

    test('un solo error en un eje: sin umbral (hacen falta 2, HRR)', () {
      final p = profileOfRecords(_session(p: [4]));
      expect(p.thresholdLevel[PlateAxis.protan], isNull);
      expect(p.errorIndex[PlateAxis.protan], 13); // 4/30
    });

    test('casos a mano: tipo, grado, confianza, validez y resultado', () {
      const none = ColorProfileType.none;
      const normal = ColorOutcome.normal;
      const rg = ColorOutcome.redGreenSuspect;
      const repeat = ColorOutcome.repeat;
      const high = ColorConfidence.high;
      const moderate = ColorConfidence.moderate;
      const low = ColorConfidence.low;
      final cases = <_Case>[
        (
          name: 'todo visto',
          records: _session(),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name: 'patrón protán fuerte (todas las protán, deután hasta L3)',
          records: _session(p: _all, d: [1, 1, 2, 2, 3]),
          type: ColorProfileType.protan,
          grade: ColorSeverity.strong,
          confidence: high,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'patrón deután fuerte',
          records: _session(d: _all, p: [1, 1, 2, 2]),
          type: ColorProfileType.deutan,
          grade: ColorSeverity.strong,
          confidence: high,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'protán moderado: umbrales a 1 nivel → confianza moderada',
          records: _session(p: [1, 2, 2, 3, 3], d: [2, 2]),
          type: ColorProfileType.protan,
          grade: ColorSeverity.moderate,
          confidence: moderate,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'deután leve: errores solo en L1–L2, pero bien separados',
          records: _session(d: [1, 1, 2, 2], p: [1]),
          type: ColorProfileType.deutan,
          grade: ColorSeverity.mild,
          confidence: high,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'fallos iguales en ambos ejes: sin tipificar',
          records: _session(p: [1, 1, 2, 2], d: [1, 1, 2, 2]),
          type: ColorProfileType.redGreenUntyped,
          grade: ColorSeverity.mild,
          confidence: low,
          reliable: true,
          outcome: rg,
        ),
        (
          name: '2 errores desde L2 bastan para el déficit (HRR)',
          records: _session(p: [2], d: [3]),
          type: ColorProfileType.redGreenUntyped,
          grade: ColorSeverity.moderate,
          confidence: low,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'un error en L1 y otro en L2: sin hallazgos',
          records: _session(p: [1], d: [2]),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name: 'patrón tritán fuerte',
          records: _session(t: _allT),
          type: ColorProfileType.tritan,
          grade: ColorSeverity.strong,
          confidence: high,
          reliable: true,
          outcome: ColorOutcome.tritanSuspect,
        ),
        (
          name: 'tritán moderado (IEE_T 27)',
          records: _session(t: [1, 1, 2]),
          type: ColorProfileType.tritan,
          grade: ColorSeverity.moderate,
          confidence: moderate,
          reliable: true,
          outcome: ColorOutcome.tritanSuspect,
        ),
        (
          name: 'tritán leve (solo T1) no llega a 25',
          records: _session(t: [1, 1]),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name:
              'tritán con IEE protán 17 (sin déficit RG): tritán poco '
              'seguro, deriva (revisor clínico)',
          records: _session(t: [1, 1, 2], p: [1, 1, 3]),
          type: ColorProfileType.tritan,
          grade: ColorSeverity.moderate,
          confidence: low,
          reliable: true,
          outcome: ColorOutcome.tritanSuspect,
        ),
        (
          name: 'rojo-verde y tritán a la vez: mixto',
          records: _session(p: _all, d: [1, 1, 2, 2, 3], t: [1, 1, 2, 3]),
          type: ColorProfileType.mixed,
          grade: ColorSeverity.strong,
          confidence: low,
          reliable: true,
          outcome: rg,
        ),
        (
          name: 'toca una lámina en blanco: no confiable',
          records: _session(blankTaps: 1),
          type: none,
          grade: null,
          confidence: low,
          reliable: false,
          outcome: repeat,
        ),
        (
          name: 'falla un control: no confiable',
          records: _session(controlMisses: 1),
          type: none,
          grade: null,
          confidence: low,
          reliable: false,
          outcome: repeat,
        ),
        (
          name: 'control fallado con fallos tritán: no se marca tritán',
          records: _session(t: _allT, controlMisses: 1),
          type: none,
          grade: null,
          confidence: low,
          reliable: false,
          outcome: repeat,
        ),
        (
          name: '1 toque en un cuadrante vacío: se tolera',
          records: _session(falseTaps: 1),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name: '2 toques en cuadrantes vacíos: no confiable',
          records: _session(falseTaps: 2),
          type: none,
          grade: null,
          confidence: low,
          reliable: false,
          outcome: repeat,
        ),
        (
          name: '1 inconsistencia (falla L5 acertando L3 y L4): se tolera',
          records: _session(p: [5]),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name: '2 inconsistencias: no confiable, aunque haya déficit',
          records: _session(p: [4, 4, 5, 5], d: [5]),
          type: ColorProfileType.protan,
          grade: ColorSeverity.strong,
          confidence: low,
          reliable: false,
          outcome: repeat,
        ),
        (
          name: 'cribado 3 de 5 con escalera normal: repetir',
          records: _session(screeningWrong: 2),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: repeat,
        ),
        (
          name: 'cribado 4 de 5: normal',
          records: _session(screeningWrong: 1),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
        (
          name: 'una lectura alternativa con escalera normal: repetir',
          records: _session(alternative: 1),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: repeat,
        ),
        (
          name: 'una lámina RG sin respuesta a tiempo: 2 fallos en L1',
          records: _session(timedOutRg: 1),
          type: none,
          grade: null,
          confidence: high,
          reliable: true,
          outcome: normal,
        ),
      ];
      for (final c in cases) {
        final p = profileOfRecords(c.records);
        expect(p.type, c.type, reason: c.name);
        expect(p.grade, c.grade, reason: c.name);
        expect(p.confidence, c.confidence, reason: c.name);
        expect(p.reliable, c.reliable, reason: c.name);
        expect(p.outcome, c.outcome, reason: c.name);
        expect(p.reasons, isNotEmpty, reason: c.name);
      }
    });

    test('contadores de validez y cribado', () {
      final p = profileOfRecords(
        _session(
          blankTaps: 2,
          controlMisses: 1,
          falseTaps: 3,
          screeningWrong: 1,
          alternative: 1,
          p: [5, 5],
          d: [5],
        ),
      );
      expect(p.blankResponses, 2);
      expect(p.controlMisses, 1);
      expect(p.falseTaps, 3);
      expect(p.inconsistencies, 2);
      expect(p.screeningTotal, 5);
      expect(p.screeningCorrect, 3);
      expect(p.alternativeReads, 1);
      expect(p.reliable, isFalse);
    });

    test('textos: sin diagnóstico ni «dicrómata»', () {
      for (final records in [
        _session(),
        _session(p: _all, d: [1, 1, 2, 2, 3]),
        _session(d: _all, p: [1, 1, 2, 2]),
        _session(p: [1, 1, 2, 2], d: [1, 1, 2, 2]),
        _session(t: _allT),
        _session(p: _all, d: _all, t: _allT),
        _session(blankTaps: 2, controlMisses: 1, falseTaps: 3),
        _session(alternative: 2, screeningWrong: 3),
      ]) {
        final p = profileOfRecords(records);
        for (final text in [...p.reasons, colorProfileSummary(p)]) {
          expect(text.toLowerCase(), isNot(contains('dicrómat')));
          expect(text.toLowerCase(), isNot(contains('diagnóstico')));
          expect(text.toLowerCase(), isNot(contains('ishihara')));
          expect(text.trim(), endsWith('.'));
        }
      }
    });

    test('frase para el estudiante', () {
      String summary(List<PlateRecord> r) =>
          colorProfileSummary(profileOfRecords(r));
      expect(
        summary(_session(d: _all, p: [1, 1, 2, 2])),
        'Patrón compatible con dificultad de tipo deután (verde), grado '
        'fuerte, confianza alta: los verdes y los rojos pueden confundirse.',
      );
      expect(
        summary(_session(p: _all, d: [1, 1, 2, 2, 3])),
        'Patrón compatible con dificultad de tipo protán (rojo), grado '
        'fuerte, confianza alta: los rojos pueden verse más oscuros y '
        'confundirse con verdes.',
      );
      expect(summary(_session(t: _allT)), contains('tritán (azul-amarillo)'));
      expect(
        summary(_session(t: _allT)),
        contains('azules pueden confundirse con verdes'),
      );
      expect(
        summary(_session(p: [1, 1, 2, 2], d: [1, 1, 2, 2])),
        contains('rojo-verde, sin tipo definido, grado leve, confianza baja'),
      );
      expect(summary(_session()), startsWith('Sin señales'));
      expect(summary(_session(blankTaps: 1)), contains('conviene repetir'));
    });

    test('ColorResult: campos antiguos rellenados desde el perfil', () {
      final protan = colorResultOf(_session(p: _all, d: [1, 1, 2, 2, 3]));
      expect(protan.outcome, ColorOutcome.redGreenSuspect);
      expect(protan.type, ColorType.protan);
      expect(protan.severity, ColorSeverity.strong);
      // 5 números + 20 figuras RG + 6 tritán; fallos: 10 + 5.
      expect((protan.correct, protan.total), (16, 31));

      final untyped = colorResultOf(_session(p: [1, 1, 2, 2], d: [1, 1, 2, 2]));
      expect(untyped.type, ColorType.undetermined);
      expect(untyped.severity, ColorSeverity.mild);

      final tritan = colorResultOf(_session(t: _allT));
      expect(tritan.outcome, ColorOutcome.tritanSuspect);
      expect(tritan.type, isNull);
      expect(tritan.severity, isNull);

      final timeouts = colorResultOf(_session(timedOutRg: 2));
      expect(timeouts.timeouts, 2);
      expect(timeouts.records, hasLength(23));
    });
  });
}
