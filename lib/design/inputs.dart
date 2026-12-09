import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'buttons.dart';
import 'illustrations.dart';
import 'tokens.dart';

/// Indica qué ojo se evalúa y cuál se tapa.
class EyeBadge extends StatelessWidget {
  const EyeBadge({super.key, required this.eye});
  final Eye eye;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label:
        '${eye.label}: se evalúa. Tápate el ojo ${eye.coveredAdjective}, '
        'sin presionarlo.',
    excludeSemantics: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.divider),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          // Vista de espejo: el ojo derecho queda a la derecha.
          SizedBox(
            width: 76,
            height: 40,
            child: CustomPaint(painter: EyePairPainter(eye)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Evaluamos tu ojo ${eye.adjective}',
                  style: AppText.label.copyWith(fontSize: 16),
                ),
                Text(
                  'Tápate el ${eye.coveredAdjective}, sin presionar',
                  style: AppText.caption,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Tecla neutra, sin animación, para usar junto a los estímulos.
class _TestKey extends StatelessWidget {
  const _TestKey({
    super.key,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.height = 64,
  });
  final String semanticLabel;

  /// null = deshabilitada.
  final VoidCallback? onTap;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onTap != null,
    label: semanticLabel,
    onTap: onTap == null ? null : _tap,
    excludeSemantics: true,
    child: Material(
      color: AppColors.testSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(
          color: onTap == null ? AppColors.testPressed : AppColors.testOutline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null ? null : _tap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: AppColors.testPressed,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          height: height,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: IconTheme.merge(
            data: IconThemeData(color: _ink, size: 40),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: _ink),
              child: FittedBox(fit: BoxFit.scaleDown, child: child),
            ),
          ),
        ),
      ),
    ),
  );

  Color get _ink =>
      onTap == null ? AppColors.testDisabledInk : AppColors.testInk;

  void _tap() {
    hapticTap();
    onTap!();
  }
}

