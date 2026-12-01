import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.color = AppColors.surface,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      boxShadow: AppShadows.card,
    ),
    child: Padding(
      padding: padding,
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

/// Etiqueta de estado: siempre icono y texto.
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.kind});
  final String label;
  final StatusKind kind;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(8, 4, 12, 4),
    decoration: BoxDecoration(
      color: kind.soft,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(kind.icon, size: 18, color: kind.color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: AppText.label.copyWith(color: kind.color)),
        ),
      ],
    ),
  );
}

/// Aviso dentro del contenido.
class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.message,
    this.kind = StatusKind.info,
    this.icon,
  });
  final String message;
  final StatusKind kind;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: kind.soft,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ?? kind.icon,
            size: 22,
            color: kind.color,
            semanticLabel: kind.defaultLabel,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: AppText.body.copyWith(fontSize: 15, height: 1.4),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Icono dentro de un cuadrado redondeado.
class IconBadge extends StatelessWidget {
  const IconBadge({
    super.key,
    required this.icon,
    this.color = AppColors.teal,
    this.background = AppColors.tealSoft,
  });
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: color, size: 24),
  );
}

/// Fila de una condición del entorno: distancia, brillo o luz.
class ConditionTile extends StatelessWidget {
  const ConditionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.kind,
    this.hint,
    this.statusLabel,
  });
  final IconData icon;
  final String title;
  final String value;
  final StatusKind kind;

  /// Qué hacer para cumplir la condición.
  final String? hint;

  /// Texto del estado; por defecto el de [kind].
  final String? statusLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    child: AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconBadge(icon: icon, color: kind.color, background: kind.soft),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.xs,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppText.caption),
                          Text(value, style: AppText.heading),
                        ],
                      ),
                      StatusChip(
                        label: statusLabel ?? kind.defaultLabel,
                        kind: kind,
                      ),
                    ],
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(hint!, style: AppText.caption),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Resultado de una prueba.
class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.title,
    required this.kind,
    required this.headline,
    this.detail,
    this.child,
    this.icon,
    this.statusLabel,
  });
  final String title;
  final StatusKind kind;
  final String headline;
  final String? detail;
  final Widget? child;
  final IconData? icon;

  /// Si se indica, muestra además una etiqueta de estado.
  final String? statusLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(
                icon: icon ?? kind.icon,
                color: kind.color,
                background: kind.soft,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: AppText.label.copyWith(color: AppColors.inkMuted),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(headline, style: AppText.title.copyWith(fontSize: 22)),
          if (statusLabel != null) ...[
            const SizedBox(height: AppSpacing.sm),
            StatusChip(label: statusLabel!, kind: kind),
          ],
          if (detail != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(detail!, style: AppText.bodyMuted),
          ],
          if (child != null) ...[const SizedBox(height: AppSpacing.md), child!],
        ],
      ),
    ),
  );
}
