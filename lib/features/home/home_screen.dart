import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../auth/domain/api_error.dart';

/// Pantalla de inicio.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onStart,
    this.onHistory,
    this.userName,
    this.onLogout,
    this.onDeleteAccount,
    this.onSignIn,
  });
  final VoidCallback onStart;

  /// null oculta el acceso al historial.
  final VoidCallback? onHistory;

  /// Nombre para el saludo; null = sin cuenta (solo local o modo demo).
  final String? userName;

  /// Menú de la cuenta; solo con [userName].
  final VoidCallback? onLogout;

  /// Borra la cuenta en el servidor (`DELETE /me`). Lanza si falla; la
  /// pantalla pide confirmación antes y muestra el error.
  final Future<void> Function()? onDeleteAccount;

  /// Modo demo con la API configurada: volver a iniciar sesión.
  final VoidCallback? onSignIn;

  bool get _signedIn => userName != null;

  Future<void> _confirmDelete(BuildContext context) async {
    final delete = onDeleteAccount;
    if (delete == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.warning_rounded, color: AppColors.warning),
        title: const Text('¿Borrar tu cuenta y tus datos?'),
        content: const SingleChildScrollView(
          child: Text(
            'Se borrarán tu cuenta y todas las evaluaciones que enviaste al '
            'servidor del proyecto. No se puede deshacer. El historial de '
            'este teléfono no se borra: puedes borrarlo desde Historial.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Borrar todo'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await delete();
      messenger?.showSnackBar(
        const SnackBar(
          content: _SnackText(
            Icons.check_circle_rounded,
            'Tu cuenta y tus datos se borraron del servidor.',
          ),
        ),
      );
    } catch (e) {
      final message = switch (e) {
        ApiException(:final message) => message,
        _ => 'No se pudo borrar la cuenta. Inténtalo de nuevo.',
      };
      messenger?.showSnackBar(
        SnackBar(content: _SnackText(Icons.cancel_rounded, message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: lightOverlay.copyWith(
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
    child: Scaffold(
      body: LayoutBuilder(
        builder: (context, box) => Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    _Hero(
                      userName: userName,
                      menu: _signedIn
                          ? _AccountMenu(
                              onLogout: onLogout,
                              onDelete: onDeleteAccount == null
                                  ? null
                                  : () => _confirmDelete(context),
                            )
                          : null,
                    ),
                    SafeArea(
                      top: false,
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const NoticeBanner(
                              kind: StatusKind.warning,
                              icon: Icons.health_and_safety_rounded,
                              message:
                                  'Es una orientación, no un diagnóstico. No '
                                  'reemplaza el examen de un profesional de '
                                  'la salud visual.',
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            const _SectionTitle('Tres pruebas'),
                            const AppCard(
                              child: Column(
                                children: [
                                  _Item(
                                    Icons.visibility_rounded,
                                    'Agudeza visual',
                                    'Indica hacia dónde se abre un anillo',
                                  ),
                                  _Item(
                                    Icons.contrast_rounded,
                                    'Sensibilidad al contraste',
                                    'Indica hacia dónde se abre un anillo '
                                        'cada vez más claro',
                                  ),
                                  _Item(
                                    Icons.palette_rounded,
                                    'Visión del color',
                                    'Encuentra números entre puntos',
                                    last: true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            const _SectionTitle('Antes de empezar'),
                            const AppCard(
                              child: Column(
                                children: [
                                  _Item(
                                    Icons.wb_sunny_rounded,
                                    'Busca un lugar iluminado',
                                    'Con luz pareja y sin reflejos en la '
                                        'pantalla',
                                  ),
                                  _Item(
                                    Icons.brightness_6_rounded,
                                    'Desactiva los filtros de pantalla',
                                    'Protector ocular y Brillo extra bajo, en '
                                        'los ajustes rápidos del teléfono',
                                  ),
                                  _Item(
                                    Icons.remove_red_eye_outlined,
                                    'Anteojos o lentes de contacto',
                                    'Si los usas, mantenlos puestos en todas '
                                        'las pruebas, sin cambiarlos',
                                  ),
                                  _Item(
                                    Icons.straighten_rounded,
                                    'Teléfono a 40 cm',
                                    'La cámara te ayuda a mantener la '
                                        'distancia',
                                    last: true,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            NoticeBanner(
                              kind: StatusKind.ok,
                              icon: Icons.lock_rounded,
                              message: _signedIn
                                  ? 'Con tu cuenta, cada resultado se envía al '
                                        'servidor del proyecto para el '
                                        'estudio, como aceptaste en los '
                                        'términos. Puedes borrar tu cuenta y '
                                        'tus datos desde el menú. La cámara '
                                        'solo mide la distancia: no guarda ni '
                                        'envía imágenes.'
                                  : 'Tus datos no salen del teléfono salvo '
                                        'que tú compartas el PDF o el CSV. La '
                                        'cámara solo mide la distancia: no '
                                        'guarda ni envía imágenes.',
                            ),
                            if (onSignIn case final signIn?) ...[
                              const SizedBox(height: AppSpacing.sm),
                              TextButton.icon(
                                onPressed: signIn,
                                icon: const Icon(Icons.login_rounded),
                                label: const Text(
                                  'Iniciar sesión o crear cuenta',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ActionFooter(
              maxHeight: box.maxHeight * 0.4,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PrimaryButton(
                    label: 'Comenzar evaluación',
                    icon: Icons.arrow_forward_rounded,
                    onPressed: onStart,
                  ),
                  if (onHistory != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SecondaryButton(
                      label: 'Historial',
                      icon: Icons.history_rounded,
                      onPressed: onHistory,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({this.userName, this.menu});
  final String? userName;
  final Widget? menu;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    clipBehavior: Clip.antiAlias,
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.navy, AppColors.navyLight],
      ),
      borderRadius: BorderRadius.vertical(
        bottom: Radius.circular(AppRadius.xl),
      ),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [const BrandMark(), const Spacer(), ?menu],
            ),
            const SizedBox(height: 20),
            if (userName case final name?) ...[
              Text(
                'Hola, $name',
                style: AppText.heading.copyWith(color: AppColors.tealBright),
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
            Semantics(
              header: true,
              child: Text(
                'Eye Manager',
                style: AppText.display.copyWith(color: AppColors.onDark),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Revisa cómo está tu visión con tres pruebas guiadas, desde tu '
              'teléfono.',
              style: AppText.body.copyWith(
                fontSize: 17,
                color: AppColors.onDarkMuted,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                const _Fact(Icons.timer_outlined, 'Unos 10 minutos'),
                if (userName == null)
                  const _Fact(Icons.lock_outline_rounded, 'Todo en tu teléfono')
                else
                  const _Fact(Icons.cloud_outlined, 'Resultados en tu cuenta'),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20, color: AppColors.tealBright),
      const SizedBox(width: AppSpacing.sm),
      Flexible(
        child: Text(
          text,
          style: AppText.label.copyWith(color: AppColors.onDark),
        ),
      ),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 12),
    child: Semantics(
      header: true,
      child: Text(text, style: AppText.heading.copyWith(fontSize: 20)),
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item(this.icon, this.title, this.detail, {this.last = false});
  final IconData icon;
  final String title;
  final String detail;
  final bool last;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.label.copyWith(fontSize: 16)),
                Text(detail, style: AppText.caption),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

enum _AccountAction { logout, delete }

/// Menú de la cuenta: cerrar sesión y borrar la cuenta.
class _AccountMenu extends StatelessWidget {
  const _AccountMenu({this.onLogout, this.onDelete});
  final VoidCallback? onLogout;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) => PopupMenuButton<_AccountAction>(
    tooltip: 'Menú de la cuenta',
    icon: const Icon(Icons.account_circle_rounded, color: AppColors.onDark),
    iconSize: 32,
    onSelected: (a) => switch (a) {
      _AccountAction.logout => onLogout?.call(),
      _AccountAction.delete => onDelete?.call(),
    },
    itemBuilder: (_) => [
      if (onLogout != null)
        const PopupMenuItem(
          value: _AccountAction.logout,
          child: _MenuRow(Icons.logout_rounded, 'Cerrar sesión'),
        ),
      if (onDelete != null)
        const PopupMenuItem(
          value: _AccountAction.delete,
          child: _MenuRow(
            Icons.delete_forever_rounded,
            'Borrar mi cuenta y mis datos',
          ),
        ),
    ],
  );
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.navy),
      const SizedBox(width: 12),
      Flexible(child: Text(text)),
    ],
  );
}

/// Contenido de un aviso breve: icono y texto.
class _SnackText extends StatelessWidget {
  const _SnackText(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.onDark),
      const SizedBox(width: 12),
      Expanded(child: Text(text)),
    ],
  );
}
