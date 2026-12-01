import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../acuity/domain/acuity.dart';
import '../../acuity/presentation/landolt_c.dart';

/// Primarios puros de la duocromática. El verde se atenúa para igualar la
/// luminancia relativa sRGB del rojo (0,2126 y 0,2118).
const duochromeRed = Color(0xFFFF0000);
const duochromeGreen = Color(0xFF009400);

/// Dial astigmático: 12 radios de igual grosor con su hora.
class AstigmaticDial extends StatelessWidget {
  const AstigmaticDial({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Dial de líneas numeradas del 1 al 12, como un reloj',
    child: const _Dial(),
  );
}

class _Dial extends LeafRenderObjectWidget {
  const _Dial();

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDial(MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderDial).dpr = MediaQuery.devicePixelRatioOf(
        context,
      );
}

/// RenderBox por lo mismo que LandoltC: con el centro en un píxel físico, las
/// líneas vertical y horizontal se dibujan con idéntico borde.
class _RenderDial extends RenderBox {
  _RenderDial(this._dpr);
  double _dpr;

  set dpr(double value) {
    if (value == _dpr) return;
    _dpr = value;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final local = size.center(Offset.zero);
    final c = offset + local + physicalPixelShift(this, local, _dpr);
    final labelR = size.shortestSide / 2 - AppSpacing.md;
    final outer = labelR - AppSpacing.md, inner = outer * 0.15;
    final p = Paint()
      ..color = AppColors.testBlack
      // Número entero de píxeles físicos, el mismo para todas las líneas.
      ..strokeWidth = (AppSpacing.xs / 2 * _dpr).roundToDouble() / _dpr;
    for (var h = 1; h <= 12; h++) {
      final dir = Offset.fromDirection(h * math.pi / 6 - math.pi / 2);
      canvas.drawLine(c + dir * inner, c + dir * outer, p);
      final tp = TextPainter(
        text: TextSpan(
          text: '$h',
          style: AppText.label.copyWith(color: AppColors.testBlack),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + dir * labelR - tp.size.center(Offset.zero));
      tp.dispose();
    }
  }
}

/// Mitad roja a la izquierda y verde a la derecha, con los mismos anillos.
class DuochromePanel extends StatelessWidget {
  const DuochromePanel({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        'Anillos negros iguales, sobre rojo a la izquierda y sobre verde a '
        'la derecha',
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _Half(duochromeRed)),
        Expanded(child: _Half(duochromeGreen)),
      ],
    ),
  );
}

class _Half extends StatelessWidget {
  const _Half(this.color);
  final Color color;

  static const _rows = [
    (AppSpacing.xl, LandoltOrientation.right, LandoltOrientation.up),
    (AppSpacing.lg, LandoltOrientation.down, LandoltOrientation.left),
    (AppSpacing.md, LandoltOrientation.left, LandoltOrientation.right),
    (AppSpacing.sm, LandoltOrientation.up, LandoltOrientation.down),
  ];

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: color,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Column(
            children: [
              for (final (size, a, b) in _rows)
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.xs),
                  child: Row(
                    children: [
                      LandoltC(diameterPx: size * dpr, orientation: a),
                      const SizedBox(width: AppSpacing.md),
                      LandoltC(diameterPx: size * dpr, orientation: b),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
