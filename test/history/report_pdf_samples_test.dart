// PDF de muestra con observadores simulados (fase 3).
//
// Siempre comprueba que cada caso genera un PDF. Para guardarlos en disco:
//   PDF_MUESTRA=D:/LECTURA/FLUTTER01/documentacion/pdf_muestra flutter test test/history/report_pdf_samples_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/color_vision/domain/color_exam.dart';
import 'package:eye_manager/features/color_vision/domain/color_math.dart';
import 'package:eye_manager/features/color_vision/domain/color_profile.dart';
import 'package:eye_manager/features/history/data/report_pdf.dart';
import 'package:eye_manager/features/history/data/session_csv.dart';
import 'package:eye_manager/features/sync/domain/session_upload.dart';
import 'package:eye_manager/features/interpretation/domain/interpretation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../color_vision/support/observers.dart';
import '../interpretation/session_fixture.dart' show questionnaire;

SessionResult _session({
  required String code,
  required ColorResult color,
  int csRight = 180,
  int csLeft = 180,
  int acuity = 0,
}) {
  final s = SessionResult(code: code, date: DateTime(2026, 12, 8, 9, 30))
    ..questionnaire = questionnaire(often: 2)
    ..calibration = const CalibrationResult(distanceCm: 40.2, brightness: 1)
    ..color = color;
  for (final e in Eye.values) {
    s.acuity[e] = AcuityResult(eye: e, logMarCenti: acuity);
    final cs = e == Eye.right ? csRight : csLeft;
    s.contrast[e] = ContrastResult(
      eye: e,
      logCsCenti: cs,
      ceilingLogCsCenti: 195,
      atCeiling: cs == 195,
      trials: [
        for (var l = 60; l <= cs + 15 && l <= 195; l += 15)
          for (var k = 0; k < 4; k++)
            Trial(
              level: l,
              stimulus: 'up',
              response: l <= cs || k > 1 ? 'up' : null,
              correct: l <= cs || k > 1,
              rtMs: 1200,
            ),
      ],
    );
  }
  return s;
}

/// Respuestas poco confiables: toca cuadrantes en las láminas en blanco.
ColorResult _unreliable() {
  final base = simulatedColorResult(vision: Vision.protan, seed: 2);
  return colorResultOf([
    for (final r in base.records)
      r.kind == PlateRecordKind.blank
          ? PlateRecord(kind: r.kind, tapped: const {0, 2}, rtMs: 900)
          : r,
  ]);
}

final _cases = {
  'EM-NORMAL': _session(
    code: 'EM-NORMAL',
    color: simulatedColorResult(vision: Vision.normal),
    csRight: 195,
    csLeft: 180,
  ),
  'EM-PROTAN': _session(
    code: 'EM-PROTAN',
    color: simulatedColorResult(vision: Vision.protan),
  ),
  'EM-DEUTAN': _session(
    code: 'EM-DEUTAN',
    color: simulatedColorResult(vision: Vision.deutan, severity: 0.8),
  ),
  'EM-DEUTLEVE': _session(
    code: 'EM-DEUTLEVE',
    color: simulatedColorResult(vision: Vision.deutan, severity: 0.5),
  ),
  'EM-TRITAN': _session(
    code: 'EM-TRITAN',
    color: simulatedColorResult(vision: Vision.tritan),
  ),
  'EM-POCOFIABLE': _session(code: 'EM-POCOFIABLE', color: _unreliable()),
  'EM-CONTRASTE': _session(
    code: 'EM-CONTRASTE',
    color: simulatedColorResult(vision: Vision.normal, seed: 1),
    csRight: 135,
    csLeft: 150,
  ),
};

void main() {
  final out = Platform.environment['PDF_MUESTRA'];

  for (final MapEntry(key: code, value: s) in _cases.entries) {
    test('PDF de muestra $code', () async {
      final bytes = await buildReportPdf(s);
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      // Al menos 2 páginas: resumen y detalle técnico.
      final pages = RegExp(r'/Type\s*/Page[^s]')
          .allMatches(latin1.decode(bytes));
      expect(pages.length, greaterThanOrEqualTo(2));
      if (out != null) {
        Directory(out).createSync(recursive: true);
        File('$out/eye_manager_$code.pdf').writeAsBytesSync(bytes);
      }
    });
  }

  test('tipos esperados en las muestras', () {
    ColorProfileType type(String c) => colorProfileOf(_cases[c]!.color!)!.type;
    expect(type('EM-NORMAL'), ColorProfileType.none);
    expect(type('EM-PROTAN'), ColorProfileType.protan);
    expect(type('EM-TRITAN'), ColorProfileType.tritan);
    for (final c in ['EM-PROTAN', 'EM-DEUTAN', 'EM-TRITAN']) {
      expect(
        interpret(_cases[c]!).recommendation,
        Recommendation.refer,
        reason: c,
      );
    }
    expect(
      interpret(_cases['EM-NORMAL']!).recommendation,
      Recommendation.noFindings,
    );
    final unreliable = colorProfileOf(_cases['EM-POCOFIABLE']!.color!)!;
    expect(unreliable.reliable, isFalse);
    expect(colorProfileSummary(unreliable), isNot(contains('protán')));
    expect(
      interpret(_cases['EM-POCOFIABLE']!).recommendation,
      Recommendation.repeat,
    );
    final contrast = interpret(_cases['EM-CONTRASTE']!);
    expect(contrast.recommendation, Recommendation.refer);
    expect(contrast.eyes[Eye.left]!.contrast, ContrastStatus.doubtful);
  });

  test('CSV con el perfil de color por eje', () {
    final row = Map.fromIterables(csvHeader, sessionRow(_cases['EM-PROTAN']!));
    expect(row['color_perfil_tipo'], 'protan');
    expect(row['iee_protan'], '100');
    expect(row['umbral_protan'], '5');
    expect(row['color_validez'], isNotEmpty);
    final old = Map.fromIterables(
      csvHeader,
      sessionRow(
        SessionResult(code: 'EM-OLD', date: DateTime(2026))
          ..color = const ColorResult(correct: 10, total: 12),
      ),
    );
    expect(old['color_perfil_tipo'], '');
  });

  test('el envío añade color.profile como espera el servidor', () {
    final payload = sessionUploadPayload(_cases['EM-DEUTAN']!);
    final profile = (payload['color']! as Map)['profile']! as Map;
    expect(profile['type'], 'deutan');
    expect(profile['confidence'], isA<String>());
    expect(
      (profile['errorIndex']! as Map).keys,
      unorderedEquals(['protan', 'deutan', 'tritan']),
    );
    expect(profile['reliable'], isA<bool>());
    expect(profile.containsKey('grade'), isTrue);
    // Sesión sin láminas registradas (antigua): no lleva perfil.
    final old = SessionResult(code: 'EM-OLD', date: DateTime(2026))
      ..color = const ColorResult(correct: 10, total: 12);
    expect(
      (sessionUploadPayload(old)['color']! as Map).containsKey('profile'),
      isFalse,
    );
    // Debe poder serializarse a JSON tal cual.
    expect(() => jsonEncode(payload), returnsNormally);
  });

  test('latin1Pdf cambia los símbolos que Helvetica no tiene', () {
    final out = latin1Pdf('≥ 1,95 · Δu′v′ − ✓ → …');
    expect(out.runes.every((c) => c <= 0xFF), isTrue);
    expect(out, contains('1,95'));
  });
}
