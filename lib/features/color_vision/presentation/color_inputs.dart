import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';

/// Tecla neutra, sin animación, con el estilo de las teclas de las pruebas.
class ColorKey extends StatelessWidget {
  const ColorKey({
    super.key,
    required this.semanticLabel,
    required this.onTap,
    required this.child,
    this.height = 64,
    this.selected,
  });
  final String semanticLabel;

  /// null = deshabilitada.
  final VoidCallback? onTap;
  final Widget child;
  final double height;

  /// Tecla de alternar: null = no lo es; true = marcada (borde grueso y
  /// fondo gris, además del icono y el texto que ponga [child]).
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final ink = onTap == null ? AppColors.testDisabledInk : AppColors.testInk;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      selected: selected,
      onTap: onTap == null ? null : _tap,
      excludeSemantics: true,
      child: Material(
        color: selected == true ? AppColors.testPressed : AppColors.testSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: BorderSide(
            width: selected == true ? 3 : 1,
            color: onTap == null
                ? AppColors.testPressed
                : selected == true
                ? AppColors.testInk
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
              data: IconThemeData(color: ink, size: 36),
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

  /// En pantallas bajas las teclas se reducen para que la lámina no quede
  /// pequeña.
  static double keyHeightFor(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 700 ? 52 : 64;

  @override
  Widget build(BuildContext context) {
    final h = keyHeightFor(context);
    return Center(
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
                    Expanded(child: _digit(row * 3 + col + 1, h)),
                ],
              ),
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: _digit(0, h)),
                Expanded(
                  child: ColorKey(
                    key: doneKey,
                    semanticLabel: doneLabel,
                    height: h,
                    onTap: enabled ? onDone : null,
                    child: const Text(doneLabel, style: _labelStyle),
                  ),
                ),
                Expanded(
                  child: ColorKey(
                    key: noneKey,
                    semanticLabel: noneLabel,
                    height: h,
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
  }

  static const _labelStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  Widget _digit(int d, double h) => ColorKey(
    key: digitKey(d),
    semanticLabel: '$d',
    height: h,
    onTap: enabled ? () => onDigit(d) : null,
    child: Text(
      '$d',
      style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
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
            width: 36,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.testOutline),
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Text(
              i < digits.length ? '${digits[i]}' : '',
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: AppColors.testInk,
              ),
            ),
          ),
      ],
    ),
  );
}

/// Respuesta de la escalera: un botón por cuadrante (se marca y desmarca),
/// «No veo ninguna» y «Listo».
class QuadrantPad extends StatelessWidget {
  const QuadrantPad({
    super.key,
    required this.selected,
    required this.onToggle,
    required this.onNone,
    required this.onDone,
    this.enabled = true,
  });

  /// Cuadrantes marcados (0 = arriba izquierda … 3 = abajo derecha).
  final Set<int> selected;
  final ValueChanged<int> onToggle;
  final VoidCallback onNone;

  /// null = «Listo» deshabilitado (sin cuadrantes marcados).
  final VoidCallback? onDone;
  final bool enabled;

  static const noneLabel = 'No veo ninguna';
  static const doneLabel = 'Listo';
  static const selectedLabel = 'Marcado';
  static const noneKey = ValueKey('quadrant-none');
  static const doneKey = ValueKey('quadrant-done');
  static ValueKey<String> quadrantKey(int q) => ValueKey('quadrant-$q');

  static const quadrantNames = [
    'Arriba izquierda',
    'Arriba derecha',
    'Abajo izquierda',
    'Abajo derecha',
  ];
  static const _icons = [
    Icons.north_west_rounded,
    Icons.north_east_rounded,
    Icons.south_west_rounded,
    Icons.south_east_rounded,
  ];
  static const double keyHeight = 68;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height < 700 ? 56.0 : keyHeight;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: AppSpacing.sm,
          children: [
            for (final row in [0, 2])
              Row(
                spacing: AppSpacing.sm,
                children: [
                  for (final q in [row, row + 1])
                    Expanded(child: _quadrant(q, h)),
                ],
              ),
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(
                  child: ColorKey(
                    key: noneKey,
                    semanticLabel: noneLabel,
                    height: h,
                    onTap: enabled ? onNone : null,
                    child: const Text(
                      'No veo\nninguna',
                      textAlign: TextAlign.center,
                      style: _labelStyle,
                    ),
                  ),
                ),
                Expanded(
                  child: ColorKey(
                    key: doneKey,
                    semanticLabel: doneLabel,
                    height: h,
                    onTap: enabled ? onDone : null,
                    child: const Text(doneLabel, style: _labelStyle),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static const _labelStyle = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    height: 1.1,
  );

  Widget _quadrant(int q, double h) {
    final on = selected.contains(q);
    return ColorKey(
      key: quadrantKey(q),
      semanticLabel: 'Figura ${quadrantNames[q].toLowerCase()}',
      height: h,
      selected: on,
      onTap: enabled ? () => onToggle(q) : null,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(on ? Icons.check_circle_rounded : _icons[q], size: 30),
          Text(
            on ? '${quadrantNames[q]}\n$selectedLabel' : quadrantNames[q],
            style: _labelStyle.copyWith(fontSize: 17),
          ),
        ],
      ),
    );
  }
}
