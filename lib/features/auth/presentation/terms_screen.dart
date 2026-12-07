import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/auth_repository.dart';
import '../domain/terms.dart';
import 'auth_widgets.dart';

/// Registro, paso 2: términos y condiciones. La casilla empieza sin marcar
/// y "Crear cuenta" solo se activa al marcarla (consentimiento explícito,
/// LOPDP).
class TermsScreen extends StatefulWidget {
  const TermsScreen({
    super.key,
    required this.repository,
    required this.data,
    required this.onRegistered,
  });

  final AuthRepository repository;

  /// Datos del paso 1.
  final RegistrationData data;
  final ValueChanged<UserProfile> onRegistered;

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  var _accepted = false;
  var _busy = false;
  String? _error;

  Future<void> _create() async {
    if (_busy || !_accepted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await widget.repository.register(
        widget.data.withTerms(accepted: _accepted, version: termsVersion),
      );
      if (mounted) widget.onRegistered(user);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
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
    title: 'Términos y condiciones',
    footer: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error case final e?) AuthError(e),
        Material(
          type: MaterialType.transparency,
          child: CheckboxListTile(
            value: _accepted,
            onChanged: _busy
                ? null
                : (v) => setState(() => _accepted = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(termsCheckboxLabel, style: AppText.body),
          ),
        ),
        if (_busy) const BusyRow('Creando tu cuenta…'),
        PrimaryButton(
          label: 'Crear cuenta',
          icon: Icons.check_rounded,
          onPressed: _accepted && !_busy ? _create : null,
        ),
      ],
    ),
    children: [
      Text('Paso 2 de 2: lee y decide', style: AppText.label),
      const SizedBox(height: AppSpacing.md),
      AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                termsTitle,
                style: AppText.heading.copyWith(fontSize: 18),
              ),
            ),
            Text('Versión $termsVersion', style: AppText.caption),
            for (final s in termsSections) ...[
              const SizedBox(height: AppSpacing.md),
              Text(s.title, style: AppText.label.copyWith(fontSize: 16)),
              const SizedBox(height: AppSpacing.xs),
              for (final p in s.paragraphs) _Paragraph(p),
            ],
          ],
        ),
      ),
    ],
  );
}

class _Paragraph extends StatelessWidget {
  const _Paragraph(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final bullet = text.startsWith('- ');
    final body = Text(
      bullet ? text.substring(2) : text,
      style: AppText.body.copyWith(fontSize: 15),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: bullet
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('•  ', style: AppText.body.copyWith(fontSize: 15)),
                Expanded(child: body),
              ],
            )
          : body,
    );
  }
}
