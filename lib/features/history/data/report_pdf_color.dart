/// Secciones de color del reporte PDF.
library;

import 'package:pdf/widgets.dart' as pw;

import '../../../core/models.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';
import 'report_pdf.dart';

/// Página 1: resumen de color para el estudiante.
List<pw.Widget> colorSummaryWidgets(SessionResult s, Interpretation i) {
  final col = s.color;
  if (col == null) {
    return [pdfText('Prueba no realizada', style: PdfStyles.body)];
  }
  return [
    pdfText(
      'Aciertos: ${col.correct} de ${col.total}'
      '${col.timeouts > 0 ? ' (${col.timeouts} sin respuesta a tiempo)' : ''}',
      style: PdfStyles.body,
    ),
    if (i.showsClassification) ...[
      if (i.color case final f?)
        pdfText(colorHeadline(f), style: PdfStyles.body),
      if (i.color?.type case final t?)
        pdfText(typeLabel(t), style: PdfStyles.body),
      if (i.color?.severity case final sv?)
        pdfText(severityLabel(sv), style: PdfStyles.body),
    ],
  ];
}

/// Página 2: análisis técnico de color.
List<pw.Widget> colorTechnicalWidgets(SessionResult s, Interpretation i) => [];
