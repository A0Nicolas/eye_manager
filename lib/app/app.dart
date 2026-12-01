import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../features/history/data/exporter.dart';
import '../features/history/data/session_repository.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/home_screen.dart';
import 'session_flow.dart';

class EyeManagerApp extends StatelessWidget {
  EyeManagerApp({super.key, SessionRepository? repository})
    : repository = repository ?? SqliteSessionRepository();

  /// Historial local de evaluaciones.
  final SessionRepository repository;
  static const _exporter = ReportExporter();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Eye Manager',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: Builder(
      builder: (context) => HomeScreen(
        onStart: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                SessionFlow(repository: repository, exporter: _exporter),
          ),
        ),
        onHistory: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                HistoryScreen(repository: repository, exporter: _exporter),
          ),
        ),
      ),
    ),
  );
}
