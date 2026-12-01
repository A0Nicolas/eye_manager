import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';
import '../../result/presentation/result_screen.dart';
import '../data/exporter.dart';
import '../data/session_repository.dart';

/// Evaluaciones guardadas en el teléfono, con exportación a CSV.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.repository,
    this.exporter = const ReportExporter(),
  });
  final SessionRepository repository;
  final ReportExporter exporter;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<SessionResult>? _sessions;
  bool _error = false;
  bool _exporting = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final all = await widget.repository.all();
      if (mounted) {
        setState(() {
          _sessions = all;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _snack(String text) =>
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(text)));

  Future<void> _exportCsv(List<SessionResult> sessions) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      await widget.exporter.shareCsv(sessions);
    } catch (_) {
      if (mounted) _snack('No se pudo exportar el CSV.');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete(SessionResult s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar esta evaluación?'),
        content: Text('Se eliminará ${s.code} del historial.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.repository.delete(s.code);
    } catch (_) {
      if (mounted) _snack('No se pudo borrar.');
    }
    if (mounted) await _reload();
  }

  void _open(SessionResult s) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => ResultScreen(
        session: s,
        fromHistory: true,
        saveState: SaveState.saved,
        onSharePdf: () => widget.exporter.sharePdf(s),
        onRestart: () => Navigator.of(context).pop(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Historial')),
    body: Builder(
      builder: (context) {
        if (_error) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: NoticeBanner(
              kind: StatusKind.error,
              message: 'No se pudo leer el historial.',
            ),
          );
        }
        final sessions = _sessions;
        if (sessions == null) {
          return const Center(child: CircularProgressIndicator());
        }
        if (sessions.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: NoticeBanner(
              message: 'Todavía no hay evaluaciones guardadas.',
            ),
          );
        }
        return LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, k) => _SessionTile(
                    sessions[k],
                    onOpen: () => _open(sessions[k]),
                    onDelete: () => _delete(sessions[k]),
                  ),
                ),
              ),
              ActionFooter(
                maxHeight: box.maxHeight * 0.4,
                child: PrimaryButton(
                  label: _exporting
                      ? 'Exportando…'
                      : 'Exportar ${sessions.length} a CSV',
                  icon: Icons.table_view_rounded,
                  onPressed: _exporting ? null : () => _exportCsv(sessions),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _SessionTile extends StatelessWidget {
  const _SessionTile(this.s, {required this.onOpen, required this.onDelete});
  final SessionResult s;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final i = interpret(s);
    final kind = !i.valid
        ? StatusKind.neutral
        : switch (i.recommendation) {
            Recommendation.refer => StatusKind.warning,
            Recommendation.repeat => StatusKind.info,
            Recommendation.noFindings => StatusKind.ok,
          };
    return AppCard(
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          onTap: onOpen,
          leading: Icon(kind.icon),
          title: Text('${formatDate(s.date)} · ${s.code}'),
          subtitle: Text(
            '${recommendationLabel(i)} · confiabilidad '
            '${i.reliability.label.toLowerCase()}',
          ),
          trailing: IconButton(
            tooltip: 'Borrar',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: onDelete,
          ),
        ),
      ),
    );
  }
}
