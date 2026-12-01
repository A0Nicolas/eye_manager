import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Vibración breve al responder. Nunca indica si la respuesta fue correcta.
void hapticTap() => HapticFeedback.lightImpact().ignore();

/// Acción principal de la pantalla. Ocupa todo el ancho.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: FilledButton.styleFrom(
      backgroundColor: AppColors.teal,
      foregroundColor: AppColors.onDark,
      disabledBackgroundColor: AppColors.disabledSurface,
      disabledForegroundColor: AppColors.disabledInk,
      minimumSize: const Size(double.infinity, AppSpacing.control),
      padding: _padding,
      shape: _shape,
      textStyle: AppText.button,
    ),
    child: _ButtonContent(label, icon),
  );
}

/// Acción alternativa, con menos peso visual.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      backgroundColor: AppColors.surface,
      foregroundColor: AppColors.navy,
      disabledForegroundColor: AppColors.disabledInk,
      minimumSize: const Size(double.infinity, AppSpacing.control),
      padding: _padding,
      shape: _shape,
      side: BorderSide(
        color: onPressed == null ? AppColors.divider : AppColors.outline,
      ),
      textStyle: AppText.button,
    ),
    child: _ButtonContent(label, icon),
  );
}

const _padding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
const _shape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
);

class _ButtonContent extends StatelessWidget {
  const _ButtonContent(this.label, this.icon);
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 22),
        const SizedBox(width: AppSpacing.sm),
      ],
      Flexible(child: Text(label, textAlign: TextAlign.center)),
    ],
  );
}
