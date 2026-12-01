import 'package:material_ui/material_ui.dart';

import '../domain/plates.dart';

/// Dibuja una lámina en el mayor círculo disponible. No depende del tamaño de
/// letra ni describe su contenido al lector de pantalla.
class PlateView extends StatelessWidget {
  const PlateView({super.key, required this.plate});
  final Plate plate;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PlatePainter(plate),
        isComplex: true,
      ),
    ),
  );
}

class _PlatePainter extends CustomPainter {
  _PlatePainter(this.plate);
  final Plate plate;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = size.center(Offset.zero);
    final paint = Paint();
    for (final dot in plate.dots) {
      canvas.drawCircle(
        center + Offset(dot.x, dot.y) * radius,
        dot.r * radius,
        paint..color = Color(dot.argb),
      );
    }
  }

  @override
  bool shouldRepaint(_PlatePainter old) => old.plate != plate;
}
