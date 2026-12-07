import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/models.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';

/// Las fuentes estándar del PDF solo cubren Latin-1.
String _latin1(String s) => s
    .replaceAll('–', '-')
    .replaceAll('—', '-')
    .replaceAll('…', '...')
    .replaceAll('≥', '>=')
    .replaceAll('≤', '<=');

pw.Widget _t(String s, {pw.TextStyle? style}) =>
    pw.Text(_latin1(s), style: style);

/// Reporte de una página para el estudiante.
Future<Uint8List> buildReportPdf(SessionResult s) {
  final i = interpret(s);
  final doc = pw.Document(title: 'Eye Manager ${s.code}');
  final bold = pw.TextStyle(fontWeight: pw.FontWeight.bold);
  final small = const pw.TextStyle(fontSize: 9, color: PdfColors.grey700);
  final c = s.calibration;

  pw.Widget section(String title) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 12, bottom: 4),
    child: _t(title, style: bold.copyWith(fontSize: 13)),
  );

  pw.Widget table(List<List<String>> rows) => pw.TableHelper.fromTextArray(
    data: [
      for (final r in rows) [for (final v in r) _latin1(v)],
    ],
    headerStyle: bold.copyWith(fontSize: 10),
    cellStyle: const pw.TextStyle(fontSize: 10),
    headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
    cellAlignment: pw.Alignment.centerLeft,
  );

  final reasons = recommendationReasons(i);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          _t(
            'Eye Manager - Reporte de tamizaje visual',
            style: bold.copyWith(fontSize: 18),
          ),
          _t('Código anónimo: ${s.code}    Fecha: ${formatDate(s.date)}'),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey600),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                _t(
                  'Recomendación: ${recommendationLabel(i)}',
                  style: bold.copyWith(fontSize: 14),
                ),
                _t(i.headline),
                for (final r in i.valid ? reasons : const <String>[])
                  _t('- $r'),
                for (final n in i.valid ? recommendationNotes(i) : const [])
                  _t('- Nota. $n'),
                for (final r in i.invalidReasons) _t('- ${r.message}'),
                _t('Confiabilidad de las respuestas: ${i.reliability.label}'),
              ],
            ),
          ),
          section('Agudeza y refracción (40 cm)'),
          table([
            ['', 'Ojo derecho', 'Ojo izquierdo'],
            [
              'LogMAR',
              for (final e in Eye.values)
                s.acuity[e] == null ? '-' : logMar(s.acuity[e]!.logMarCenti),
            ],
            [
              'Snellen',
              for (final e in Eye.values)
                s.acuity[e] == null ? '-' : snellen(s.acuity[e]!.logMarCenti),
            ],
            ['Resultado', for (final e in Eye.values) eyeHeadline(i.eyes[e]!)],
            [
              'Dial astigmático',
              for (final e in Eye.values) dialText(s.refraction[e]),
            ],
            [
              duochromeLabel,
              for (final e in Eye.values) duochromeText(s.refraction[e]),
            ],
          ]),
          _t(
            'Dial y duocromática: datos orientativos, sin validación en '
            'pantalla; no cambian la recomendación.',
            style: small,
          ),
          if (i.interocularCenti case final d?)
            _t(
              'Diferencia entre ojos: ${logMar(d)} LogMAR '
              '(se deriva desde 0,2).',
            ),
          section('Visión del color'),
          if (s.color case final col?) ...[
            _t(
              'Láminas acertadas: ${col.correct} de ${col.total}'
              '${col.timeouts > 0 ? ' (${col.timeouts} sin respuesta a tiempo)' : ''}',
            ),
            if (i.color case final f?) _t(colorHeadline(f)),
            if (i.color?.type case final t?) _t(typeLabel(t)),
            if (i.color?.severity case final sv?) _t(severityLabel(sv)),
          ] else
            _t('Prueba no realizada'),
          section('Síntomas al usar pantallas (CVS-Q)'),
          if (s.questionnaire case final q?) ...[
            _t('${cvsqHeadline(q)}. ${cvsqScoreText(q)}.'),
            if (q.positive)
              for (final a in cvsqAdvice) _t('- $a', style: small),
          ] else
            _t('No realizado'),
          section('Condiciones de la prueba'),
          table([
            ['Distancia', 'Luz ambiental', 'Brillo solicitado'],
            [
              c?.distanceCm == null
                  ? 'Sin dato'
                  : '${Protocol.shownCm(c!.distanceCm!, 1)} cm',
              c?.lux == null
                  ? 'Sin dato'
                  : '${Protocol.shownLux(c!.lux!, 1)} lx',
              c?.brightness == null
                  ? 'Sin dato'
                  : '${(c!.brightness! * 100).round()} %',
            ],
          ]),
          if (i.warnings.isNotEmpty) ...[
            section('Advertencias'),
            for (final w in i.warnings) _t('- $w', style: small),
          ],
          section('Limitaciones'),
          for (final l in i.limitations) _t('- $l', style: small),
          pw.Spacer(),
          _t(
            'Es una orientación, no un diagnóstico. No reemplaza el examen de '
            'un optómetra u oftalmólogo.',
            style: bold.copyWith(fontSize: 10),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}
