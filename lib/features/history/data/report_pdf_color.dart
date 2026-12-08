/// Secciones de color del reporte PDF: resumen para el estudiante (página 1)
/// y análisis por eje para el investigador (página 2).
library;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/models.dart';
import '../../color_vision/domain/color_profile.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';
import 'report_pdf.dart';

const _axisNames = {
  PlateAxis.protan: 'Protán (rojo)',
  PlateAxis.deutan: 'Deután (verde)',
  PlateAxis.tritan: 'Tritán (azul-amarillo)',
};

const _axes = [PlateAxis.protan, PlateAxis.deutan, PlateAxis.tritan];

String _typeName(ColorProfileType t) => switch (t) {
  ColorProfileType.none => 'Sin señales',
  ColorProfileType.protan => 'Protán (rojo)',
  ColorProfileType.deutan => 'Deután (verde)',
  ColorProfileType.redGreenUntyped => 'Rojo-verde sin tipo definido',
  ColorProfileType.tritan => 'Tritán (azul-amarillo)',
  ColorProfileType.mixed => 'Mixto (rojo-verde y azul-amarillo)',
};

/// Página 1: resumen de color para el estudiante.
List<pw.Widget> colorSummaryWidgets(SessionResult s, Interpretation i) {
  final col = s.color;
  if (col == null) {
    return [pdfText('Prueba no realizada', style: PdfStyles.body)];
  }
  final p = colorProfileOf(col);
  if (p == null) return _oldSummary(col, i);
  return [
    if (i.showsClassification) ...[
      if (i.color case final f?)
        pdfText(
          colorHeadline(f),
          style: PdfStyles.bold.copyWith(fontSize: 10.5),
        ),
      pdfText(colorProfileSummary(p), style: PdfStyles.body),
    ] else
      pdfText(
        'Resultado no válido: el análisis de color solo es informativo y '
        'está en la página 2.',
        style: PdfStyles.body,
      ),
    pdfText(
      'Láminas con números: ${p.screeningCorrect} de ${p.screeningTotal}. '
      'Figuras de color vistas: ${col.correct - p.screeningCorrect} de '
      '${col.total - p.screeningTotal}.',
      style: PdfStyles.small,
    ),
  ];
}

List<pw.Widget> _oldSummary(ColorResult col, Interpretation i) => [
  pdfText(
    'Láminas acertadas: ${col.correct} de ${col.total}'
    '${col.timeouts > 0 ? ' (${col.timeouts} sin respuesta a tiempo)' : ''}',
    style: PdfStyles.body,
  ),
  if (i.showsClassification) ...[
    if (i.color case final f?) pdfText(colorHeadline(f), style: PdfStyles.body),
    if (i.color?.type case final t?)
      pdfText(typeLabel(t), style: PdfStyles.body),
    if (i.color?.severity case final sv?)
      pdfText(severityLabel(sv), style: PdfStyles.body),
  ],
];

/// Página 2: análisis técnico de color por eje.
List<pw.Widget> colorTechnicalWidgets(SessionResult s, Interpretation i) {
  final col = s.color;
  final p = col == null ? null : colorProfileOf(col);
  if (col == null || p == null) return const [];
  const sub = pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold);
  return [
    PdfStyles.section(
      'Análisis del posible tipo de dificultad con los colores',
    ),
    _verdict(p, conclusive: i.valid && p.reliable),
    if (!i.valid)
      pdfText(
        'Sesión no válida: estos datos son solo informativos.',
        style: PdfStyles.small,
      )
    else if (!p.reliable)
      pdfText(
        'Respuestas poco confiables: el tipo y el grado no se informan; '
        'conviene repetir la prueba.',
        style: PdfStyles.small,
      ),
    pw.SizedBox(height: 6),
    pdfText(
      '1. Índice de error por eje (0 = vio todas las figuras; 100 = no vio '
      'ninguna; los fallos en figuras más saturadas pesan más)',
      style: sub,
    ),
    pw.SizedBox(height: 3),
    for (final a in _axes) _bar(a, p.errorIndex[a] ?? 0),
    pdfText(
      'Franja gris: esperado en visión normal (menos de '
      '${ColorProfileRules.deficitIndex}). Desde '
      '${ColorProfileRules.deficitIndex} hay señal rojo-verde; el tritán '
      'exige ${ColorProfileRules.tritanIndex} o más.',
      style: PdfStyles.small,
    ),
    pw.SizedBox(height: 6),
    pdfText(
      '2. Escalera de saturación: figuras vistas por nivel (nivel 1 = la más '
      "tenue; entre paréntesis, la saturación Δu'v')",
      style: sub,
    ),
    pw.SizedBox(height: 3),
    _ladderTable(p),
    pdfText(
      'Umbral = nivel más saturado con fallos (se exigen 2 o más fallos en el '
      'eje). El nivel 5 rojo-verde queda en 0,082 y no en 0,090 por la gama '
      'de colores de la pantalla. Grado (adaptado del HRR): leve si solo falla L1-L2, moderado '
      'desde L3 (T2), fuerte desde L4 (T4).',
      style: PdfStyles.small,
    ),
    pw.SizedBox(height: 6),
    pdfText('3. Cómo se decidió', style: sub),
    for (final r in p.reasons) pdfText('- $r', style: PdfStyles.small),
    pw.SizedBox(height: 4),
    PdfStyles.table([
      [
        'Cribado con números',
        'Lecturas alternativas',
        'Respuestas en láminas vacías',
        'Controles no vistos',
        'Saltos en la escalera',
        'Toques sin figura',
      ],
      [
        '${p.screeningCorrect} de ${p.screeningTotal}',
        '${p.alternativeReads}',
        '${p.blankResponses}',
        '${p.controlMisses}',
        '${p.inconsistencies}',
        '${p.falseTaps}',
      ],
    ], fontSize: 8.5),
    pdfText(
      'Calidad de las respuestas: '
      '${p.reliable ? 'confiable' : 'poco confiable, conviene repetir'}. '
      'Una lectura alternativa (ver otro número en una lámina de '
      'transformación) es típica de la dificultad rojo-verde.',
      style: PdfStyles.small,
    ),
    pdfText(
      'Cribado, no diagnóstico. El tipo y el grado se infieren de láminas '
      'digitales en una pantalla no calibrada; la confirmación requiere '
      'anomaloscopio o pruebas como HRR o CAD. No usar con fines '
      'ocupacionales.',
      style: PdfStyles.small.copyWith(fontWeight: pw.FontWeight.bold),
    ),
  ];
}

