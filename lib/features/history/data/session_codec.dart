/// Conversión de una sesión a JSON y de vuelta (Dart puro).
///
/// Versión 6 (fase 3): sensibilidad al contraste por ojo ('contrast') en
/// lugar de dial y duocromática, y cada lámina de color con su respuesta
/// ('color.records'). La luz ya no se mide ('lux' null). v5 se lee con el
/// mismo código.
///
/// Versión 5 (fase 2): como la 4, más los campos del nuevo diseño de dial y
/// duocromática, y del color (catálogo de láminas, CCT, tipo y severidad).
/// Todos son opcionales al leer, así que v4 se lee con el mismo código.
///
/// Versión 4: agudeza en centésimas de LogMAR con intervalo, ensayos y
/// controles; etapas obligatorias; dial y duocromática repetidos (respuestas
/// crudas, el análisis se recalcula al leer); preguntas previas y CVS-Q
/// (respuestas crudas, el puntaje se recalcula al leer). Lee también:
/// - v1 (fase 1): agudeza en décimas y refracción con una sola respuesta.
/// - v2 (T1): como v3, pero refracción con una sola respuesta.
/// - v3 (T5): sin cuestionario.
///
/// La refracción admite campos opcionales (diseño de estímulos, grosor de
/// línea y diámetro del dial) sin cambiar de versión: si faltan, el diseño
/// es 1 y los tamaños null.
library;

import '../../../core/models.dart';
import '../../questionnaire/domain/cvsq.dart';
import '../../refraction/domain/refraction.dart';

const int sessionSchemaVersion = 6;

/// Etapas que exigía la app en la versión 1 del formato.
const v1RequiredStages = {
  SessionStage.calibration,
  SessionStage.acuity,
  SessionStage.refraction,
  SessionStage.color,
};

Map<String, Object?> sessionToJson(SessionResult s) => {
  'v': sessionSchemaVersion,
  'code': s.code,
  'date': s.date.toIso8601String(),
  'requiredStages': [for (final st in s.requiredStages) st.name],
  if (s.questionnaire case final q?)
    'questionnaire': {
      'ageRange': q.ageRange.name,
      'wearsCorrection': q.wearsCorrection,
      'correctionOn': q.correctionOn,
      'answers': [
        for (final a in q.answers)
          {'f': a.frequency.code, 'i': a.intensity?.code},
      ],
    },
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
        'logMarCenti': a.logMarCenti,
        'ciLowCenti': a.ciLowCenti,
        'ciHighCenti': a.ciHighCenti,
        'catchFailed': a.catchFailed,
        'faceLost': a.faceLost,
        'distancePauses': a.distancePauses,
        'screenLimited': a.screenLimited,
        'durationMs': a.durationMs,
        'trials': [for (final t in a.trials) trialToJson(t)],
      },
  },
  'refraction': {
    for (final MapEntry(key: e, value: r) in s.refraction.entries)
      e.name: {
        'dialMeridians': r.dialMeridians,
        'duochromeAnswers': [for (final a in r.duochromeAnswers) a.name],
        // Campos opcionales: al leer, si faltan, valen 1 y null.
        'stimulusVersion': r.stimulusVersion,
        'dialLineArcmin': r.dialLineArcmin,
        'dialDiameterMm': r.dialDiameterMm,
      },
  },
  if (s.contrast.isNotEmpty)
    'contrast': {
      for (final MapEntry(key: e, value: c) in s.contrast.entries)
        e.name: {
          'logCsCenti': c.logCsCenti,
          'ceilingLogCsCenti': c.ceilingLogCsCenti,
          'atCeiling': c.atCeiling,
          'distancePauses': c.distancePauses,
          'faceLost': c.faceLost,
          'durationMs': c.durationMs,
          'trials': [for (final t in c.trials) trialToJson(t)],
        },
    },
  if (s.color case final c?)
    'color': {
      'correct': c.correct,
      'total': c.total,
      'timeouts': c.timeouts,
      'type': c.type?.name,
      // Desde la fase 2 (v5); claves opcionales al leer.
      'severity': c.severity?.name,
      'outcome': c.outcome.name,
      if (c.cct case final t?)
        'cct': {'protan': t.protan, 'deutan': t.deutan, 'tritan': t.tritan},
      if (c.cctType case final t?) 'cctType': t.name,
      if (c.cct != null) 'cctControls': c.cctControls,
      if (c.cct != null) 'cctControlsFailed': c.cctControlsFailed,
      if (c.plateScores.isNotEmpty)
        'plates': {
          for (final MapEntry(key: g, value: v) in c.plateScores.entries)
            g.name: [v.correct, v.total],
        },
      if (c.records.isNotEmpty)
        'records': [for (final r in c.records) plateRecordToJson(r)],
    },
};

