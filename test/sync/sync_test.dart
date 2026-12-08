import 'dart:convert';
import 'dart:io';

import 'package:eye_manager/core/models.dart';
import 'package:eye_manager/features/auth/data/api_client.dart';
import 'package:eye_manager/features/auth/domain/api_error.dart';
import 'package:eye_manager/features/history/data/session_codec.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/sync/data/session_uploader.dart';
import 'package:eye_manager/features/sync/data/sync_service.dart';
import 'package:eye_manager/features/sync/domain/session_upload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../interpretation/session_fixture.dart';

SessionResult at(String code, int day) {
  final s = session(symptoms: 3);
  return SessionResult(code: code, date: DateTime.utc(2026, 12, day, 10))
    ..questionnaire = s.questionnaire
    ..calibration = s.calibration
    ..acuity.addAll(s.acuity)
    ..refraction.addAll(s.refraction)
    ..contrast.addAll(s.contrast)
    ..color = s.color;
}

/// Servidor falso con upsert por código.
class FakeUploader implements SessionUploader {
  ApiException? failWith;
  final received = <String, Map<String, Object?>>{};
  var calls = 0;

  @override
  Future<void> upload(Map<String, Object?> body) async {
    calls++;
    if (failWith case final e?) throw e;
    received[body['code']! as String] = body;
  }
}

const network = ApiException(ApiErrorCode.network);

