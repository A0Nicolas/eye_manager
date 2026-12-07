import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/models.dart';
import '../../interpretation/domain/interpretation.dart';
import 'session_codec.dart';

/// Estado de envío de una sesión guardada.
enum SyncStatus {
  /// Sin cuenta: nunca se envía (no hay consentimiento).
  localOnly,

  /// Con cuenta, todavía no llegó al servidor.
  pending,

  /// El servidor la recibió.
  synced,
}

/// Una sesión guardada con su dueño y su estado de envío.
class SessionRecord {
  const SessionRecord(this.session, {this.userId, this.synced = false});
  final SessionResult session;

  /// Usuario que la hizo con la sesión abierta; null = sin cuenta.
  final String? userId;
  final bool synced;

  SyncStatus get status => userId == null
      ? SyncStatus.localOnly
      : synced
      ? SyncStatus.synced
      : SyncStatus.pending;
}

/// Historial de sesiones guardado en el teléfono.
abstract class SessionRepository {
  /// Guarda o reemplaza la sesión por su código. Al guardarla queda sin
  /// enviar. [userId] la asocia a la cuenta abierta; si es null y la sesión
  /// ya tenía dueño, lo conserva.
  Future<void> save(SessionResult session, {String? userId});

  /// Más reciente primero.
  Future<List<SessionResult>> all();

  /// Como [all], con dueño y estado de envío.
  Future<List<SessionRecord>> records();

  Future<void> delete(String code);

  /// Sesiones de [userId] que faltan por enviar, la más antigua primero.
  Future<List<SessionResult>> pendingSessions(String userId);

  /// El servidor recibió la sesión.
  Future<void> markSynced(String code);
}

/// SQLite local. Guarda la sesión completa como JSON y, aparte, las columnas
/// que sirven para listar y filtrar sin decodificarla.
///
/// Versión 2 de la base: columnas `user_id` y `synced`. Las filas de la
/// versión 1 quedan sin dueño (solo locales) y sin enviar.
class SqliteSessionRepository implements SessionRepository {
  SqliteSessionRepository({DatabaseFactory? factory, this.path})
    : _factory = factory ?? databaseFactory;

  final DatabaseFactory _factory;

  /// Ruta del archivo; null = carpeta de bases de datos de la app.
  final String? path;
  Future<Database>? _db;

  static const _table = 'sessions';
  static const dbVersion = 2;

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final file =
        path ?? p.join(await _factory.getDatabasesPath(), 'eye_manager.db');
    return _factory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: dbVersion,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE $_table (
              code TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              valid INTEGER NOT NULL,
              recommendation TEXT NOT NULL,
              json TEXT NOT NULL,
              user_id TEXT,
              synced INTEGER NOT NULL DEFAULT 0
            )''');
        },
        onUpgrade: (db, from, _) async {
          if (from < 2) {
            await db.execute('ALTER TABLE $_table ADD COLUMN user_id TEXT');
            await db.execute(
              'ALTER TABLE $_table ADD COLUMN synced INTEGER NOT NULL '
              'DEFAULT 0',
            );
          }
        },
      ),
    );
  }

  @override
  Future<void> save(SessionResult session, {String? userId}) async {
    final i = interpret(session);
    final values = {
      'date': session.date.toIso8601String(),
      'valid': i.valid ? 1 : 0,
      'recommendation': i.recommendation.name,
      'json': jsonEncode(sessionToJson(session)),
      // El contenido pudo cambiar: hay que volver a enviarla.
      'synced': 0,
      'user_id': ?userId,
    };
    // Sin UPSERT de SQLite: Android 7 trae una versión anterior a 3.24.
    await (await _database).transaction((tx) async {
      final updated = await tx.update(
        _table,
        values,
        where: 'code = ?',
        whereArgs: [session.code],
      );
      if (updated == 0) {
        await tx.insert(_table, {'code': session.code, ...values});
      }
    });
  }

  @override
  Future<List<SessionResult>> all() async => [
    for (final r in await records()) r.session,
  ];

  @override
  Future<List<SessionRecord>> records() async {
    final rows = await (await _database).query(
      _table,
      columns: ['json', 'user_id', 'synced'],
      orderBy: 'date DESC',
    );
    return [
      for (final r in rows)
        SessionRecord(
          _decode(r['json']! as String),
          userId: r['user_id'] as String?,
          synced: r['synced'] == 1,
        ),
    ];
  }

  static SessionResult _decode(String json) =>
      sessionFromJson((jsonDecode(json) as Map).cast<String, Object?>());

  @override
  Future<void> delete(String code) async =>
      (await _database).delete(_table, where: 'code = ?', whereArgs: [code]);

  @override
  Future<List<SessionResult>> pendingSessions(String userId) async {
    final rows = await (await _database).query(
      _table,
      columns: ['json'],
      where: 'user_id = ? AND synced = 0',
      whereArgs: [userId],
      orderBy: 'date ASC',
    );
    return [for (final r in rows) _decode(r['json']! as String)];
  }

  @override
  Future<void> markSynced(String code) async => (await _database).update(
    _table,
    {'synced': 1},
    where: 'code = ?',
    whereArgs: [code],
  );

  Future<void> close() async => (await _db)?.close();
}

/// En memoria, para pruebas.
class MemorySessionRepository implements SessionRepository {
  final _items = <String, SessionRecord>{};

  @override
  Future<void> save(SessionResult session, {String? userId}) async =>
      _items[session.code] = SessionRecord(
        session,
        userId: userId ?? _items[session.code]?.userId,
      );

  @override
  Future<List<SessionResult>> all() async => [
    for (final r in await records()) r.session,
  ];

  @override
  Future<List<SessionRecord>> records() async =>
      _items.values.toList()
        ..sort((a, b) => b.session.date.compareTo(a.session.date));

  @override
  Future<void> delete(String code) async => _items.remove(code);

  @override
  Future<List<SessionResult>> pendingSessions(String userId) async => [
    for (final r in (await records()).reversed)
      if (r.userId == userId && !r.synced) r.session,
  ];

  @override
  Future<void> markSynced(String code) async {
    if (_items[code] case final r?) {
      _items[code] = SessionRecord(r.session, userId: r.userId, synced: true);
    }
  }
}
