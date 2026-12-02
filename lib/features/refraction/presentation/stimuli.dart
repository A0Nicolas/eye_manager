import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../acuity/domain/acuity.dart';
import '../../acuity/presentation/landolt_c.dart';

/// Primarios puros de la duocromática. El verde se atenúa para igualar la
/// luminancia relativa sRGB del rojo (0,2126 y 0,2118).
const duochromeRed = Color(0xFFFF0000);
const duochromeGreen = Color(0xFF009400);

/// Dial astigmático: 12 radios de igual grosor con su hora, girados
/// [rotationDeg] grados en sentido horario (los números giran con su línea).
class AstigmaticDial extends StatelessWidget {
  const AstigmaticDial({super.key, this.rotationDeg = 0});
  final int rotationDeg;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: 'Dial de líneas numeradas del 1 al 12, como un reloj',
    child: _Dial(rotationDeg),
  );
}

class _Dial extends LeafRenderObjectWidget {
  const _Dial(this.rotationDeg);
  final int rotationDeg;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDial(MediaQuery.devicePixelRatioOf(context), rotationDeg);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderDial)
        ..dpr = MediaQuery.devicePixelRatioOf(context)
        ..rotationDeg = rotationDeg;
}

/// RenderBox por lo mismo que LandoltC: con el centro en un píxel físico, las
/// líneas vertical y horizontal se dibujan con idéntico borde.
class _RenderDial extends RenderBox {
  _RenderDial(this._dpr, this._rotationDeg);
  double _dpr;
  int _rotationDeg;

  set dpr(double value) {
    if (value == _dpr) return;
    _dpr = value;
    markNeedsPaint();
  }

  set rotationDeg(int value) {
    if (value == _rotationDeg) return;
    _rotationDeg = value;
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
      final dir = Offset.fromDirection(
        h * math.pi / 6 - math.pi / 2 + _rotationDeg * math.pi / 180,
      );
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

/// Una mitad roja y otra verde, con los mismos anillos. [redOnLeft] elige
/// el lado del rojo.
class DuochromePanel extends StatelessWidget {
  const DuochromePanel({super.key, this.redOnLeft = true});
  final bool redOnLeft;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: redOnLeft
        ? 'Anillos negros iguales, sobre rojo a la izquierda y sobre verde a '
              'la derecha'
        : 'Anillos negros iguales, sobre verde a la izquierda y sobre rojo a '
              'la derecha',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _Half(redOnLeft ? duochromeRed : duochromeGreen)),
        Expanded(child: _Half(redOnLeft ? duochromeGreen : duochromeRed)),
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
