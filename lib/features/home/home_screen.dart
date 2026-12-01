import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';

/// Pantalla de inicio.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onStart, this.onHistory});
  final VoidCallback onStart;

  /// null oculta el acceso al historial.
  final VoidCallback? onHistory;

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
                    const _Hero(),
                    SafeArea(
                      top: false,
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: const [
                            NoticeBanner(
                              kind: StatusKind.warning,
                              icon: Icons.health_and_safety_rounded,
                              message:
                                  'Es una orientación, no un diagnóstico. No '
                                  'reemplaza el examen de un profesional de '
                                  'la salud visual.',
                            ),
                            SizedBox(height: AppSpacing.lg),
                            _SectionTitle('Tres pruebas'),
                            AppCard(
                              child: Column(
                                children: [
                                  _Item(
                                    Icons.visibility_rounded,
                                    'Agudeza visual',
                                    'Indica hacia dónde se abre un anillo',
                                  ),
                                  _Item(
                                    Icons.blur_on_rounded,
                                    'Refracción',
                                    'Compara líneas y fondos de color',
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
                            SizedBox(height: AppSpacing.lg),
                            _SectionTitle('Antes de empezar'),
                            AppCard(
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
                            SizedBox(height: AppSpacing.lg),
                            NoticeBanner(
                              kind: StatusKind.ok,
                              icon: Icons.lock_rounded,
                              message:
                                  'Tus datos no salen del teléfono salvo que '
                                  'tú compartas el PDF o el CSV. La cámara '
                                  'solo mide la distancia: no guarda ni envía '
                                  'imágenes.',
                            ),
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
  const _Hero();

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
            const BrandMark(),
            const SizedBox(height: 20),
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
            const Wrap(
              spacing: AppSpacing.md,
              runSpacing: AppSpacing.sm,
              children: [
                _Fact(Icons.timer_outlined, 'Unos 10 minutos'),
                _Fact(Icons.lock_outline_rounded, 'Todo en tu teléfono'),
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
