import 'dart:async';
import 'dart:convert';

import 'package:eye_manager/features/auth/data/api_client.dart';
import 'package:eye_manager/features/auth/data/fake_auth_repository.dart';
import 'package:eye_manager/features/auth/data/http_auth_repository.dart';
import 'package:eye_manager/features/auth/data/token_store.dart';
import 'package:eye_manager/features/auth/domain/auth_repository.dart';
import 'package:eye_manager/features/auth/domain/terms.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const userJson = {
  'id': 'uuid-1',
  'email': 'ana@espe.edu.ec',
  'full_name': 'Ana Pérez',
  'age': 20,
  'sex': 'femenino',
  'career': 'Tecnologías de la Información',
  'role': 'user',
  'terms_version': '2026-12-06',
  'terms_accepted_at': '2026-12-06T21:06:21Z',
  'created_at': '2026-12-06T21:06:21Z',
};

const authBody = {
  'access_token': 'jwt-abc',
  'token_type': 'bearer',
  'user': userJson,
};

const form = RegistrationData(
  email: 'Ana@espe.edu.ec',
  password: 'minimo8car',
  fullName: 'Ana Pérez',
  age: 20,
  sex: Sex.femenino,
  career: 'Tecnologías de la Información',
);

http.Response json(int status, Object? body) => http.Response(
  body == null ? '' : jsonEncode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response error(int status, String detail) =>
    json(status, {'detail': detail, 'message': 'Mensaje del servidor'});

class _H {
  _H(Future<http.Response> Function(http.Request) handler) {
    store = MemoryTokenStore();
    repo = HttpAuthRepository(
      api: ApiClient(
        baseUrl: 'http://api.test/',
        client: MockClient((r) {
          requests.add(r);
          return handler(r);
        }),
        timeout: const Duration(milliseconds: 200),
      ),
      store: store,
    );
  }
  final requests = <http.Request>[];
  late final MemoryTokenStore store;
  late final HttpAuthRepository repo;
}

TypeMatcher<ApiException> apiError(ApiErrorCode code) =>
    isA<ApiException>().having((e) => e.code, 'code', code);

void main() {
  group('registro', () {
    test('201: envía el contrato y guarda el token', () async {
      final h = _H((_) async => json(201, authBody));
      final user = await h.repo.register(
        form.withTerms(accepted: true, version: termsVersion),
      );
      expect(user.fullName, 'Ana Pérez');
      expect(user.sex, Sex.femenino);

      final r = h.requests.single;
      expect(r.method, 'POST');
      expect(r.url.toString(), 'http://api.test/auth/register');
      expect(r.headers['Content-Type'], startsWith('application/json'));
      expect(r.headers.containsKey('Authorization'), isFalse);
      expect(jsonDecode(r.body), {
        'email': 'ana@espe.edu.ec',
        'password': 'minimo8car',
        'full_name': 'Ana Pérez',
        'age': 20,
        'sex': 'femenino',
        'career': 'Tecnologías de la Información',
        'terms_version': '2026-12-06',
        'terms_accepted': true,
      });
      expect(await h.repo.currentToken(), 'jwt-abc');
      expect((await h.repo.cachedUser())!.id, 'uuid-1');
    });

    test('sin aceptar los términos no se llama al servidor', () async {
      final h = _H((_) async => json(201, authBody));
      await expectLater(
        h.repo.register(form),
        throwsA(apiError(ApiErrorCode.termsNotAccepted)),
      );
      await expectLater(
        h.repo.register(form.withTerms(accepted: false, version: termsVersion)),
        throwsA(apiError(ApiErrorCode.termsNotAccepted)),
      );
      expect(h.requests, isEmpty);
      expect(await h.repo.currentToken(), isNull);
    });

    test('409 email_taken', () async {
      final h = _H((_) async => error(409, 'email_taken'));
      await expectLater(
        h.repo.register(form.withTerms(accepted: true, version: termsVersion)),
        throwsA(
          apiError(ApiErrorCode.emailTaken)
              .having((e) => e.status, 'status', 409)
              .having((e) => e.message, 'message', contains('ya tiene')),
        ),
      );
      expect(await h.repo.currentToken(), isNull);
    });

    test('422 terms_not_accepted del servidor', () async {
      final h = _H((_) async => error(422, 'terms_not_accepted'));
      await expectLater(
        h.repo.register(form.withTerms(accepted: true, version: 'vieja')),
        throwsA(apiError(ApiErrorCode.termsNotAccepted)),
      );
    });

    test('respuesta sin token: error del servidor', () async {
      final h = _H((_) async => json(201, {'user': userJson}));
      await expectLater(
        h.repo.register(form.withTerms(accepted: true, version: termsVersion)),
        throwsA(apiError(ApiErrorCode.server)),
      );
      expect(await h.repo.currentToken(), isNull);
    });
  });

  group('inicio de sesión', () {
    test('200 guarda el token', () async {
      final h = _H((_) async => json(200, authBody));
      final u = await h.repo.login(' ANA@espe.edu.ec ', 'minimo8car');
      expect(u.email, 'ana@espe.edu.ec');
      expect(jsonDecode(h.requests.single.body), {
        'email': 'ana@espe.edu.ec',
        'password': 'minimo8car',
      });
      expect(h.requests.single.url.path, '/auth/login');
      expect(await h.repo.currentToken(), 'jwt-abc');
    });

    test('401 invalid_credentials', () async {
      final h = _H((_) async => error(401, 'invalid_credentials'));
      await expectLater(
        h.repo.login('ana@espe.edu.ec', 'malamala'),
        throwsA(
          apiError(
            ApiErrorCode.invalidCredentials,
          ).having((e) => e.message, 'message', contains('no son correctos')),
        ),
      );
      expect(await h.repo.currentToken(), isNull);
    });

    test('error de red: mensaje amable', () async {
      final h = _H((_) async => throw http.ClientException('sin red'));
      await expectLater(
        h.repo.login('ana@espe.edu.ec', 'minimo8car'),
        throwsA(
          apiError(ApiErrorCode.network)
              .having((e) => e.message, 'message', contains('conexión'))
              .having((e) => e.isTransient, 'transitorio', isTrue),
        ),
      );
    });

    test('tiempo agotado', () async {
      final h = _H((_) => Completer<http.Response>().future);
      await expectLater(
        h.repo.login('ana@espe.edu.ec', 'minimo8car'),
        throwsA(apiError(ApiErrorCode.timeout)),
      );
    });

    test('500 con HTML: error del servidor', () async {
      final h = _H((_) async => http.Response('<html>', 500));
      await expectLater(
        h.repo.login('ana@espe.edu.ec', 'minimo8car'),
        throwsA(apiError(ApiErrorCode.server)),
      );
    });
  });

  group('con sesión', () {
    test('me envía el token Bearer y actualiza el perfil', () async {
      final h = _H((_) async => json(200, {...userJson, 'full_name': 'Ana P'}));
      h.store.token = 'jwt-abc';
      final u = await h.repo.me();
      expect(u.fullName, 'Ana P');
      expect(h.requests.single.headers['Authorization'], 'Bearer jwt-abc');
      expect(h.requests.single.url.path, '/me');
      expect(h.store.user!.fullName, 'Ana P');
    });

    test('me con 401 cierra la sesión local', () async {
      final h = _H((_) async => error(401, 'unauthorized'));
      h.store.token = 'vencido';
      await expectLater(
        h.repo.me(),
        throwsA(apiError(ApiErrorCode.unauthorized)),
      );
      expect(await h.repo.currentToken(), isNull);
    });

    test('me con error de red conserva la sesión', () async {
      final h = _H((_) async => throw http.ClientException('sin red'));
      h.store.token = 'jwt-abc';
      await expectLater(h.repo.me(), throwsA(apiError(ApiErrorCode.network)));
      expect(await h.repo.currentToken(), 'jwt-abc');
    });

    test('sin token, me no llama al servidor', () async {
      final h = _H((_) async => json(200, userJson));
      await expectLater(
        h.repo.me(),
        throwsA(apiError(ApiErrorCode.unauthorized)),
      );
      expect(h.requests, isEmpty);
    });

    test('borrar la cuenta: DELETE /me 204 y cierra sesión', () async {
      final h = _H((_) async => http.Response('', 204));
      h.store.token = 'jwt-abc';
      await h.repo.deleteAccount();
      expect(h.requests.single.method, 'DELETE');
      expect(h.requests.single.url.toString(), 'http://api.test/me');
      expect(h.requests.single.headers['Authorization'], 'Bearer jwt-abc');
      expect(await h.repo.currentToken(), isNull);
    });

    test('borrar la cuenta sin red: no cierra la sesión', () async {
      final h = _H((_) async => throw http.ClientException('sin red'));
      h.store.token = 'jwt-abc';
      await expectLater(
        h.repo.deleteAccount(),
        throwsA(apiError(ApiErrorCode.network)),
      );
      expect(await h.repo.currentToken(), 'jwt-abc');
    });

    test('cerrar sesión borra token y perfil', () async {
      final h = _H((_) async => json(200, authBody));
      await h.repo.login('ana@espe.edu.ec', 'minimo8car');
      await h.repo.logout();
      expect(await h.repo.currentToken(), isNull);
      expect(await h.repo.cachedUser(), isNull);
    });
  });

  group('repositorio falso', () {
    test('mismas reglas que el servidor', () async {
      final f = FakeAuthRepository();
      await expectLater(
        f.register(form),
        throwsA(apiError(ApiErrorCode.termsNotAccepted)),
      );
      expect(f.registered, isEmpty);
      final ok = form.withTerms(accepted: true, version: termsVersion);
      final u = await f.register(ok);
      expect(await f.currentToken(), isNotNull);
      await expectLater(
        f.register(ok),
        throwsA(apiError(ApiErrorCode.emailTaken)),
      );
      await f.logout();
      await expectLater(
        f.login(u.email, 'otra-clave'),
        throwsA(apiError(ApiErrorCode.invalidCredentials)),
      );
      expect((await f.login(u.email, 'minimo8car')).id, u.id);
      await f.deleteAccount();
      expect(f.deleted, 1);
      expect(await f.currentToken(), isNull);
    });
  });
}
