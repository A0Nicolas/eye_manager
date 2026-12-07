import '../domain/auth_repository.dart';

/// Cuenta en memoria, para pruebas. Imita las reglas del servidor.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({UserProfile? signedIn, this.failWith})
    : _user = signedIn,
      _token = signedIn == null ? null : 'token-${signedIn.id}';

  /// Si no es null, todas las llamadas de red fallan con este error.
  ApiException? failWith;

  final _accounts = <String, ({String password, UserProfile user})>{};
  UserProfile? _user;
  String? _token;
  var _nextId = 1;

  /// Registros que llegaron al "servidor".
  final registered = <RegistrationData>[];
  var deleted = 0;

  /// Cuenta existente, para probar el inicio de sesión.
  void addAccount(UserProfile user, String password) =>
      _accounts[normalizeEmail(user.email)] = (password: password, user: user);

  void _maybeFail() {
    if (failWith case final e?) throw e;
  }

  @override
  Future<UserProfile> register(RegistrationData data) async {
    ensureTermsAccepted(data);
    _maybeFail();
    final email = normalizeEmail(data.email);
    if (_accounts.containsKey(email)) {
      throw const ApiException(ApiErrorCode.emailTaken, status: 409);
    }
    registered.add(data);
    final user = UserProfile(
      id: 'u${_nextId++}',
      email: email,
      fullName: data.fullName.trim(),
      age: data.age,
      sex: data.sex,
      career: data.career.trim(),
      termsVersion: data.termsVersion,
      termsAcceptedAt: DateTime.utc(2026, 12, 6),
    );
    addAccount(user, data.password);
    return _open(user);
  }

  @override
  Future<UserProfile> login(String email, String password) async {
    _maybeFail();
    final a = _accounts[normalizeEmail(email)];
    if (a == null || a.password != password) {
      throw const ApiException(ApiErrorCode.invalidCredentials, status: 401);
    }
    return _open(a.user);
  }

  UserProfile _open(UserProfile user) {
    _user = user;
    _token = 'token-${user.id}';
    return user;
  }

  @override
  Future<UserProfile> me() async {
    _maybeFail();
    final u = _user;
    if (u == null) throw const ApiException(ApiErrorCode.unauthorized);
    return u;
  }

  @override
  Future<void> logout() async {
    _user = null;
    _token = null;
  }

  @override
  Future<void> deleteAccount() async {
    _maybeFail();
    final u = _user;
    if (u == null) throw const ApiException(ApiErrorCode.unauthorized);
    _accounts.remove(normalizeEmail(u.email));
    deleted++;
    await logout();
  }

  @override
  Future<String?> currentToken() async => _token;

  @override
  Future<UserProfile?> cachedUser() async => _user;
}
