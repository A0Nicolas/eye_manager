import 'package:material_ui/material_ui.dart';

import '../../../core/models.dart';
import '../../../design/design.dart';
import '../../interpretation/domain/interpretation.dart';
import '../../result/domain/report_text.dart';
import '../../result/presentation/result_screen.dart';
import '../../sync/data/sync_service.dart';
import '../data/exporter.dart';
import '../data/session_repository.dart';

/// Evaluaciones guardadas en el teléfono, con exportación a CSV y, con
/// cuenta, su estado de envío.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.repository,
    this.exporter = const ReportExporter(),
    this.sync,
  });
  final SessionRepository repository;
  final ReportExporter exporter;

  /// Envío al servidor; null = sin cuenta (la sincronización está
  /// desactivada y se avisa).
  final SyncService? sync;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<SessionRecord>? _records;
  bool _error = false;
  bool _exporting = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final all = await widget.repository.records();
      if (mounted) {
        setState(() {
          _records = all;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  /// Reemplaza el aviso anterior en vez de hacer cola.
  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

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

  Future<void> _retry() async {
    final sync = widget.sync;
    if (sync == null || _sending) return;
    setState(() => _sending = true);
    final report = await sync.syncPending();
    if (!mounted) return;
    setState(() => _sending = false);
    _snack(switch (report) {
      SyncReport(failed: 0, sent: 1) => 'Se envió 1 evaluación.',
      SyncReport(failed: 0, :final sent) => 'Se enviaron $sent evaluaciones.',
      SyncReport(:final error?) => error.message,
      _ => 'No se pudieron enviar todas. Inténtalo de nuevo.',
    });
    await _reload();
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
        final records = _records;
        if (records == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final sessions = [for (final r in records) r.session];
        final pending = records
            .where((r) => r.status == SyncStatus.pending)
            .length;
        final sync = widget.sync;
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
                  itemCount: sessions.length + 1,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, k) => k == 0
                      ? NoticeBanner(
                          icon: sync == null
                              ? Icons.smartphone_rounded
                              : Icons.cloud_outlined,
                          message: sync == null
                              ? 'Sin cuenta: las evaluaciones se guardan '
                                    'solo en este teléfono y no se envían.'
                              : pending == 0
                              ? 'Tus evaluaciones con cuenta ya están en el '
                                    'servidor del proyecto.'
                              : 'Hay $pending sin enviar. Se reintenta al '
                                    'abrir la app o con "Reintentar envío".',
                        )
                      : _SessionTile(
                          records[k - 1],
                          showSync: sync != null,
                          onOpen: () => _open(sessions[k - 1]),
                          onDelete: () => _delete(sessions[k - 1]),
                        ),
                ),
              ),
              ActionFooter(
                maxHeight: box.maxHeight * 0.4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (sync != null && pending > 0) ...[
                      SecondaryButton(
                        label: _sending ? 'Enviando…' : 'Reintentar envío',
                        icon: Icons.cloud_upload_rounded,
                        onPressed: _sending ? null : _retry,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    PrimaryButton(
                      label: _exporting
                          ? 'Exportando…'
                          : 'Exportar ${sessions.length} a CSV',
                      icon: Icons.table_view_rounded,
                      onPressed: _exporting ? null : () => _exportCsv(sessions),
                    ),
                  ],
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
  const _SessionTile(
    this.record, {
    required this.onOpen,
    required this.onDelete,
    required this.showSync,
  });
  final SessionRecord record;
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  final bool showSync;

  @override
  Widget build(BuildContext context) {
    final s = record.session;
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
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${recommendationLabel(i)} · confiabilidad '
                '${i.reliability.label.toLowerCase()}',
              ),
              if (showSync) ...[
                const SizedBox(height: AppSpacing.xs),
                SyncBadge(record.status),
              ],
            ],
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

/// Estado de envío: siempre icono y texto.
class SyncBadge extends StatelessWidget {
  const SyncBadge(this.status, {super.key});
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, label, color) = switch (status) {
      SyncStatus.synced => (
        Icons.cloud_done_rounded,
        'Enviado',
        AppColors.success,
      ),
      SyncStatus.pending => (
        Icons.schedule_rounded,
        'Pendiente',
        AppColors.warning,
      ),
      SyncStatus.localOnly => (
        Icons.smartphone_rounded,
        'Solo en el teléfono',
        AppColors.inkMuted,
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: AppText.label.copyWith(color: color)),
        ),
      ],
    );
  }
}