Map<String, Object?> plateRecordToJson(PlateRecord r) => {
  'kind': r.kind.name,
  if (r.number != null) 'number': r.number,
  if (r.altNumber != null) 'alt': r.altNumber,
  if (r.level != null) 'level': r.level,
  'delta': r.deltaUv,
  if (r.figures.isNotEmpty)
    'figures': [
      for (final f in r.figures) {'q': f.quadrant, 'axis': f.axis.name},
    ],
  'response': r.response,
  'tapped': [...r.tapped]..sort(),
  'timedOut': r.timedOut,
  'rtMs': r.rtMs,
};

PlateRecord plateRecordFromJson(Map<Object?, Object?> j) => PlateRecord(
  kind: PlateRecordKind.values.byName(j['kind']! as String),
  number: j['number'] as int?,
  altNumber: j['alt'] as int?,
  level: j['level'] as int?,
  deltaUv: _d(j['delta']) ?? 0,
  figures: [
    for (final f in j['figures'] as List? ?? const [])
      (
        quadrant: (f as Map)['q']! as int,
        axis: PlateAxis.values.byName(f['axis']! as String),
      ),
  ],
  response: j['response'] as int?,
  tapped: {for (final q in j['tapped'] as List? ?? const []) q as int},
  timedOut: j['timedOut'] as bool? ?? false,
  rtMs: j['rtMs'] as int? ?? 0,
);

Map<String, Object?> trialToJson(Trial t) => {
  'level': t.level,
  'stimulus': t.stimulus,
  'response': t.response,
  'correct': t.correct,
  'rtMs': t.rtMs,
  'choices': t.choices,
  'practice': t.practice,
  'control': t.control,
  'afterPause': t.afterPause,
};

Trial trialFromJson(Map<Object?, Object?> j) => Trial(
  level: j['level']! as int,
  stimulus: j['stimulus']! as String,
  response: j['response'] as String?,
  correct: j['correct']! as bool,
  rtMs: j['rtMs']! as int,
  choices: j['choices'] as int?,
  practice: j['practice'] as bool? ?? false,
  control: j['control'] as bool? ?? false,
  afterPause: j['afterPause'] as bool? ?? false,
);

double? _d(Object? v) => (v as num?)?.toDouble();

