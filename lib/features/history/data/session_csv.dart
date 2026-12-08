/// Exportación CSV de sesiones (Dart puro). Una fila por sesión.
///
/// Separador coma, decimales con punto y UTF-8 con BOM para que Excel, R y
/// Python lo lean igual. Las columnas `clinico_*` van vacías: se llenan a mano
/// con el examen de referencia del piloto.
library;

import '../../color_vision/domain/color_profile.dart';
import '../../../core/models.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';

final csvHeader = List<String>.unmodifiable([
  'codigo',
  'fecha',
  'valida',
  'demo',
  'motivos_no_valida',
  'recomendacion',
  'confiabilidad',
  'distancia_cm',
  'luz_lx',
  'brillo',
  for (final e in ['od', 'oi']) ...[
    '${e}_logmar',
    '${e}_snellen',
    '${e}_estado',
    '${e}_senales_orientativas',
    '${e}_dial_eje',
    '${e}_dial_consistencia',
    '${e}_duo',
    '${e}_duo_consistencia',
    '${e}_pausas_distancia',
    '${e}_rostro_perdido',
    // Fase 3: sensibilidad al contraste (logCS; vacío si no se completó).
    '${e}_contraste_logcs',
    '${e}_contraste_estado',
    '${e}_contraste_en_techo',
    '${e}_contraste_pausas',
  ],
  'diferencia_interocular_logmar',
  'color_aciertos',
  'color_total',
  'color_sin_respuesta',
  'color_resultado',
  'color_tipo',
  'color_severidad',
  'color_perfil_tipo',
  'color_grado',
  'color_confianza',
  'iee_protan',
  'iee_deutan',
  'iee_tritan',
  'umbral_protan',
  'umbral_deutan',
  'umbral_tritan',
  'color_validez',
  'cvsq_puntaje',
  'cvsq_positivo',
  'edad_rango',
  'usa_lentes',
  'lentes_puestos',
  for (final e in ['od', 'oi']) ...[
    'clinico_${e}_esfera',
    'clinico_${e}_cilindro',
    'clinico_${e}_eje',
    'clinico_${e}_agudeza_logmar',
  ],
  'clinico_ishihara_impreso_aciertos',
  'observaciones',
]);

String _num(double? v, [int decimals = 1]) =>
    v == null ? '' : v.toStringAsFixed(decimals);

String _centi(int? c) => c == null ? '' : (c / 100).toStringAsFixed(2);

String _bool(bool b) => b ? '1' : '0';

/// Celdas de una sesión, en el orden de [csvHeader].
List<String> sessionRow(SessionResult s) {
  final i = interpret(s);
  final c = s.calibration;
  final recommendation = switch (i.recommendation) {
    Recommendation.refer => 'derivar',
    Recommendation.repeat => 'repetir',
    Recommendation.noFindings => 'sin_senales',
  };
  final row = [
    s.code,
    s.date.toIso8601String(),
    _bool(i.valid),
    _bool(c?.demo ?? false),
    i.invalidReasons.map((r) => r.name).join('|'),
    recommendation,
    i.reliability.name,
    _num(c?.distanceCm),
    _num(c?.lux),
    _num(c?.brightness, 2),
    for (final e in [Eye.right, Eye.left]) ...[
      // Peor que 1,0 se exporta como 1.1 para que la columna sea numérica.
      if (s.acuity[e] case final a?) _centi(a.worstCaseCenti) else '',
      if (s.acuity[e] case final a?) snellen(a.logMarCenti) else '',
      i.eyes[e]!.acuity.name,
      i.eyes[e]!.signs.map((x) => x.name).join('|'),
      '${s.refraction[e]?.axisDeg ?? ''}',
      '${s.refraction[e]?.dialConsistency ?? ''}',
      s.refraction[e]?.duochrome?.name ?? '',
      '${s.refraction[e]?.duoConsistency ?? ''}',
      '${s.acuity[e]?.distancePauses ?? ''}',
      if (s.acuity[e] case final a?) _bool(a.faceLost) else '',
      _centi(s.contrast[e]?.logCsCenti),
      i.eyes[e]!.contrast.name,
      if (s.contrast[e] case final c?) _bool(c.atCeiling) else '',
      '${s.contrast[e]?.distancePauses ?? ''}',
    ],
    _centi(i.interocularCenti),
    '${s.color?.correct ?? ''}',
    '${s.color?.total ?? ''}',
    '${s.color?.timeouts ?? ''}',
    i.color?.outcome.name ?? '',
    i.color?.type?.name ?? '',
    i.color?.severity?.name ?? '',
    ..._profileCells(s.color),
    '${s.questionnaire?.score ?? ''}',
    if (s.questionnaire case final q?) _bool(q.positive) else '',
    s.questionnaire?.ageRange.name ?? '',
    if (s.questionnaire case final q?) _bool(q.wearsCorrection) else '',
    if (s.questionnaire?.correctionOn case final on?) _bool(on) else '',
  ];
  return [...row, for (var k = row.length; k < csvHeader.length; k++) ''];
}

/// Perfil por eje de la escalera de saturación (vacío en sesiones viejas).
List<String> _profileCells(ColorResult? c) {
  final p = c == null ? null : colorProfileOf(c);
  if (p == null) return List.filled(10, '');
  const axes = [PlateAxis.protan, PlateAxis.deutan, PlateAxis.tritan];
  return [
    p.type.name,
    p.grade?.name ?? '',
    p.confidence.name,
    for (final a in axes) '${p.errorIndex[a] ?? 0}',
    for (final a in axes) '${p.thresholdLevel[a] ?? ''}',
    _bool(p.reliable),
  ];
}

String _escape(String v) =>
    v.contains(RegExp('[",\r\n]')) ? '"${v.replaceAll('"', '""')}"' : v;

/// CSV completo, con BOM y fin de línea CRLF (RFC 4180).
String sessionsToCsv(Iterable<SessionResult> sessions) {
  final lines = [
    csvHeader,
    for (final s in sessions) sessionRow(s),
  ].map((r) => r.map(_escape).join(','));
  return '﻿${lines.join('\r\n')}\r\n';
}
