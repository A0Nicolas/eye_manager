import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/history/data/exporter.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/history/presentation/history_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../interpretation/session_fixture.dart';

class FakeExporter extends ReportExporter {
  final pdfs = <String>[];
  final csvs = <int>[];

  @override
  Future<void> sharePdf(SessionResult s) async => pdfs.add(s.code);

  @override
  Future<void> shareCsv(List<SessionResult> sessions) async =>
      csvs.add(sessions.length);
}

Future<(MemorySessionRepository, FakeExporter)> pump(
  WidgetTester tester,
  List<SessionResult> sessions,
) async {
  final repo = MemorySessionRepository();
  for (final s in sessions) {
    await repo.save(s);
  }
  final exporter = FakeExporter();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: HistoryScreen(repository: repo, exporter: exporter),
    ),
  );
  await tester.pumpAndSettle();
  return (repo, exporter);
}

SessionResult at(String code, int day, {int? centi = 0}) {
  final s = session(centi: centi);
  return SessionResult(code: code, date: DateTime(2026, 12, day))
    ..questionnaire = s.questionnaire
    ..calibration = s.calibration
    ..acuity.addAll(s.acuity)
    ..refraction.addAll(s.refraction)
    ..contrast.addAll(s.contrast)
    ..color = s.color;
}

void main() {
  testWidgets('vacío', (tester) async {
    await pump(tester, []);
    expect(find.textContaining('Todavía no hay'), findsOneWidget);
  });

  testWidgets('lista, exporta CSV y abre un resultado', (tester) async {
    final (_, exporter) = await pump(tester, [
      at('EM-A', 1),
      at('EM-B', 2, centi: 60),
    ]);
    expect(find.textContaining('EM-A'), findsOneWidget);
    expect(find.textContaining('Derivar'), findsOneWidget);
    expect(find.textContaining('Sin señales'), findsOneWidget);

    await tester.tap(find.text('Exportar 2 a CSV'));
    await tester.pumpAndSettle();
    expect(exporter.csvs, [2]);

    await tester.tap(find.textContaining('EM-B'));
    await tester.pumpAndSettle();
    expect(find.text('Tu resultado'), findsOneWidget);
    expect(find.textContaining('Guardado en el historial'), findsOneWidget);
    await tester.tap(find.text('Compartir reporte PDF'));
    await tester.pumpAndSettle();
    expect(exporter.pdfs, ['EM-B']);

    // Volver no pide confirmación.
    await tester.tap(find.text('Volver'));
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsOneWidget);
  });

  testWidgets('borrar pide confirmación', (tester) async {
    final (repo, _) = await pump(tester, [at('EM-A', 1)]);
    await tester.tap(find.byTooltip('Borrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(await repo.all(), hasLength(1));

    await tester.tap(find.byTooltip('Borrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Borrar').last);
    await tester.pumpAndSettle();
    expect(await repo.all(), isEmpty);
    expect(find.textContaining('Todavía no hay'), findsOneWidget);
  });
}