/// Teclado 0–9. Si [onNone] no es null muestra "No veo número".
class NumericKeypad extends StatelessWidget {
  const NumericKeypad({
    super.key,
    required this.onDigit,
    this.enabled = true,
    this.onNone,
  });
  final ValueChanged<int> onDigit;
  final bool enabled;
  final VoidCallback? onNone;

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var row = 0; row < 3; row++) ...[
            Row(
              children: [
                for (var col = 0; col < 3; col++) ...[
                  if (col > 0) const SizedBox(width: AppSpacing.sm),
                  Expanded(child: _digit(row * 3 + col + 1)),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                SizedBox(
                  width: onNone == null
                      ? box.maxWidth
                      : (box.maxWidth - 2 * AppSpacing.sm) / 3,
                  child: _digit(0),
                ),
                if (onNone != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _TestKey(
                      semanticLabel: 'No veo número',
                      onTap: enabled ? onNone : null,
                      child: const Text(
                        'No veo número',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _digit(int d) => _TestKey(
    semanticLabel: '$d',
    onTap: enabled ? () => onDigit(d) : null,
    child: Text(
      '$d',
      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
    ),
  );
}

/// Cuenta atrás. No se anima sola: dibuja el valor recibido.
class CountdownRing extends StatelessWidget {
  const CountdownRing({
    super.key,
    required this.remaining,
    required this.seconds,
    this.size = 56,
  });

  /// Fracción restante, de 0 a 1.
  final double remaining;
  final int seconds;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: seconds == 1 ? 'Queda 1 segundo' : 'Quedan $seconds segundos',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _RingPainter(remaining.clamp(0, 1).toDouble()),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$seconds',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.testInk,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.remaining);
  final double remaining;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(3);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..color = AppColors.testPressed;
    canvas.drawOval(rect, p);
    p.color = AppColors.testInk;
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * remaining, false, p);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.remaining != remaining;
}

/// Hacia dónde apunta la abertura de la Landolt-C, en sentido horario desde
/// arriba. Mismos nombres que `LandoltOrientation`.
enum OptotypeDirection {
  up('arriba', Icons.arrow_upward_rounded),
  upRight('arriba a la derecha', Icons.north_east_rounded),
  right('la derecha', Icons.arrow_forward_rounded),
  downRight('abajo a la derecha', Icons.south_east_rounded),
  down('abajo', Icons.arrow_downward_rounded),
  downLeft('abajo a la izquierda', Icons.south_west_rounded),
  left('la izquierda', Icons.arrow_back_rounded),
  upLeft('arriba a la izquierda', Icons.north_west_rounded);

  const OptotypeDirection(this.label, this.icon);

  /// Se lee tras "hacia".
  final String label;
  final IconData icon;

  bool get diagonal => index.isOdd;
}

/// Control de respuesta de la Landolt-C: teclado 3 × 3 con las 8 direcciones
/// alrededor y «No la distingo» en el centro (docs/contexto/03). Botones de
/// 76 dp de alto separados 8 dp.
class DirectionPad extends StatelessWidget {
  const DirectionPad({
    super.key,
    required this.onDirection,
    this.onUnsure,
    this.enabled = true,
    this.diagonals = true,
    this.unsureLabel = 'No la distingo',
  });
  final ValueChanged<OptotypeDirection> onDirection;

  /// null oculta «No la distingo».
  final VoidCallback? onUnsure;

  /// Texto de la tecla central, p. ej. «No la veo» en la prueba de contraste.
  final String unsureLabel;
  final bool enabled;

  /// false deshabilita las diagonales: en tamaños pequeños solo hay 4
  /// direcciones posibles.
  final bool diagonals;

  static const unsureKey = ValueKey('unsure');
  static const double keyHeight = 76;

  /// Posición de cada dirección en la rejilla; null = centro.
  static const _grid = [
    [OptotypeDirection.upLeft, OptotypeDirection.up, OptotypeDirection.upRight],
    [OptotypeDirection.left, null, OptotypeDirection.right],
    [
      OptotypeDirection.downLeft,
      OptotypeDirection.down,
      OptotypeDirection.downRight,
    ],
  ];

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 400),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          for (final row in _grid)
            Row(
              spacing: AppSpacing.sm,
              children: [for (final d in row) Expanded(child: _cell(d))],
            ),
        ],
      ),
    ),
  );

  Widget _cell(OptotypeDirection? d) {
    if (d == null) {
      if (onUnsure == null) return const SizedBox(height: keyHeight);
      return _TestKey(
        key: unsureKey,
        semanticLabel: unsureLabel,
        height: keyHeight,
        onTap: enabled ? onUnsure : null,
        child: SizedBox(
          width: 96,
          child: Text(
            unsureLabel,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
    final available = diagonals || !d.diagonal;
    return _TestKey(
      key: ValueKey(d),
      semanticLabel: available
          ? 'Abertura hacia ${d.label}'
          : 'Abertura hacia ${d.label}, no disponible en este tamaño',
      height: keyHeight,
      onTap: enabled && available ? () => onDirection(d) : null,
      child: Icon(d.icon),
    );
  }
}

/// Opción de una elección única.
class ChoiceTile extends StatelessWidget {
  const ChoiceTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.leading,
    this.subtitle,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Widget? leading;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    checked: selected,
    enabled: onTap != null,
    label: subtitle == null ? label : '$label. $subtitle',
    onTap: onTap == null ? null : _tap,
    excludeSemantics: true,
    child: Material(
      color: selected ? AppColors.surfaceMuted : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(
          color: selected ? AppColors.navy : AppColors.outline,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap == null ? null : _tap,
        splashFactory: NoSplash.splashFactory,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                if (leading != null) ...[leading!, const SizedBox(width: 12)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: AppText.label.copyWith(
                          fontSize: 18,
                          color: onTap == null
                              ? AppColors.disabledInk
                              : AppColors.ink,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: AppText.caption),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 28,
                  color: selected ? AppColors.navy : AppColors.outline,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  void _tap() {
    hapticTap();
    onTap!();
  }
}