pw.Widget _verdict(ColorProfile p, {required bool conclusive}) => pw.Container(
  padding: const pw.EdgeInsets.all(6),
  decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey600)),
  child: pw.Row(
    children: [
      pw.Expanded(
        flex: 3,
        child: pdfText(
          conclusive
              ? 'Posible tipo: ${_typeName(p.type)}'
              : 'No concluyente (solo informativo)',
          style: PdfStyles.bold.copyWith(fontSize: 10.5),
        ),
      ),
      pw.Expanded(
        flex: 2,
        child: pdfText(
          'Grado: ${!conclusive || p.grade == null ? '-' : gradeLabel(p.grade!)}',
          style: PdfStyles.body,
        ),
      ),
      pw.Expanded(
        flex: 2,
        child: pdfText(
          'Confianza: ${conclusive ? confidenceLabel(p.confidence) : '-'}',
          style: PdfStyles.body,
        ),
      ),
      pw.Expanded(
        flex: 2,
        child: pdfText(
          'Discordancias P/D: ${p.protanOnlyMisses} / ${p.deutanOnlyMisses}',
          style: PdfStyles.body,
        ),
      ),
    ],
  ),
);

const double _barWidth = 300;
const double _barHeight = 11;

/// Barra horizontal del índice, con la franja normal en gris claro y la
/// marca del corte. El valor va siempre escrito: no depende del color.
pw.Widget _bar(PlateAxis a, int value) {
  const cut = ColorProfileRules.deficitIndex / 100 * _barWidth;
  final filled = value.clamp(0, 100) / 100 * _barWidth;
  return pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 3),
    child: pw.Row(
      children: [
        pw.SizedBox(
          width: 110,
          child: pdfText(
            _axisNames[a]!,
            style: const pw.TextStyle(fontSize: 9),
          ),
        ),
        pw.Container(
          width: _barWidth,
          height: _barHeight,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey500, width: 0.5),
          ),
          child: pw.Stack(
            children: [
              pw.Container(
                width: cut,
                height: _barHeight,
                color: PdfColors.grey200,
              ),
              pw.Container(
                width: filled,
                height: _barHeight,
                color: value >= ColorProfileRules.deficitIndex
                    ? PdfColors.grey800
                    : PdfColors.grey500,
              ),
              pw.Positioned(
                left: cut,
                top: 0,
                child: pw.Container(
                  width: 0.8,
                  height: _barHeight,
                  color: PdfColors.black,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 6),
        pdfText('$value', style: PdfStyles.bold.copyWith(fontSize: 9)),
      ],
    ),
  );
}

pw.Widget _ladderTable(ColorProfile p) {
  final maxLevel = [
    for (final a in _axes)
      for (final st in p.ladder[a] ?? const <AxisStep>[]) st.level,
  ].fold(0, (m, l) => l > m ? l : m);
  pw.Widget cell(String text, {bool header = false, bool miss = false}) =>
      pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 2),
        color: header
            ? PdfColors.grey200
            : miss
            ? PdfColors.grey400
            : null,
        child: pdfText(
          text,
          style: pw.TextStyle(
            fontSize: 8,
            fontWeight: header || miss ? pw.FontWeight.bold : null,
          ),
        ),
      );
  String threshold(PlateAxis a) => switch (p.thresholdLevel[a]) {
    null => 'ninguno',
    final l => '${a == PlateAxis.tritan ? 'T' : 'L'}$l',
  };
  pw.Widget stepCell(PlateAxis a, int level) {
    final steps = [
      for (final st in p.ladder[a] ?? const <AxisStep>[])
        if (st.level == level) st,
    ];
    if (steps.isEmpty) return cell('-');
    final seen = [for (final st in steps) ...st.seen];
    final ok = seen.where((v) => v).length;
    final delta = steps.first.deltaUv.toStringAsFixed(3).replaceAll('.', ',');
    return cell('$ok/${seen.length} ($delta)', miss: ok < seen.length);
  }

  return pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.5),
    columnWidths: {0: const pw.FixedColumnWidth(105)},
    children: [
      pw.TableRow(
        children: [
          cell('Eje', header: true),
          for (var l = 1; l <= maxLevel; l++) cell('Nivel $l', header: true),
          cell('Umbral', header: true),
        ],
      ),
      for (final a in _axes)
        pw.TableRow(
          children: [
            cell(_axisNames[a]!),
            for (var l = 1; l <= maxLevel; l++) stepCell(a, l),
            cell(threshold(a)),
          ],
        ),
    ],
  );
}
