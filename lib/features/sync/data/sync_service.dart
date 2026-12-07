import '../../../core/models.dart';
import '../../auth/domain/api_error.dart';
import '../../history/data/session_repository.dart';
import '../domain/session_upload.dart';
import 'session_uploader.dart';

/// Resultado de un intento de envío.
class SyncReport {
  const SyncReport({this.sent = 0, this.failed = 0, this.error});
  final int sent;
  final int failed;

  /// Último error, si hubo.
  final ApiException? error;

  bool get ok => failed == 0;
}

/// Cola de envío: manda las sesiones pendientes de la cuenta abierta y las
/// marca como enviadas. Es idempotente: el servidor reemplaza la sesión con
/// el mismo `code`, así que reintentar nunca duplica.
class SyncService {
  SyncService({
    required this.repository,
    required this.uploader,
    required this.userId,
  });

  final SessionRepository repository;
  final SessionUploader uploader;

  /// Usuario con la sesión abierta; null = nada que enviar.
  final Future<String?> Function() userId;

  Future<SyncReport>? _running;

  /// Envía todas las pendientes. Si ya hay un envío en curso, espera ese.
  Future<SyncReport> syncPending() =>
      _running ??= _syncPending().whenComplete(() => _running = null);

  Future<SyncReport> _syncPending() async {
    final id = await userId();
    if (id == null) return const SyncReport();
    var sent = 0;
    var failed = 0;
    ApiException? last;
    final pending = await repository.pendingSessions(id);
    for (final (k, s) in pending.indexed) {
      try {
        await _send(s);
        sent++;
      } on ApiException catch (e) {
        failed++;
        last = e;
        // Sin sesión o sin red no tiene sentido seguir con las demás.
        if (e.needsLogin || e.isTransient) {
          failed += pending.length - k - 1;
          break;
        }
      }
    }
    return SyncReport(sent: sent, failed: failed, error: last);
  }

  /// Intenta enviar una sesión recién guardada. Devuelve si llegó; si no,
  /// queda pendiente para el próximo intento.
  Future<bool> syncSession(SessionResult session) async {
    try {
      await _send(session);
      return true;
    } on ApiException {
      return false;
    }
  }

  Future<void> _send(SessionResult s) async {
    await uploader.upload(sessionUploadBody(s));
    await repository.markSynced(s.code);
  }
}
