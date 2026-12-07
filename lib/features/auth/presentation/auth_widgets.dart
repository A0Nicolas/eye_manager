import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';

/// Pantalla de cuenta: barra superior, contenido con desplazamiento y pie
/// con las acciones.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.children,
    required this.footer,
    this.showBack = true,
  });

  final String title;
  final List<Widget> children;
  final Widget footer;
  final bool showBack;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      automaticallyImplyLeading: showBack,
    ),
    body: LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
          ActionFooter(maxHeight: box.maxHeight * 0.45, child: footer),
        ],
      ),
    ),
  );
}

/// Campo de texto con etiqueta visible y error debajo.
class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.obscure = false,
    this.autofillHints,
    this.suffix,
    this.onSubmitted,
    this.enabled = true,
    this.hint,
    this.inputFormatters,
  });

  final List<TextInputFormatter>? inputFormatters;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final FormFieldValidator<String> validator;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final bool obscure;
  final Iterable<String>? autofillHints;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: TextFormField(
      controller: controller,
      enabled: enabled,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      obscureText: obscure,
      enableSuggestions: !obscure,
      autocorrect: false,
      autofillHints: autofillHints,
      onFieldSubmitted: onSubmitted,
      style: AppText.body,
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        helperMaxLines: 3,
        errorMaxLines: 3,
        filled: true,
        fillColor: AppColors.surface,
        suffixIcon: suffix,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
    ),
  );
}

/// Botón para mostrar u ocultar la contraseña.
class PasswordToggle extends StatelessWidget {
  const PasswordToggle({
    super.key,
    required this.visible,
    required this.onPressed,
  });
  final bool visible;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
    icon: Icon(
      visible ? Icons.visibility_off_rounded : Icons.visibility_rounded,
    ),
    onPressed: onPressed,
  );
}

/// Error con icono y texto, anunciado al lector de pantalla.
class AuthError extends StatelessWidget {
  const AuthError(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Semantics(
      liveRegion: true,
      child: NoticeBanner(kind: StatusKind.error, message: message),
    ),
  );
}

/// Indicador pequeño para los botones mientras se espera al servidor.
class BusyRow extends StatelessWidget {
  const BusyRow(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 12),
          Flexible(child: Text(label, style: AppText.caption)),
        ],
      ),
    ),
  );
}
