import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../../core/models.dart';
import '../../interpretation/domain/interpretation.dart';
import 'session_codec.dart';

/// Historial de sesiones guardado en el teléfono.
abstract class SessionRepository {
  /// Guarda o reemplaza la sesión por su código.
  Future<void> save(SessionResult session);

  /// Más reciente primero.
  Future<List<SessionResult>> all();

  Future<void> delete(String code);
}

/// SQLite local. Guarda la sesión completa como JSON y, aparte, las columnas
/// que sirven para listar y filtrar sin decodificarla.
class SqliteSessionRepository implements SessionRepository {
  SqliteSessionRepository({DatabaseFactory? factory, this.path})
    : _factory = factory ?? databaseFactory;

  final DatabaseFactory _factory;

  /// Ruta del archivo; null = carpeta de bases de datos de la app.
  final String? path;
  Future<Database>? _db;

  static const _table = 'sessions';

  Future<Database> get _database => _db ??= _open();

  Future<Database> _open() async {
    final file =
        path ?? p.join(await _factory.getDatabasesPath(), 'eye_manager.db');
    return _factory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE $_table (
            code TEXT PRIMARY KEY,
            date TEXT NOT NULL,
            valid INTEGER NOT NULL,
            recommendation TEXT NOT NULL,
            json TEXT NOT NULL
          )'''),
      ),
    );
  }

  @override
  Future<void> save(SessionResult session) async {
    final i = interpret(session);
    await (await _database).insert(_table, {
      'code': session.code,
      'date': session.date.toIso8601String(),
      'valid': i.valid ? 1 : 0,
      'recommendation': i.recommendation.name,
      'json': jsonEncode(sessionToJson(session)),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<SessionResult>> all() async {
    final rows = await (await _database).query(
      _table,
      columns: ['json'],
      orderBy: 'date DESC',
    );
    return [
      for (final r in rows)
        sessionFromJson(
          (jsonDecode(r['json']! as String) as Map).cast<String, Object?>(),
        ),
    ];
  }

  @override
  Future<void> delete(String code) async =>
      (await _database).delete(_table, where: 'code = ?', whereArgs: [code]);

  Future<void> close() async => (await _db)?.close();
}

/// En memoria, para pruebas.
class MemorySessionRepository implements SessionRepository {
  final _items = <String, SessionResult>{};

  @override
  Future<void> save(SessionResult session) async =>
      _items[session.code] = session;

  @override
  Future<List<SessionResult>> all() async =>
      _items.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  @override
  Future<void> delete(String code) async => _items.remove(code);
}
