import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/models.dart';
import '../../contrast/domain/contrast.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';
import 'report_pdf_color.dart';

/// Las fuentes estándar del PDF solo cubren Latin-1.
String latin1Pdf(String s) => s
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('…', '...')
    .replaceAll('≥', '>=')
    .replaceAll('≤', '<=')
    .replaceAll('′', "'")
    .replaceAll('×', 'x')
    .replaceAll('±', '+/-')
    .replaceAll('Δ', 'Delta ')
    .replaceAll('−', '-')
    .replaceAll('→', '->')
    .replaceAll('✓', 'si')
    .replaceAll('✗', 'no')
    // Cualquier otro carácter fuera de Latin-1 se vería como un hueco.
    .replaceAll(RegExp('[^\x00-\xFF]'), '?');

pw.Widget pdfText(String s, {pw.TextStyle? style}) =>
    pw.Text(latin1Pdf(s), style: style);

/// Estilos compartidos por las dos páginas.
final class PdfStyles {
  static final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  static const small = pw.TextStyle(fontSize: 8, color: PdfColors.grey700);
  static const body = pw.TextStyle(fontSize: 10);

  static pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 8, bottom: 3),
    child: pdfText(title, style: bold.copyWith(fontSize: 12.5)),
  );

  static pw.Widget table(
    List<List<String>> rows, {
    Map<int, pw.TableColumnWidth>? widths,
    double fontSize = 9.5,
  }) => pw.TableHelper.fromTextArray(
    data: [
      for (final r in rows) [for (final v in r) latin1Pdf(v)],
    ],
    headerStyle: bold.copyWith(fontSize: fontSize),
    cellStyle: pw.TextStyle(fontSize: fontSize),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    cellAlignment: pw.Alignment.centerLeft,
    cellPadding: pw.EdgeInsets.symmetric(
      horizontal: 4,
      vertical: fontSize < 9 ? 1.5 : 3,
    ),
    columnWidths: widths,
  );
}

const _disclaimer =
    'Es una orientación, no un diagnóstico. No reemplaza el examen de un '
    'optómetra u oftalmólogo.';

/// Reporte de 2 páginas: la 1 para el estudiante y la 2 con el detalle
/// técnico para el investigador (fase 3, 07/12/2026).
Future<Uint8List> buildReportPdf(SessionResult s) {
  final i = interpret(s);
  final doc = pw.Document(title: 'Eye Manager ${s.code}');
  final page = PdfPageFormat.a4;
  const margin = pw.EdgeInsets.all(34);
  doc.addPage(
    pw.Page(pageFormat: page, margin: margin, build: (_) => _summaryPage(s, i)),
  );
  // El detalle puede ocupar más de una página: MultiPage lo reparte.
  doc.addPage(
    pw.MultiPage(
      pageFormat: page,
      margin: margin,
      footer: (_) =>
          pdfText(_disclaimer, style: PdfStyles.bold.copyWith(fontSize: 9)),
      build: (_) => _technicalPage(s, i),
    ),
  );
  return doc.save();
}

pw.Widget _header(SessionResult s, String subtitle) => pw.Column(
  crossAxisAlignment: pw.CrossAxisAlignment.start,
  children: [
    pdfText(
      'Eye Manager - $subtitle',
      style: PdfStyles.bold.copyWith(fontSize: 17),
    ),
    pdfText('Código anónimo: ${s.code}    Fecha: ${formatDate(s.date)}'),
  ],
);

