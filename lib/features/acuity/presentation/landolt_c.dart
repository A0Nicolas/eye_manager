import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/acuity.dart';

/// Landolt-C (proporción 5:1:1) de [diameterPx] píxeles FÍSICOS, negra salvo
/// que se indique [color] (la prueba de contraste la aclara).
class LandoltC extends LeafRenderObjectWidget {
  const LandoltC({
    super.key,
    required this.diameterPx,
    required this.orientation,
    this.color = AppColors.testBlack,
  });
  final double diameterPx;
  final LandoltOrientation orientation;
  final Color color;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLandoltC(
    diameterPx,
    MediaQuery.devicePixelRatioOf(context),
    orientation,
    color,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderLandoltC).update(
        diameterPx,
        MediaQuery.devicePixelRatioOf(context),
        orientation,
        color,
      );
}

/// Es un RenderBox y no un CustomPainter porque necesita su posición global
/// para centrar la figura en un píxel físico: así la abertura, que en 0,0 mide
/// 1,19 px, cubre un píxel entero en vez de repartirse en dos grises.
class _RenderLandoltC extends RenderBox {
  _RenderLandoltC(this._px, this._dpr, this._orientation, this._color);
  double _px;
  double _dpr;
  LandoltOrientation _orientation;
  Color _color;

  void update(
    double px,
    double dpr,
    LandoltOrientation orientation,
    Color color,
  ) {
    if (px != _px || dpr != _dpr) markNeedsLayout();
    _px = px;
    _dpr = dpr;
    _orientation = orientation;
    _color = color;
    markNeedsPaint();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size.square(_px / _dpr));

  @override
  double computeMinIntrinsicWidth(double height) => _px / _dpr;
  @override
  double computeMaxIntrinsicWidth(double height) => _px / _dpr;
  @override
  double computeMinIntrinsicHeight(double width) => _px / _dpr;
  @override
  double computeMaxIntrinsicHeight(double width) => _px / _dpr;

  @override
  void performLayout() => size = computeDryLayout(constraints);

  @override
  void paint(PaintingContext context, Offset offset) {
    final local = size.center(Offset.zero);
    final shift = physicalPixelShift(this, local, _dpr);
    context.canvas.drawPath(
      landoltPath(offset + local + shift, _px / _dpr, _orientation),
      Paint()
        ..color = _color
        ..isAntiAlias = true,
    );
  }
}

/// Desplazamiento que lleva [local] al centro del píxel físico más cercano.
Offset physicalPixelShift(RenderBox box, Offset local, double dpr) {
  final global = box.localToGlobal(local);
  double snap(double v) => ((v * dpr - 0.5).round() + 0.5) / dpr;
  return Offset(snap(global.dx), snap(global.dy)) - global;
}

/// Anillo de diámetro d, grosor d/5 y abertura d/5 de lados paralelos.
Path landoltPath(Offset center, double d, LandoltOrientation orientation) {
  final outer = d / 2, inner = d * 0.3, halfGap = d / 10;
  // Ángulo de pantalla: 0 = derecha, en sentido horario (y hacia abajo).
  final a = (orientation.degrees - 90) * math.pi / 180;
  final ao = math.asin(halfGap / outer), ai = math.asin(halfGap / inner);
  // Polígono y no arcos: a 6 px el motor aproxima los arcos de forma distinta
  // según la orientación.
  const n = 128;
  Offset at(double r, double from, double sweep, int i) =>
      center + Offset.fromDirection(from + sweep * i / n, r);
  return Path()..addPolygon([
    for (var i = 0; i <= n; i++) at(outer, a + ao, 2 * (math.pi - ao), i),
    for (var i = 0; i <= n; i++) at(inner, a - ai, -2 * (math.pi - ai), i),
  ], true);
}

/// Anillo de ejemplo con la flecha que le corresponde: «si ves esto, toca
/// esto». Para instrucciones y para corregir la práctica.
class DirectionAnswerExample extends StatelessWidget {
  const DirectionAnswerExample({
    super.key,
    required this.orientation,
    required this.dpi,
    this.caption,
  });
  final LandoltOrientation orientation;

  /// Ya no se usa: el anillo de ejemplo es un dibujo de tamaño fijo.
  final double dpi;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final direction = OptotypeDirection.values.byName(orientation.name);
    return Semantics(
      container: true,
      label:
          caption ??
          'Anillo con la abertura hacia ${orientation.label}: se toca la '
              'flecha hacia ${orientation.label}',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 96,
                  height: 96,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.testWhite,
                    border: Border.all(color: AppColors.divider),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: SizedBox.square(
                    dimension: 64,
                    child: CustomPaint(
                      painter: _ExampleRingPainter(orientation),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  child: Icon(
                    Icons.double_arrow_rounded,
                    size: 32,
                    color: AppColors.inkMuted,
                  ),
                ),
                Container(
                  width: 96,
                  height: 96,
                  decoration: BoxDecoration(
                    color: AppColors.teal,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(
                    direction.icon,
                    size: 52,
                    color: AppColors.onDark,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            caption ??
                'Abertura hacia ${orientation.label} → toca la flecha hacia '
                    '${orientation.label}',
            textAlign: TextAlign.center,
            style: AppText.body,
          ),
        ],
      ),
    );
  }
}

/// Anillo de ejemplo dibujado (no es un estímulo): proporción 5:1:1.
class _ExampleRingPainter extends CustomPainter {
  _ExampleRingPainter(this.orientation);
  final LandoltOrientation orientation;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.shortestSide;
    final c = size.center(Offset.zero);
    final stroke = d / 5;
    final r = d / 2 - stroke / 2;
    final gap = math.asin((d / 10) / r) * 1.15;
    final mid = (orientation.degrees - 90) * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      mid + gap,
      2 * math.pi - 2 * gap,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = AppColors.testBlack,
    );
  }

  @override
  bool shouldRepaint(_ExampleRingPainter old) => old.orientation != orientation;
}
