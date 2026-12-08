import 'dart:convert';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/history/data/session_codec.dart';
import 'package:flutter_test/flutter_test.dart';

SessionResult _session(ColorResult color) =>
    SessionResult(code: 'C', date: DateTime(2026, 12, 7))..color = color;

ColorResult _roundTrip(ColorResult c) => sessionFromJson(
  jsonDecode(jsonEncode(sessionToJson(_session(c)))) as Map<String, Object?>,
).color!;

void main() {
  test('escribe severidad, resultado y umbrales; formato v5', () {
    final json = sessionToJson(
      _session(
        const ColorResult(
          correct: 3,
          total: 16,
          type: ColorType.protan,
          severity: ColorSeverity.strong,
          outcome: ColorOutcome.redGreenSuspect,
          cct: CctThresholds(protan: 1147, deutan: 300, tritan: 90),
          cctType: ColorType.protan,
          cctControls: 7,
          cctControlsFailed: 1,
          plateScores: {
            ColorPlateGroup.vanishing: (correct: 1, total: 6),
            ColorPlateGroup.tritan: (correct: 2, total: 2),
          },
        ),
      ),
    );
    expect(json['v'], sessionSchemaVersion);
    final c = json['color']! as Map<String, Object?>;
    expect(c['severity'], 'strong');
    expect(c['outcome'], 'redGreenSuspect');
    expect(c['cct'], {'protan': 1147, 'deutan': 300, 'tritan': 90});
  });

  test('ida y vuelta conserva todos los campos', () {
    const original = ColorResult(
      correct: 14,
      total: 16,
      timeouts: 2,
      outcome: ColorOutcome.tritanSuspect,
      cct: CctThresholds(protan: 50, deutan: 60, tritan: 300),
      cctControls: 6,
      plateScores: {ColorPlateGroup.hidden: (correct: 2, total: 2)},
    );
    final back = _roundTrip(original);
    expect(back.outcome, ColorOutcome.tritanSuspect);
    expect(back.severity, isNull);
    expect(back.type, isNull);
    expect(back.cct!.tritan, 300);
    expect(back.cctControls, 6);
    expect(back.cctControlsFailed, 0);
    expect(back.plateScores, {ColorPlateGroup.hidden: (correct: 2, total: 2)});
    expect(back.timeouts, 2);
  });

  test('sesión v4 sin las claves nuevas: se lee y recalcula 17/13', () {
    for (final (correct, outcome) in [
      (18, ColorOutcome.normal),
      (15, ColorOutcome.repeat),
      (12, ColorOutcome.redGreenSuspect),
    ]) {
      final s = sessionFromJson({
        'v': 4,
        'code': 'A',
        'date': '2026-12-01T10:00:00.000',
        'requiredStages': ['color'],
        'acuity': <String, Object?>{},
        'refraction': <String, Object?>{},
        'color': {
          'correct': correct,
          'total': 21,
          'timeouts': 0,
          'type': correct <= 13 ? 'deutan' : null,
        },
      });
      expect(s.color!.outcome, outcome);
      expect(s.color!.severity, isNull);
      expect(s.color!.cct, isNull);
      expect(s.color!.plateScores, isEmpty);
    }
  });
}
