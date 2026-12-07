import '../domain/auth_repository.dart';
import 'api_client.dart';
import 'token_store.dart';

/// Cuenta contra la API propia (documentacion/api_contrato.md).
class HttpAuthRepository implements AuthRepository {
  HttpAuthRepository({required this.api, required this.store});

  final ApiClient api;
  final TokenStore store;

  @override
  Future<UserProfile> register(RegistrationData data) async {
    // Sin consentimiento explícito no sale nada del teléfono.
    ensureTermsAccepted(data);
    return _openSession(await api.post('/auth/register', data.toJson()));
  }

  @override
  Future<UserProfile> login(String email, String password) async =>
      _openSession(
        await api.post('/auth/login', {
          'email': normalizeEmail(email),
          'password': password,
        }),
      );

  /// Respuesta de registro o inicio de sesión: guarda token y perfil.
  Future<UserProfile> _openSession(Object? body) async {
    final j = expectObject(body);
    final token = j['access_token'];
    final user = j['user'];
    if (token is! String || token.isEmpty || user is! Map) {
      throw const ApiException(ApiErrorCode.server);
    }
    final profile = _parseUser(user);
    await store.save(token, profile);
    return profile;
  }

  UserProfile _parseUser(Object? j) {
    try {
      return UserProfile.fromJson(expectObject(j));
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(ApiErrorCode.server);
    }
  }

  Future<String> _token() async {
    final t = await store.readToken();
    if (t == null) throw const ApiException(ApiErrorCode.unauthorized);
    return t;
  }

  @override
  Future<UserProfile> me() async {
    try {
      final profile = _parseUser(await api.get('/me', token: await _token()));
      await store.saveUser(profile);
      return profile;
    } on ApiException catch (e) {
      if (e.needsLogin) await store.clear();
      rethrow;
    }
  }

  @override
  Future<void> logout() => store.clear();

  @override
  Future<void> deleteAccount() async {
    try {
      await api.delete('/me', token: await _token());
    } on ApiException catch (e) {
      if (e.needsLogin) await store.clear();
      rethrow;
    }
    await store.clear();
  }

  @override
  Future<String?> currentToken() => store.readToken();

  @override
  Future<UserProfile?> cachedUser() => store.readUser();
}