pw.Widget _summaryPage(SessionResult s, Interpretation i) {
  final c = s.calibration;
  final reasons = recommendationReasons(i);
  final oldRefraction = s.refraction.isNotEmpty;
  final hasContrast = s.contrast.isNotEmpty;
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      _header(s, 'Reporte de tamizaje visual'),
      pw.SizedBox(height: 8),
      pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey600),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pdfText(
              'Recomendación: ${recommendationLabel(i)}',
              style: PdfStyles.bold.copyWith(fontSize: 14),
            ),
            pdfText(i.headline),
            for (final r in i.valid ? reasons : const <String>[])
              pdfText('- $r'),
            for (final n in i.valid ? recommendationNotes(i) : const [])
              pdfText('- Nota. $n', style: PdfStyles.small),
            for (final r in i.invalidReasons) pdfText('- ${r.message}'),
            pdfText('Confiabilidad de las respuestas: ${i.reliability.label}'),
          ],
        ),
      ),
      PdfStyles.section(
        hasContrast
            ? 'Agudeza y contraste (40 cm)'
            : 'Agudeza y refracción (40 cm)',
      ),
      PdfStyles.table([
        ['', 'Ojo derecho', 'Ojo izquierdo'],
        [
          'Agudeza (LogMAR)',
          for (final e in Eye.values)
            s.acuity[e] == null ? '-' : logMar(s.acuity[e]!.logMarCenti),
        ],
        [
          'Snellen',
          for (final e in Eye.values)
            s.acuity[e] == null ? '-' : snellen(s.acuity[e]!.logMarCenti),
        ],
        [
          'Resultado de agudeza',
          for (final e in Eye.values)
            i.showsClassification ? eyeHeadline(i.eyes[e]!) : '-',
        ],
        if (hasContrast) ...[
          [
            'Contraste (logCS)',
            for (final e in Eye.values)
              s.contrast[e] == null ? '-' : contrastValue(i.eyes[e]!),
          ],
          [
            'Resultado de contraste',
            for (final e in Eye.values)
              i.showsClassification ? contrastHeadline(i.eyes[e]!) : '-',
          ],
        ],
        if (oldRefraction) ...[
          [
            'Dial astigmático',
            for (final e in Eye.values) dialText(s.refraction[e]),
          ],
          [
            duochromeLabel,
            for (final e in Eye.values) duochromeText(s.refraction[e]),
          ],
        ],
      ]),
      if (hasContrast) pdfText(contrastReference, style: PdfStyles.small),
      if (oldRefraction)
        pdfText(
          'Dial y duocromática: datos orientativos, sin validación en '
          'pantalla; no cambian la recomendación.',
          style: PdfStyles.small,
        ),
      if (i.interocularCenti case final d?)
        pdfText(
          'Diferencia de agudeza entre ojos: ${logMar(d)} LogMAR (se deriva '
          'desde 0,2).',
          style: PdfStyles.body,
        ),
      PdfStyles.section('Visión del color'),
      ...colorSummaryWidgets(s, i),
      PdfStyles.section('Síntomas al usar pantallas (CVS-Q)'),
      if (s.questionnaire case final q?) ...[
        pdfText(
          '${cvsqHeadline(q)}. ${cvsqScoreText(q)}.',
          style: PdfStyles.body,
        ),
        if (q.positive)
          for (final a in cvsqAdvice) pdfText('- $a', style: PdfStyles.small),
      ] else
        pdfText('No realizado', style: PdfStyles.body),
      PdfStyles.section('Condiciones de la prueba'),
      PdfStyles.table([
        ['Distancia', if (c?.lux != null) 'Luz ambiental', 'Brillo solicitado'],
        [
          c?.distanceCm == null
              ? 'Sin dato'
              : '${Protocol.shownCm(c!.distanceCm!, 1)} cm',
          if (c?.lux case final lx?) '${Protocol.shownLux(lx, 1)} lx',
          c?.brightness == null
              ? 'Sin dato'
              : '${(c!.brightness! * 100).round()} %',
        ],
      ]),
      if (c != null && c.lux == null)
        pdfText(
          'La luz no se mide: evaluación en aula con iluminación controlada '
          'por el evaluador.',
          style: PdfStyles.small,
        ),
      if (i.warnings.isNotEmpty) ...[
        PdfStyles.section('Advertencias'),
        for (final w in i.warnings) pdfText('- $w', style: PdfStyles.small),
      ],
      PdfStyles.section('Limitaciones'),
      for (final l in studentLimitations)
        pdfText('- $l', style: PdfStyles.small),
      pw.Spacer(),
      pdfText(
        'En la página 2 está el detalle técnico de cada prueba.',
        style: PdfStyles.small,
      ),
      pdfText(_disclaimer, style: PdfStyles.bold.copyWith(fontSize: 10)),
    ],
  );
}

