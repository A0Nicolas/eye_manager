/// Conversión de una sesión a JSON y de vuelta (Dart puro). Versión 1.
library;

import '../../../core/models.dart';

const int sessionSchemaVersion = 1;

Map<String, Object?> sessionToJson(SessionResult s) => {
  'v': sessionSchemaVersion,
  'code': s.code,
  'date': s.date.toIso8601String(),
  if (s.calibration case final c?)
    'calibration': {
      'distanceCm': c.distanceCm,
      'lux': c.lux,
      'brightness': c.brightness,
      'demo': c.demo,
    },
  'acuity': {
    for (final MapEntry(key: e, value: a) in s.acuity.entries)
      e.name: {
        'logMarTenths': a.logMarTenths,
        'faceLost': a.faceLost,
        'distancePauses': a.distancePauses,
      },
  },
  'refraction': {
    for (final MapEntry(key: e, value: r) in s.refraction.entries)
      e.name: {'dialClockHour': r.dialClockHour, 'duochrome': r.duochrome.name},
  },
  if (s.color case final c?)
    'color': {
      'correct': c.correct,
      'total': c.total,
      'timeouts': c.timeouts,
      'type': c.type?.name,
    },
};

double? _d(Object? v) => (v as num?)?.toDouble();

SessionResult sessionFromJson(Map<String, Object?> j) {
  final s = SessionResult(
    code: j['code']! as String,
    date: DateTime.parse(j['date']! as String),
  );
  if (j['calibration'] case final Map<String, Object?> c) {
    s.calibration = CalibrationResult(
      distanceCm: _d(c['distanceCm']),
      lux: _d(c['lux']),
      brightness: _d(c['brightness']),
      demo: c['demo'] as bool? ?? false,
    );
  }
  for (final MapEntry(:key, :value) in (j['acuity'] as Map? ?? {}).entries) {
    final eye = Eye.values.byName(key as String);
    final a = value as Map;
    s.acuity[eye] = AcuityResult(
      eye: eye,
      logMarTenths: a['logMarTenths'] as int?,
      faceLost: a['faceLost'] as bool? ?? false,
      distancePauses: a['distancePauses'] as int? ?? 0,
    );
  }
  for (final MapEntry(:key, :value)
      in (j['refraction'] as Map? ?? {}).entries) {
    final eye = Eye.values.byName(key as String);
    final r = value as Map;
    s.refraction[eye] = RefractionResult(
      eye: eye,
      dialClockHour: r['dialClockHour'] as int?,
      duochrome: DuochromeAnswer.values.byName(r['duochrome'] as String),
    );
  }
  if (j['color'] case final Map<String, Object?> c) {
    s.color = ColorResult(
      correct: c['correct']! as int,
      total: c['total'] as int? ?? 21,
      timeouts: c['timeouts'] as int? ?? 0,
      type: switch (c['type']) {
        final String t => ColorType.values.byName(t),
        _ => null,
      },
    );
  }
  return s;
}
