import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/cct.dart';

/// Campo de puntos de la prueba adaptativa. Mide [diameterPx] píxeles
/// físicos (4,3° de C a 40 cm) si caben; si no, el mayor círculo disponible.
/// Sin [diameterPx] (dpi desconocido) usa todo el espacio.
class CctView extends StatelessWidget {
  const CctView({super.key, required this.dots, this.diameterPx});
  final List<CctDot> dots;
  final double? diameterPx;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final available = box.biggest.shortestSide;
        final wanted = diameterPx == null ? available : diameterPx! / dpr;
        final side = math.min(available, wanted);
        return Center(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(side),
                painter: _DotsPainter(dots),
                isComplex: true,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.dots);
  final List<CctDot> dots;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = size.center(Offset.zero);
    final paint = Paint();
    for (final dot in dots) {
      canvas.drawCircle(
        center + Offset(dot.x, dot.y) * radius,
        dot.r * radius,
        paint..color = Color(dot.argb),
      );
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.dots != dots;
}
