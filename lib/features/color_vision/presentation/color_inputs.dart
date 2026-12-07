import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/cct.dart';

/// Tecla neutra, sin animación, con el estilo de las teclas de las pruebas.
class ColorKey extends StatelessWidget {
  const ColorKey({
    super.key,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.height = 52,
  });
  final String semanticLabel;

  /// null = deshabilitada.
  final VoidCallback? onTap;
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = onTap == null ? AppColors.testDisabledInk : AppColors.testInk;
    return Semantics(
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
            color: onTap == null
                ? AppColors.testPressed
                : AppColors.testOutline,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null ? null : _tap,
          splashFactory: NoSplash.splashFactory,
          highlightColor: AppColors.testPressed,
          child: Container(
            height: height,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: IconTheme.merge(
              data: IconThemeData(color: ink, size: 32),
              child: DefaultTextStyle.merge(
                style: TextStyle(color: ink),
                child: FittedBox(fit: BoxFit.scaleDown, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _tap() {
    hapticTap();
    onTap!();
  }
}

/// Teclado de las láminas: 0–9, «Listo» (para enviar una sola cifra en una
/// lámina de 2) y «No veo número».
class PlateKeypad extends StatelessWidget {
  const PlateKeypad({
    super.key,
    required this.onDigit,
    required this.onNone,
    required this.onDone,
    this.enabled = true,
  });
  final ValueChanged<int> onDigit;
  final VoidCallback onNone;

  /// null = «Listo» deshabilitado.
  final VoidCallback? onDone;
  final bool enabled;

  static const noneLabel = 'No veo número';
  static const doneLabel = 'Listo';
  static const noneKey = ValueKey('plate-none');
  static const doneKey = ValueKey('plate-done');
  static ValueKey<String> digitKey(int d) => ValueKey('digit-$d');

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          for (var row = 0; row < 3; row++)
            Row(
              spacing: AppSpacing.sm,
              children: [
                for (var col = 0; col < 3; col++)
                  Expanded(child: _digit(row * 3 + col + 1)),
              ],
            ),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: _digit(0)),
              Expanded(
                child: ColorKey(
                  key: doneKey,
                  semanticLabel: doneLabel,
                  onTap: enabled ? onDone : null,
                  child: const Text(doneLabel, style: _labelStyle),
                ),
              ),
              Expanded(
                child: ColorKey(
                  key: noneKey,
                  semanticLabel: noneLabel,
                  onTap: enabled ? onNone : null,
                  child: const Text(
                    'No veo\nnúmero',
                    textAlign: TextAlign.center,
                    style: _labelStyle,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  static const _labelStyle = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  Widget _digit(int d) => ColorKey(
    key: digitKey(d),
    semanticLabel: '$d',
    onTap: enabled ? () => onDigit(d) : null,
    child: Text(
      '$d',
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
    ),
  );
}

/// Casillas con las cifras escritas en la lámina actual.
class EntrySlots extends StatelessWidget {
  const EntrySlots({super.key, required this.slots, required this.digits});
  final int slots;
  final List<int> digits;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: digits.isEmpty
        ? 'Número de $slots ${slots == 1 ? 'cifra' : 'cifras'}'
        : 'Escrito: ${digits.join()}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xs,
      children: [
        for (var i = 0; i < slots; i++)
          Container(
            width: 30,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.testOutline),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              i < digits.length ? '${digits[i]}' : '',
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: AppColors.testInk,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Respuesta de la C: 4 direcciones en cruz y «No la veo» en el centro.
class GapPad extends StatelessWidget {
  const GapPad({
    super.key,
    required this.onGap,
    required this.onNone,
    this.enabled = true,
  });
  final ValueChanged<CctGap> onGap;
  final VoidCallback onNone;
  final bool enabled;

  static const noneLabel = 'No la veo';
  static const double keyHeight = 60;

  static const _icons = {
    CctGap.up: (Icons.arrow_upward_rounded, 'arriba'),
    CctGap.right: (Icons.arrow_forward_rounded, 'la derecha'),
    CctGap.down: (Icons.arrow_downward_rounded, 'abajo'),
    CctGap.left: (Icons.arrow_back_rounded, 'la izquierda'),
  };

  @override
  Widget build(BuildContext context) => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          _row([null, CctGap.up, null]),
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(child: _gap(CctGap.left)),
              Expanded(
                child: ColorKey(
                  key: const ValueKey(noneLabel),
                  semanticLabel: noneLabel,
                  height: keyHeight,
                  onTap: enabled ? onNone : null,
                  child: const Text(
                    noneLabel,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Expanded(child: _gap(CctGap.right)),
            ],
          ),
          _row([null, CctGap.down, null]),
        ],
      ),
    ),
  );

  Widget _row(List<CctGap?> gaps) => Row(
    spacing: AppSpacing.sm,
    children: [
      for (final g in gaps)
        Expanded(
          child: g == null ? const SizedBox(height: keyHeight) : _gap(g),
        ),
    ],
  );

  Widget _gap(CctGap g) {
    final (icon, label) = _icons[g]!;
    return ColorKey(
      key: ValueKey(g),
      semanticLabel: 'Abertura hacia $label',
      height: keyHeight,
      onTap: enabled ? () => onGap(g) : null,
      child: Icon(icon),
    );
  }
}