SessionResult sessionFromJson(Map<String, Object?> j) {
  final version = j['v'] as int? ?? 1;
  if (version > sessionSchemaVersion) {
    throw FormatException('Versión de sesión no soportada: $version');
  }
  final v1 = version == 1;
  final s = SessionResult(
    code: j['code']! as String,
    date: DateTime.parse(j['date']! as String),
    requiredStages: v1
        ? v1RequiredStages
        : {
            for (final name in j['requiredStages']! as List)
              SessionStage.values.byName(name as String),
          },
  );
  if (j['questionnaire'] case final Map<String, Object?> q) {
    s.questionnaire = questionnaireResult(
      ageRange: AgeRange.values.byName(q['ageRange']! as String),
      wearsCorrection: q['wearsCorrection']! as bool,
      correctionOn: q['correctionOn'] as bool?,
      answers: [
        for (final a in q['answers']! as List)
          (
            frequency: CvsqFrequency.values.singleWhere(
              (f) => f.code == (a as Map)['f'],
            ),
            intensity: switch ((a as Map)['i']) {
              final int c => CvsqIntensity.values.singleWhere(
                (i) => i.code == c,
              ),
              _ => null,
            },
          ),
      ],
    );
  }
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
    s.acuity[eye] = v1
        // v1: última línea aprobada en décimas; null = peor que 1,0.
        ? AcuityResult(
            eye: eye,
            logMarCenti: switch (a['logMarTenths']) {
              final int t => t * 10,
              _ => null,
            },
            faceLost: a['faceLost'] as bool? ?? false,
            distancePauses: a['distancePauses'] as int? ?? 0,
          )
        : AcuityResult(
            eye: eye,
            logMarCenti: a['logMarCenti'] as int?,
            ciLowCenti: a['ciLowCenti'] as int?,
            ciHighCenti: a['ciHighCenti'] as int?,
            catchFailed: a['catchFailed'] as int? ?? 0,
            faceLost: a['faceLost'] as bool? ?? false,
            distancePauses: a['distancePauses'] as int? ?? 0,
            screenLimited: a['screenLimited'] as bool? ?? false,
            durationMs: a['durationMs'] as int?,
            trials: [
              for (final t in a['trials'] as List? ?? const [])
                trialFromJson(t as Map),
            ],
          );
  }
  for (final MapEntry(:key, :value)
      in (j['refraction'] as Map? ?? {}).entries) {
    final eye = Eye.values.byName(key as String);
    final r = value as Map;
    s.refraction[eye] = version < 3
        // Una sola presentación: la hora del dial sin rotar y una respuesta.
        ? refractionResult(
            eye,
            dialMeridians: [
              switch (r['dialClockHour']) {
                final int h => dialMeridianDeg(h, 0),
                _ => null,
              },
            ],
            duochromeAnswers: [
              DuochromeAnswer.values.byName(r['duochrome']! as String),
            ],
            stimulusVersion: 1,
          )
        : refractionResult(
            eye,
            dialMeridians: [
              for (final m in r['dialMeridians']! as List) m as int?,
            ],
            duochromeAnswers: [
              for (final a in r['duochromeAnswers']! as List)
                DuochromeAnswer.values.byName(a as String),
            ],
            stimulusVersion: r['stimulusVersion'] as int? ?? 1,
            dialLineArcmin: (r['dialLineArcmin'] as num?)?.toDouble(),
            dialDiameterMm: (r['dialDiameterMm'] as num?)?.toDouble(),
          );
  }
  for (final MapEntry(:key, :value) in (j['contrast'] as Map? ?? {}).entries) {
    final eye = Eye.values.byName(key as String);
    final c = value as Map;
    s.contrast[eye] = ContrastResult(
      eye: eye,
      logCsCenti: c['logCsCenti'] as int?,
      ceilingLogCsCenti: c['ceilingLogCsCenti']! as int,
      atCeiling: c['atCeiling'] as bool? ?? false,
      distancePauses: c['distancePauses'] as int? ?? 0,
      faceLost: c['faceLost'] as bool? ?? false,
      durationMs: c['durationMs'] as int?,
      trials: [
        for (final t in c['trials'] as List? ?? const [])
          trialFromJson(t as Map),
      ],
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
      severity: switch (c['severity']) {
        final String t => ColorSeverity.values.byName(t),
        _ => null,
      },
      outcome: switch (c['outcome']) {
        final String t => ColorOutcome.values.byName(t),
        _ => null,
      },
      cct: switch (c['cct']) {
        {'protan': final int p, 'deutan': final int d, 'tritan': final int t} =>
          CctThresholds(protan: p, deutan: d, tritan: t),
        _ => null,
      },
      cctType: switch (c['cctType']) {
        final String t => ColorType.values.byName(t),
        _ => null,
      },
      cctControls: c['cctControls'] as int? ?? 0,
      cctControlsFailed: c['cctControlsFailed'] as int? ?? 0,
      plateScores: switch (c['plates']) {
        final Map<String, Object?> m => {
          for (final MapEntry(:key, :value) in m.entries)
            if (value case [final int correct, final int total])
              ColorPlateGroup.values.byName(key): (
                correct: correct,
                total: total,
              ),
        },
        _ => const {},
      },
      records: [
        for (final r in c['records'] as List? ?? const [])
          plateRecordFromJson(r as Map),
      ],
    );
  }
  return s;
}
