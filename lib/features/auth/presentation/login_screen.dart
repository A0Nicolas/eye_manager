import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/auth_repository.dart';
import '../domain/validators.dart';
import 'auth_widgets.dart';

/// Aviso fijo bajo el saludo.
const internetNotice =
    'Necesitas internet para iniciar sesión o crear tu cuenta. Después '
    'puedes hacer la evaluación sin conexión: tus resultados se envían '
    'solos cuando vuelva la red.';

/// Error de inicio de sesión sin red.
const noInternetLoginMessage =
    'Necesitas internet para iniciar sesión. Conéctate a WiFi o a datos '
    'móviles e inténtalo de nuevo.';

/// Inicio de sesión obligatorio: correo y contraseña, con acceso al registro.
/// Hace falta internet para entrar; después la evaluación funciona sin red y
/// los resultados se envían al volver la conexión.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.repository,
    required this.onSignedIn,
    required this.onCreateAccount,
  });

  final AuthRepository repository;
  final ValueChanged<UserProfile> onSignedIn;
  final VoidCallback onCreateAccount;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  var _showPassword = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await widget.repository.login(_email.text, _password.text);
      if (mounted) widget.onSignedIn(user);
    } on ApiException catch (e) {
      if (mounted) {
        setState(
          () => _error = e.code == ApiErrorCode.network
              ? noInternetLoginMessage
              : e.message,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = ApiErrorCode.server.defaultMessage);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Iniciar sesión',
    showBack: false,
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_busy) const BusyRow('Comprobando tus datos…'),
        PrimaryButton(
          label: 'Iniciar sesión',
          icon: Icons.login_rounded,
          onPressed: _busy ? null : _submit,
        ),
        const SizedBox(height: AppSpacing.sm),
        SecondaryButton(
          label: 'Crear cuenta',
          icon: Icons.person_add_alt_1_rounded,
          onPressed: _busy ? null : widget.onCreateAccount,
        ),
      ],
    ),
    children: [
      const Align(alignment: Alignment.centerLeft, child: BrandMark(size: 56)),
      const SizedBox(height: AppSpacing.md),
      Semantics(
        header: true,
        child: Text('Hola de nuevo', style: AppText.title),
      ),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'Entra con tu cuenta para guardar tus resultados en el estudio del '
        'proyecto.',
        style: AppText.bodyMuted,
      ),
      const SizedBox(height: AppSpacing.md),
      const NoticeBanner(icon: Icons.wifi_rounded, message: internetNotice),
      const SizedBox(height: AppSpacing.lg),
      if (_error case final e?) AuthError(e),
      AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            children: [
              AuthField(
                controller: _email,
                label: 'Correo',
                validator: validateEmail,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                enabled: !_busy,
              ),
              AuthField(
                controller: _password,
                label: 'Contraseña',
                validator: validateLoginPassword,
                obscure: !_showPassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _submit(),
                enabled: !_busy,
                suffix: PasswordToggle(
                  visible: _showPassword,
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
