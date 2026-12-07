import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../features/auth/data/api_client.dart';
import '../features/auth/data/api_config.dart';
import '../features/auth/data/http_auth_repository.dart';
import '../features/auth/data/token_store.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/terms_screen.dart';
import '../features/history/data/exporter.dart';
import '../features/history/data/session_repository.dart';
import '../features/history/presentation/history_screen.dart';
import '../features/home/home_screen.dart';
import '../features/sync/data/session_uploader.dart';
import '../features/sync/data/sync_service.dart';
import 'session_flow.dart';

class EyeManagerApp extends StatelessWidget {
  /// Sin [auth] y con la API configurada ([api], por defecto `API_URL`), usa
  /// la API real con el token en el almacén seguro. Sin API, la app funciona
  /// solo en local, sin cuenta.
  EyeManagerApp({
    super.key,
    SessionRepository? repository,
    ApiConfig api = ApiConfig.fromEnvironment,
    AuthRepository? auth,
    SessionUploader? uploader,
  }) : repository = repository ?? SqliteSessionRepository(),
       auth = auth ?? (api.enabled ? _httpAuth(api) : null) {
    final a = this.auth;
    this.uploader =
        uploader ??
        (a != null && api.enabled
            ? HttpSessionUploader(
                api: ApiClient(baseUrl: api.baseUrl),
                token: a.currentToken,
              )
            : null);
  }

  static AuthRepository _httpAuth(ApiConfig api) => HttpAuthRepository(
    api: ApiClient(baseUrl: api.baseUrl),
    store: SecureTokenStore(),
  );

  /// Historial local de evaluaciones.
  final SessionRepository repository;

  /// Cuenta; null = sin API, solo local.
  final AuthRepository? auth;

  /// Envío de sesiones; null = no se envía nada.
  late final SessionUploader? uploader;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Eye Manager',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: AuthGate(repository: repository, auth: auth, uploader: uploader),
  );
}

enum _Mode { loading, login, signedIn, guest, local }

/// Puerta de entrada:
/// - sin API → inicio, solo local;
/// - con API y token guardado → inicio con la cuenta;
/// - con API sin token → inicio de sesión (o "Probar sin cuenta").
class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.repository,
    this.auth,
    this.uploader,
  });

  final SessionRepository repository;
  final AuthRepository? auth;
  final SessionUploader? uploader;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const _exporter = ReportExporter();
  late var _mode = widget.auth == null ? _Mode.local : _Mode.loading;
  UserProfile? _user;
  SyncService? _sync;

  @override
  void initState() {
    super.initState();
    if (widget.uploader case final u?) {
      _sync = SyncService(
        repository: widget.repository,
        uploader: u,
        userId: () async => _mode == _Mode.signedIn ? _user?.id : null,
      );
    }
    if (widget.auth case final auth?) _start(auth);
  }

  Future<void> _start(AuthRepository auth) async {
    try {
      if (await auth.currentToken() == null) return _set(_Mode.login);
      final cached = await auth.cachedUser();
      if (cached != null) {
        _signedIn(cached);
        _refresh(auth);
      } else {
        _signedIn(await auth.me());
      }
    } on ApiException catch (e) {
      // Sin red y sin perfil guardado: hay que entrar de nuevo.
      if (e.needsLogin || _user == null) _set(_Mode.login);
    } catch (_) {
      _set(_Mode.login);
    }
  }

  /// Actualiza el perfil sin bloquear; con el token vencido vuelve al
  /// inicio de sesión.
  Future<void> _refresh(AuthRepository auth) async {
    try {
      final u = await auth.me();
      if (mounted && _mode == _Mode.signedIn) setState(() => _user = u);
    } on ApiException catch (e) {
      if (e.needsLogin && mounted) _set(_Mode.login);
    } catch (_) {}
  }

  void _set(_Mode mode) {
    if (!mounted) return;
    setState(() {
      _mode = mode;
      if (mode != _Mode.signedIn) _user = null;
    });
  }

  void _signedIn(UserProfile user) {
    if (!mounted) return;
    setState(() {
      _user = user;
      _mode = _Mode.signedIn;
    });
    // Reintento al abrir la app o al entrar.
    _sync?.syncPending().ignore();
  }

  void _afterAuth(UserProfile user) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    _signedIn(user);
  }

  Future<void> _logout() async {
    await widget.auth?.logout();
    _set(_Mode.login);
  }

  Future<void> _deleteAccount() async {
    await widget.auth!.deleteAccount();
    _set(_Mode.login);
  }

  void _openRegister() {
    final auth = widget.auth!;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => RegisterScreen(
          onNext: (data) => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TermsScreen(
                repository: auth,
                data: data,
                onRegistered: _afterAuth,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = _mode == _Mode.signedIn;
    final sync = signedIn ? _sync : null;
    return switch (_mode) {
      _Mode.loading => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      _Mode.login => LoginScreen(
        repository: widget.auth!,
        onSignedIn: _signedIn,
        onCreateAccount: _openRegister,
        onGuest: () => _set(_Mode.guest),
      ),
      _ => HomeScreen(
        userName: _user?.firstName,
        onLogout: signedIn ? _logout : null,
        onDeleteAccount: signedIn ? _deleteAccount : null,
        onSignIn: _mode == _Mode.guest ? () => _set(_Mode.login) : null,
        onStart: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => SessionFlow(
              repository: widget.repository,
              exporter: _exporter,
              userId: signedIn ? _user?.id : null,
              sync: sync,
            ),
          ),
        ),
        onHistory: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => HistoryScreen(
              repository: widget.repository,
              exporter: _exporter,
              sync: sync,
            ),
          ),
        ),
      ),
    };
  }
}
