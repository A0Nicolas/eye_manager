import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../domain/acuity.dart';

/// Landolt-C negra (proporción 5:1:1) de [diameterPx] píxeles FÍSICOS.
class LandoltC extends LeafRenderObjectWidget {
  const LandoltC({
    super.key,
    required this.diameterPx,
    required this.orientation,
  });
  final double diameterPx;
  final LandoltOrientation orientation;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLandoltC(
    diameterPx,
    MediaQuery.devicePixelRatioOf(context),
    orientation,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderLandoltC).update(
        diameterPx,
        MediaQuery.devicePixelRatioOf(context),
        orientation,
      );
}

/// Es un RenderBox y no un CustomPainter porque necesita su posición global
/// para centrar la figura en un píxel físico: así la abertura, que en 0,0 mide
/// 1,19 px, cubre un píxel entero en vez de repartirse en dos grises.
class _RenderLandoltC extends RenderBox {
  _RenderLandoltC(this._px, this._dpr, this._orientation);
  double _px;
  double _dpr;
  LandoltOrientation _orientation;

  void update(double px, double dpr, LandoltOrientation orientation) {
    if (px != _px || dpr != _dpr) markNeedsLayout();
    _px = px;
    _dpr = dpr;
    _orientation = orientation;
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
        ..color = AppColors.testBlack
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
  final a = switch (orientation) {
    LandoltOrientation.right => 0.0,
    LandoltOrientation.down => math.pi / 2,
    LandoltOrientation.left => math.pi,
    LandoltOrientation.up => -math.pi / 2,
  };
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