List<pw.Widget> _technicalPage(SessionResult s, Interpretation i) => [
  _header(s, 'Detalle técnico (para el investigador)'),
  ...colorTechnicalWidgets(s, i),
  if (s.contrast.isNotEmpty) ..._contrastDetail(s, i),
  PdfStyles.section('Limitaciones del método'),
  for (final l in i.limitations) pdfText('- $l', style: PdfStyles.small),
  PdfStyles.section('Fuentes'),
  pdfText(_sources(s), style: PdfStyles.small),
];

String _weber(int? centi) {
  if (centi == null) return '-';
  final w = contrastStimulus(centi).weberReal * 100;
  return '${w.toStringAsFixed(w < 10 ? 2 : 1).replaceAll('.', ',')} %';
}

List<pw.Widget> _contrastDetail(SessionResult s, Interpretation i) {
  String trials(ContrastResult? c) {
    if (c == null) return '-';
    final scored = c.trials.where((t) => !t.practice).toList();
    final ok = scored.where((t) => t.correct).length;
    return '$ok de ${scored.length}';
  }

  return [
    PdfStyles.section('Sensibilidad al contraste: detalle'),
    PdfStyles.table([
      ['', 'Ojo derecho', 'Ojo izquierdo'],
      [
        'Último nivel aprobado (logCS)',
        for (final e in Eye.values)
          s.contrast[e] == null ? '-' : contrastValue(i.eyes[e]!),
      ],
      [
        'Contraste Weber mostrado en ese nivel',
        for (final e in Eye.values) _weber(s.contrast[e]?.logCsCenti),
      ],
      [
        'Techo de la pantalla (logCS)',
        for (final e in Eye.values)
          s.contrast[e] == null ? '-' : logCs(s.contrast[e]!.ceilingLogCsCenti),
      ],
      [
        'Ensayos acertados (sin práctica)',
        for (final e in Eye.values) trials(s.contrast[e]),
      ],
      [
        'Pausas por distancia',
        for (final e in Eye.values) '${s.contrast[e]?.distancePauses ?? '-'}',
      ],
    ], fontSize: 8.5),
    pdfText(
      'C de Landolt de ${ContrastProtocol.sizeDeg.toStringAsFixed(2).replaceAll('.', ',')}° '
      'a 40 cm, oscura sobre blanco; niveles de 0,15 log; cada nivel se '
      'aprueba con 3 de 4 aciertos (azar 5 %, equivalente al 2 de 3 de '
      'Pelli-Robson). Deriva < 1,50 (Leat 1999); 1,50-1,64 solo nota.',
      style: PdfStyles.small,
    ),
  ];
}

String _sources(SessionResult s) => [
  'Agudeza: C de Landolt, puntuación letra a letra; derivación peor que '
      'LogMAR 0,3 (RACGP).',
  if (s.contrast.isNotEmpty)
    'Contraste: Pelli, Robson y Wilkins 1988; Elliott, Sanderson y Conkey 1990; Mäntyjärvi y '
        'Laitinen 2001; Leat, Legge y Bullimore 1999; bit-stealing de Tyler '
        '1997.',
  if (s.color?.records.isNotEmpty ?? false)
    'Color: escalera de saturación por eje del HRR 4.ª ed. (Bailey et al. '
        '2004; Cole et al. 2006); láminas de cribado y transformación de '
        'Ishihara (Kanehara); líneas de confusión de Smith y Pokorny; ruido '
        'de luminancia del Cambridge Colour Test (Regan 1994).',
  'Síntomas: CVS-Q (Seguí et al. 2015).',
].join(' ');
