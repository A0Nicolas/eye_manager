import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/user_profile.dart';
import '../domain/validators.dart';
import 'auth_widgets.dart';

/// Registro, paso 1: datos de la cuenta. Los términos van en el paso 2.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.onNext});

  /// Datos válidos, todavía sin aceptar los términos.
  final ValueChanged<RegistrationData> onNext;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _name = TextEditingController();
  final _age = TextEditingController();
  final _career = TextEditingController();
  Sex? _sex;
  var _showPassword = false;
  var _sexMissing = false;

  @override
  void dispose() {
    for (final c in [_email, _password, _confirm, _name, _age, _career]) {
      c.dispose();
    }
    super.dispose();
  }

  void _next() {
    final valid = _form.currentState!.validate();
    setState(() => _sexMissing = _sex == null);
    if (!valid || _sex == null) return;
    FocusScope.of(context).unfocus();
    widget.onNext(
      RegistrationData(
        email: _email.text,
        password: _password.text,
        fullName: _name.text,
        age: int.parse(_age.text.trim()),
        sex: _sex!,
        career: _career.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: 'Crear cuenta',
    footer: PrimaryButton(
      label: 'Continuar',
      icon: Icons.arrow_forward_rounded,
      onPressed: _next,
    ),
    children: [
      Text('Paso 1 de 2: tus datos', style: AppText.label),
      const SizedBox(height: AppSpacing.xs),
      Text(
        'Sirven para describir a quienes participan en el estudio. En el '
        'informe nunca aparecen tu nombre ni tu correo.',
        style: AppText.bodyMuted,
      ),
      const SizedBox(height: AppSpacing.lg),
      AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AuthField(
                controller: _email,
                label: 'Correo',
                validator: validateEmail,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
              ),
              AuthField(
                controller: _password,
                label: 'Contraseña',
                hint:
                    'Entre $passwordMinLength y $passwordMaxLength '
                    'caracteres.',
                validator: validatePassword,
                obscure: !_showPassword,
                autofillHints: const [AutofillHints.newPassword],
                suffix: PasswordToggle(
                  visible: _showPassword,
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                ),
              ),
              AuthField(
                controller: _confirm,
                label: 'Confirmar contraseña',
                validator: (v) =>
                    validatePasswordConfirmation(v, _password.text),
                obscure: !_showPassword,
              ),
              AuthField(
                controller: _name,
                label: 'Nombre completo',
                validator: validateFullName,
                keyboardType: TextInputType.name,
                autofillHints: const [AutofillHints.name],
              ),
              AuthField(
                controller: _age,
                label: 'Edad',
                hint: 'Entre $minAge y $maxAge años.',
                validator: validateAge,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              AuthField(
                controller: _career,
                label: 'Carrera',
                validator: validateCareer,
                textInputAction: TextInputAction.done,
              ),
            ],
          ),
        ),
      ),
      Semantics(
        header: true,
        child: Text('Sexo', style: AppText.label.copyWith(fontSize: 16)),
      ),
      const SizedBox(height: AppSpacing.sm),
      for (final s in Sex.values) ...[
        ChoiceTile(
          label: s.label,
          selected: _sex == s,
          onTap: () => setState(() {
            _sex = s;
            _sexMissing = false;
          }),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (_sexMissing) const AuthError('Elige una opción.'),
    ],
  );
}