void main() {
  group('cuerpo de POST /sessions', () {
    test('campos del contrato y puntaje del CVS-Q', () {
      final s = at('EM-ABC234', 6);
      final body = sessionUploadBody(s);
      expect(body.keys, [
        'code',
        'date',
        'schema_version',
        'valid',
        'recommendation',
        'payload',
      ]);
      expect(body['code'], 'EM-ABC234');
      expect(body['date'], '2026-12-06T10:00:00Z');
      expect(body['schema_version'], sessionSchemaVersion);
      expect(body['valid'], isA<bool>());
      expect([
        'refer',
        'repeat',
        'noFindings',
      ], contains(body['recommendation']));
      final payload = body['payload']! as Map<String, Object?>;
      final q = payload['questionnaire']! as Map;
      expect(q['score'], s.questionnaire!.score);
      // Resto del payload igual al de session_codec.
      final codec = sessionToJson(s);
      expect(
        jsonEncode({...payload}..remove('questionnaire')),
        jsonEncode({...codec}..remove('questionnaire')),
      );
      // Se puede serializar tal cual.
      expect(() => jsonEncode(body), returnsNormally);
    });

    test('sin cuestionario no inventa el puntaje', () {
      final s = SessionResult(code: 'X', date: DateTime.utc(2026));
      final payload = sessionUploadBody(s)['payload']! as Map;
      expect(payload.containsKey('questionnaire'), isFalse);
    });

    test('fecha en UTC sin milisegundos', () {
      expect(
        utcIso(DateTime.utc(2026, 12, 6, 21, 6, 21, 123)),
        '2026-12-06T21:06:21Z',
      );
      final local = DateTime(2026, 12, 6, 16, 6, 21);
      expect(utcIso(local), endsWith('Z'));
      expect(DateTime.parse(utcIso(local)), local.toUtc());
    });
  });

  group('HttpSessionUploader', () {
    test('POST /sessions con Bearer', () async {
      final requests = <http.Request>[];
      final u = HttpSessionUploader(
        api: ApiClient(
          baseUrl: 'http://api.test',
          client: MockClient((r) async {
            requests.add(r);
            return http.Response(
              jsonEncode({'id': 'x', 'code': 'EM-1', 'received_at': 'r'}),
              201,
            );
          }),
        ),
        token: () async => 'jwt',
      );
      await u.upload(sessionUploadBody(at('EM-1', 1)));
      expect(requests.single.url.toString(), 'http://api.test/sessions');
      expect(requests.single.headers['Authorization'], 'Bearer jwt');
      expect((jsonDecode(requests.single.body) as Map)['code'], 'EM-1');
    });

    test('sin token no envía', () async {
      var calls = 0;
      final u = HttpSessionUploader(
        api: ApiClient(
          baseUrl: 'http://api.test',
          client: MockClient((_) async {
            calls++;
            return http.Response('{}', 201);
          }),
        ),
        token: () async => null,
      );
      await expectLater(
        u.upload(sessionUploadBody(at('EM-1', 1))),
        throwsA(isA<ApiException>()),
      );
      expect(calls, 0);
    });
  });

  group('cola de envío', () {
    late MemorySessionRepository repo;
    late FakeUploader server;
    late SyncService sync;
    String? user = 'u1';

    setUp(() {
      repo = MemorySessionRepository();
      server = FakeUploader();
      user = 'u1';
      sync = SyncService(
        repository: repo,
        uploader: server,
        userId: () async => user,
      );
    });

    Future<Map<String, SyncStatus>> statuses() async => {
      for (final r in await repo.records()) r.session.code: r.status,
    };

    test('falla: queda pendiente; éxito: enviada', () async {
      final s = at('EM-1', 1);
      await repo.save(s, userId: 'u1');
      server.failWith = network;
      expect(await sync.syncSession(s), isFalse);
      expect(await statuses(), {'EM-1': SyncStatus.pending});

      server.failWith = null;
      final r = await sync.syncPending();
      expect((r.sent, r.failed), (1, 0));
      expect(await statuses(), {'EM-1': SyncStatus.synced});
      expect(await repo.pendingSessions('u1'), isEmpty);
    });

    test('idempotente: reintentar no duplica ni reenvía', () async {
      await repo.save(at('EM-1', 1), userId: 'u1');
      await repo.save(at('EM-2', 2), userId: 'u1');
      await sync.syncPending();
      expect(server.received.keys, {'EM-1', 'EM-2'});
      final calls = server.calls;
      final again = await sync.syncPending();
      expect(again.sent, 0);
      expect(server.calls, calls);

      // Mismo código enviado dos veces: el servidor reemplaza.
      await repo.save(at('EM-1', 1), userId: 'u1');
      expect(await statuses(), {
        'EM-1': SyncStatus.pending,
        'EM-2': SyncStatus.synced,
      });
      await sync.syncPending();
      expect(server.received, hasLength(2));
    });

    test('dos intentos a la vez comparten el envío', () async {
      await repo.save(at('EM-1', 1), userId: 'u1');
      final a = sync.syncPending();
      final b = sync.syncPending();
      expect(identical(a, b), isTrue);
      await Future.wait([a, b]);
      expect(server.calls, 1);
    });

    test('sin red se detiene y cuenta las que faltan', () async {
      for (var d = 1; d <= 3; d++) {
        await repo.save(at('EM-$d', d), userId: 'u1');
      }
      server.failWith = network;
      final r = await sync.syncPending();
      expect((r.sent, r.failed), (0, 3));
      expect(r.ok, isFalse);
      expect(r.error!.code, ApiErrorCode.network);
      expect(server.calls, 1);
    });

    test('un error de datos no frena a las demás', () async {
      await repo.save(at('EM-1', 1), userId: 'u1');
      await repo.save(at('EM-2', 2), userId: 'u1');
      final uploader = _FailFirst();
      final s = SyncService(
        repository: repo,
        uploader: uploader,
        userId: () async => 'u1',
      );
      final r = await s.syncPending();
      expect((r.sent, r.failed), (1, 1));
      expect(await statuses(), {
        'EM-1': SyncStatus.pending,
        'EM-2': SyncStatus.synced,
      });
    });

    test('nunca envía sesiones sin cuenta ni de otro usuario', () async {
      await repo.save(at('EM-L', 1));
      await repo.save(at('EM-O', 2), userId: 'otro');
      await repo.save(at('EM-1', 3), userId: 'u1');
      await sync.syncPending();
      expect(server.received.keys, {'EM-1'});
      expect(await statuses(), {
        'EM-1': SyncStatus.synced,
        'EM-O': SyncStatus.pending,
        'EM-L': SyncStatus.localOnly,
      });

      user = null;
      await repo.save(at('EM-2', 4), userId: 'u1');
      expect((await sync.syncPending()).sent, 0);
    });

    test('pendientes de la más antigua a la más nueva', () async {
      await repo.save(at('EM-3', 3), userId: 'u1');
      await repo.save(at('EM-1', 1), userId: 'u1');
      await repo.save(at('EM-2', 2), userId: 'u1');
      expect((await repo.pendingSessions('u1')).map((s) => s.code), [
        'EM-1',
        'EM-2',
        'EM-3',
      ]);
    });
  });

  group('sqlite v2', () {
    setUpAll(sqfliteFfiInit);

    test('migra v1 → v2 conservando las filas', () async {
      final dir = await Directory.systemTemp.createTemp('eye_manager_v2');
      addTearDown(() => dir.delete(recursive: true));
      final path = p.join(dir.path, 'eye_manager.db');
      final s = at('EM-OLD', 2);
      // Esquema de la versión 1, tal como lo creaba la app antes.
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE sessions (
              code TEXT PRIMARY KEY,
              date TEXT NOT NULL,
              valid INTEGER NOT NULL,
              recommendation TEXT NOT NULL,
              json TEXT NOT NULL
            )'''),
        ),
      );
      await old.insert('sessions', {
        'code': s.code,
        'date': s.date.toIso8601String(),
        'valid': 1,
        'recommendation': 'noFindings',
        'json': jsonEncode(sessionToJson(s)),
      });
      await old.close();

      final repo = SqliteSessionRepository(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(repo.close);
      final records = await repo.records();
      expect(records, hasLength(1));
      expect(records.single.session.code, 'EM-OLD');
      expect(
        jsonEncode(sessionToJson(records.single.session)),
        jsonEncode(sessionToJson(s)),
      );
      // Las sesiones viejas no tenían consentimiento: quedan solo locales.
      expect(records.single.userId, isNull);
      expect(records.single.status, SyncStatus.localOnly);
      expect(await repo.pendingSessions('u1'), isEmpty);

      await repo.close();
      final db = await databaseFactoryFfi.openDatabase(path);
      expect(await db.getVersion(), SqliteSessionRepository.dbVersion);
      final cols = await db.rawQuery('PRAGMA table_info(sessions)');
      expect(cols.map((c) => c['name']), containsAll(['user_id', 'synced']));
      await db.close();
    });

    test(
      'guarda dueño, marca enviada y vuelve a pendiente al cambiar',
      () async {
        final repo = SqliteSessionRepository(
          factory: databaseFactoryFfi,
          path: inMemoryDatabasePath,
        );
        addTearDown(repo.close);
        final s = at('EM-1', 1);
        await repo.save(s, userId: 'u1');
        await repo.save(at('EM-2', 2));
        expect((await repo.pendingSessions('u1')).map((s) => s.code), ['EM-1']);

        await repo.markSynced('EM-1');
        var r = await repo.records();
        expect(
          {for (final x in r) x.session.code: x.status},
          {'EM-1': SyncStatus.synced, 'EM-2': SyncStatus.localOnly},
        );

        // Guardar de nuevo sin usuario conserva el dueño y pide reenviar.
        await repo.save(s);
        r = await repo.records();
        final one = r.firstWhere((x) => x.session.code == 'EM-1');
        expect(one.userId, 'u1');
        expect(one.status, SyncStatus.pending);

        final sync = SyncService(
          repository: repo,
          uploader: FakeUploader(),
          userId: () async => 'u1',
        );
        expect((await sync.syncPending()).sent, 1);
        expect(await repo.pendingSessions('u1'), isEmpty);
      },
    );
  });
}

class _FailFirst implements SessionUploader {
  var _n = 0;

  @override
  Future<void> upload(Map<String, Object?> body) async {
    if (_n++ == 0) {
      throw const ApiException(ApiErrorCode.validationError, status: 422);
    }
  }
}
