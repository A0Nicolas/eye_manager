import 'dart:convert';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/history/data/session_codec.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _roundTrip(SessionResult s) =>
    jsonDecode(jsonEncode(sessionToJson(s))) as Map<String, Object?>;

void main() {
  test('versión 6', () => expect(sessionSchemaVersion, 6));

  test('contraste por ojo: ida y vuelta', () {
    final s = SessionResult(code: 'EM-C', date: DateTime(2026, 12, 7));
    s.contrast[Eye.right] = const ContrastResult(
      eye: Eye.right,
      logCsCenti: 165,
      ceilingLogCsCenti: 195,
      distancePauses: 1,
      durationMs: 60000,
      trials: [
        Trial(
          level: 60,
          stimulus: 'up',
          response: 'up',
          correct: true,
          rtMs: 900,
        ),
        Trial(
          level: 180,
          stimulus: 'left',
          response: null,
          correct: false,
          rtMs: 3000,
        ),
      ],
    );
    s.contrast[Eye.left] = const ContrastResult(
      eye: Eye.left,
      logCsCenti: null,
      ceilingLogCsCenti: 195,
      atCeiling: false,
      faceLost: true,
    );
    final back = sessionFromJson(_roundTrip(s));
    final r = back.contrast[Eye.right]!;
    expect((r.logCsCenti, r.ceilingLogCsCenti, r.atCeiling), (165, 195, false));
    expect((r.distancePauses, r.durationMs), (1, 60000));
    expect(r.trials.map((t) => (t.level, t.response, t.correct)), [
      (60, 'up', true),
      (180, null, false),
    ]);
    final l = back.contrast[Eye.left]!;
    expect((l.logCsCenti, l.faceLost), (null, true));
    expect(back.has(SessionStage.contrast), isTrue);
  });

  test('cada lámina: ida y vuelta', () {
    final s = SessionResult(code: 'EM-L', date: DateTime(2026, 12, 7));
    const records = [
      PlateRecord(
        kind: PlateRecordKind.transformation,
        number: 6,
        altNumber: 5,
        deltaUv: 0.045,
        response: 5,
        rtMs: 1200,
      ),
      PlateRecord(
        kind: PlateRecordKind.redGreenLadder,
        level: 3,
        deltaUv: 0.045,
        figures: [
          (quadrant: 0, axis: PlateAxis.protan),
          (quadrant: 3, axis: PlateAxis.deutan),
        ],
        tapped: {3},
        rtMs: 2500,
      ),
      PlateRecord(kind: PlateRecordKind.blank, timedOut: true),
    ];
    s.color = const ColorResult(correct: 0, total: 0, records: records);
    final back = sessionFromJson(_roundTrip(s)).color!.records;
    expect(back, hasLength(3));
    expect(
      (back[0].kind, back[0].number, back[0].altNumber, back[0].response),
      (PlateRecordKind.transformation, 6, 5, 5),
    );
    expect((back[1].level, back[1].deltaUv), (3, 0.045));
    expect(back[1].tapped, {3});
    expect(back[1].figures, records[1].figures);
    expect(back[1].saw(back[1].figures[0]), isFalse);
    expect(back[1].saw(back[1].figures[1]), isTrue);
    expect((back[2].kind, back[2].timedOut), (PlateRecordKind.blank, true));
  });

  test('una lámina sin responder a tiempo no cuenta como vista', () {
    const f = (quadrant: 1, axis: PlateAxis.tritan);
    const r = PlateRecord(
      kind: PlateRecordKind.tritanLadder,
      figures: [f],
      tapped: {1},
      timedOut: true,
    );
    expect(r.saw(f), isFalse);
  });

  test('lee v5 sin contraste ni láminas', () {
    final j = {
      'v': 5,
      'code': 'EM-5',
      'date': '2026-12-06T10:00:00.000',
      'requiredStages': ['acuity', 'refraction', 'color'],
      'color': {'correct': 14, 'total': 16, 'timeouts': 0},
    };
    final s = sessionFromJson(j);
    expect(s.contrast, isEmpty);
    expect(s.color!.records, isEmpty);
    expect(s.requiredStages, contains(SessionStage.refraction));
  });
}
