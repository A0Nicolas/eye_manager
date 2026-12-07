import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'tokens.dart';

/// Panel con un dibujo vectorial en un lienzo de 320×190. El texto dibujado no
/// cambia con la letra del sistema; la descripción va en [semanticLabel].
class _Scene extends StatelessWidget {
  const _Scene(this.semanticLabel, this.draw, {this.id = 0});
  final String semanticLabel;
  final void Function(Canvas) draw;
  final Object id;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: semanticLabel,
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: AspectRatio(
          aspectRatio: 320 / 190,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: CustomPaint(painter: _ScenePainter(draw, id)),
          ),
        ),
      ),
    ),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.draw, this.id);
  final void Function(Canvas) draw;
  final Object id;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill(AppColors.tealSoft));
    canvas.scale(size.width / 320, size.height / 190);
    canvas.drawCircle(
      const Offset(285, 20),
      70,
      _fill(AppColors.surface.withValues(alpha: 0.45)),
    );
    canvas.drawCircle(
      const Offset(20, 185),
      60,
      _fill(AppColors.surface.withValues(alpha: 0.45)),
    );
    draw(canvas);
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.id != id;
}

Paint _fill(Color c) => Paint()..color = c;

Paint _stroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

RRect _rr(double l, double t, double w, double h, double r) =>
    RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r));

void _text(
  Canvas canvas,
  String s,
  Offset center, {
  double size = 15,
  Color color = AppColors.navy,
}) {
  final tp = TextPainter(
    text: TextSpan(
      text: s,
      style: AppText.label.copyWith(fontSize: size, color: color, height: 1),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  tp.dispose();
}

void _arrow(Canvas canvas, Offset a, Offset b, Paint p, {double head = 8}) {
  canvas.drawLine(a, b, p);
  final dir = (a - b).direction;
  canvas.drawLine(b, b + Offset.fromDirection(dir + 0.6, head), p);
  canvas.drawLine(b, b + Offset.fromDirection(dir - 0.6, head), p);
}

/// Cabeza de perfil mirando a la derecha; el ojo queda en (x+26, y-6).
void _profile(Canvas canvas, double x, double y) {
  canvas.drawPath(
    Path()
      ..moveTo(x - 62, 190)
      ..quadraticBezierTo(x - 56, y + 62, x - 16, y + 58)
      ..quadraticBezierTo(x + 34, y + 60, x + 44, 190)
      ..close(),
    _fill(AppColors.teal),
  );
  canvas.drawRRect(_rr(x - 24, y + 14, 32, 56, 14), _fill(AppColors.skinShade));
  final face = Path()
    ..moveTo(x - 30, y - 28)
    ..quadraticBezierTo(x + 24, y - 52, x + 34, y - 18)
    ..lineTo(x + 35, y - 6)
    ..lineTo(x + 46, y + 10)
    ..quadraticBezierTo(x + 46, y + 14, x + 36, y + 15)
    ..lineTo(x + 36, y + 30)
    ..quadraticBezierTo(x + 30, y + 46, x + 8, y + 42)
    ..quadraticBezierTo(x - 26, y + 34, x - 30, y - 28)
    ..close();
  canvas.drawPath(face, _fill(AppColors.skin));
  canvas.drawPath(
    Path()
      ..moveTo(x + 36, y - 22)
      ..quadraticBezierTo(x + 30, y - 58, x - 12, y - 56)
      ..quadraticBezierTo(x - 54, y - 50, x - 48, y)
      ..quadraticBezierTo(x - 46, y + 26, x - 20, y + 30)
      ..quadraticBezierTo(x - 16, y + 4, x - 4, y - 18)
      ..quadraticBezierTo(x + 14, y - 30, x + 36, y - 22)
      ..close(),
    _fill(AppColors.hair),
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(x - 8, y + 2), width: 12, height: 17),
    _fill(AppColors.skinShade),
  );
  canvas.drawOval(
    Rect.fromCenter(center: Offset(x + 26, y - 5), width: 7, height: 9),
    _fill(AppColors.navy),
  );
  canvas.drawPath(
    Path()
      ..moveTo(x + 36, y + 25)
      ..quadraticBezierTo(x + 28, y + 28, x + 24, y + 24),
    _stroke(AppColors.skinShade, 2.5),
  );
}

/// Teléfono visto de lado, con la mano que lo sostiene.
void _phoneSide(Canvas canvas, double x, double y) {
  canvas.drawPath(
    Path()
      ..moveTo(x + 8, y + 34)
      ..quadraticBezierTo(x + 34, y + 62, x + 30, 190),
    _stroke(AppColors.skin, 20),
  );
  canvas.drawRRect(_rr(x, y - 50, 12, 104, 5), _fill(AppColors.navy));
  canvas.drawRRect(_rr(x, y - 44, 3, 92, 1.5), _fill(AppColors.tealBright));
  canvas.drawRRect(_rr(x - 5, y + 18, 24, 11, 5.5), _fill(AppColors.skinShade));
}

void _phoneFront(Canvas canvas, double x, double y, double w, double h) {
  canvas.drawRRect(_rr(x, y, w, h, 14), _fill(AppColors.navy));
  canvas.drawRRect(
    _rr(x + 5, y + 5, w - 10, h - 10, 10),
    _fill(AppColors.surface),
  );
  canvas.drawCircle(Offset(x + w / 2, y + 13), 3, _fill(AppColors.navy));
}

void _landolt(Canvas canvas, Offset c, double d, double gapAngle) {
  final r = d * 0.4;
  final half = math.asin(0.1 / 0.4);
  canvas.drawArc(
    Rect.fromCircle(center: c, radius: r),
    gapAngle + half,
    2 * math.pi - 2 * half,
    false,
    Paint()
      ..color = AppColors.testBlack
      ..style = PaintingStyle.stroke
      ..strokeWidth = d * 0.2,
  );
}

/// Teléfono a 40 cm del rostro.
class PhoneDistanceIllustration extends StatelessWidget {
  const PhoneDistanceIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Persona mirando de frente el teléfono, sostenido a 40 centímetros de '
    'sus ojos',
    (c) {
      _profile(c, 78, 92);
      _phoneSide(c, 248, 92);
      final p = _stroke(AppColors.teal, 2.5);
      for (var x = 124.0; x < 238; x += 14) {
        c.drawLine(Offset(x, 87), Offset(x + 7, 87), p);
      }
      _arrow(c, const Offset(150, 34), const Offset(106, 34), p);
      _arrow(c, const Offset(204, 34), const Offset(248, 34), p);
      _text(c, '40 cm', const Offset(177, 34), size: 17);
    },
  );
}

/// Rostro con un ojo tapado. [eye] es el ojo que se evalúa (destapado).
class CoveredEyeIllustration extends StatelessWidget {
  const CoveredEyeIllustration({super.key, required this.eye});
  final Eye eye;

  @override
  Widget build(BuildContext context) => _Scene(
    'Como en un espejo: ojo ${eye.coveredAdjective} tapado con la palma, sin '
    'presionar, y ojo ${eye.adjective} abierto',
    id: eye,
    (c) {
      // Vista de espejo: el ojo derecho está a la derecha.
      c.drawPath(
        Path()
          ..moveTo(70, 190)
          ..quadraticBezierTo(90, 142, 160, 142)
          ..quadraticBezierTo(230, 142, 250, 190)
          ..close(),
        _fill(AppColors.teal),
      );
      c.drawRRect(_rr(144, 118, 32, 40, 14), _fill(AppColors.skinShade));
      c.drawOval(
        Rect.fromCenter(center: const Offset(160, 80), width: 112, height: 138),
        _fill(AppColors.hair),
      );
      c.drawOval(
        Rect.fromCenter(center: const Offset(160, 90), width: 98, height: 112),
        _fill(AppColors.skin),
      );
      c.drawPath(
        Path()
          ..moveTo(111, 74)
          ..quadraticBezierTo(150, 66, 172, 40)
          ..quadraticBezierTo(190, 62, 209, 74)
          ..quadraticBezierTo(204, 22, 160, 22)
          ..quadraticBezierTo(116, 22, 111, 74)
          ..close(),
        _fill(AppColors.hair),
      );
      final line = _stroke(AppColors.skinShade, 3);
      c.drawPath(
        Path()
          ..moveTo(160, 90)
          ..lineTo(156, 108)
          ..lineTo(163, 108),
        line,
      );
      c.drawPath(
        Path()
          ..moveTo(146, 124)
          ..quadraticBezierTo(160, 132, 174, 124),
        line,
      );
      final openX = eye == Eye.right ? 183.0 : 137.0;
      _openEye(c, Offset(openX, 86), 27);
      final side = eye == Eye.right ? -1.0 : 1.0;
      c.save();
      c.translate(160, 0);
      c.scale(side, 1);
      c.drawPath(
        Path()
          ..moveTo(60, 190)
          ..quadraticBezierTo(112, 180, 66, 112),
        _stroke(AppColors.teal, 26),
      );
      c.drawPath(
        Path()
          ..moveTo(72, 120)
          ..lineTo(40, 104),
        _stroke(AppColors.skinShade, 20),
      );
      c.drawOval(
        Rect.fromCenter(center: const Offset(28, 86), width: 56, height: 50),
        _fill(AppColors.skinShade),
      );
      for (final (x, y) in [(6.0, 70.0), (16.0, 60.0), (28.0, 56.0)]) {
        c.drawLine(
          const Offset(30, 84),
          Offset(x, y),
          _stroke(AppColors.skinShade, 13),
        );
      }
      for (final (x, y) in [(12.0, 73.0), (22.0, 65.0)]) {
        c.drawLine(
          Offset(x, y),
          Offset(x + 10, y + 10),
          _stroke(AppColors.hair.withValues(alpha: 0.35), 1.5),
        );
      }
      c.restore();
      // Etiquetas
      final left = Offset(44, 46), right = Offset(276, 46);
      final open = eye == Eye.right ? right : left;
      final covered = eye == Eye.right ? left : right;
      _text(c, 'Mira', open, color: AppColors.teal, size: 16);
      _text(c, eye.adjective, open + const Offset(0, 19), size: 13);
      _text(c, 'Tapado', covered, color: AppColors.navy, size: 16);
      _text(c, eye.coveredAdjective, covered + const Offset(0, 19), size: 13);
    },
  );
}

void _openEye(Canvas c, Offset o, double w) {
  final h = w * 0.34;
  final path = Path()
    ..moveTo(o.dx - w / 2, o.dy)
    ..quadraticBezierTo(o.dx, o.dy - h * 2, o.dx + w / 2, o.dy)
    ..quadraticBezierTo(o.dx, o.dy + h * 2, o.dx - w / 2, o.dy)
    ..close();
  c.drawPath(path, _fill(AppColors.surface));
  c.save();
  c.clipPath(path);
  c.drawCircle(o, w * 0.25, _fill(AppColors.teal));
  c.drawCircle(o, w * 0.12, _fill(AppColors.navy));
  c.restore();
  c.drawPath(path, _stroke(AppColors.navy, w * 0.07));
}

/// Par de ojos en vista de espejo: [eye] abierto, el otro tapado.
class EyePairPainter extends CustomPainter {
  EyePairPainter(this.eye);
  final Eye eye;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * 0.42;
    final l = Offset(size.width * 0.24, size.height / 2);
    final r = Offset(size.width * 0.76, size.height / 2);
    _openEye(canvas, eye == Eye.right ? r : l, w);
    final o = eye == Eye.right ? l : r;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: o, width: w, height: w * 0.84),
        const Radius.circular(10),
      ),
      _fill(AppColors.outline),
    );
    canvas.drawLine(
      o + Offset(-w * 0.24, w * 0.2),
      o + Offset(w * 0.24, -w * 0.2),
      _stroke(AppColors.surface, 3),
    );
  }

  @override
  bool shouldRepaint(EyePairPainter old) => old.eye != eye;
}

/// Landolt-C con las cuatro flechas de respuesta.
class LandoltIllustration extends StatelessWidget {
  const LandoltIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Anillo con una abertura hacia la derecha y cuatro flechas alrededor; la '
    'flecha derecha está señalada',
    (c) {
      const o = Offset(160, 95);
      c.drawCircle(o, 48, _fill(AppColors.surface));
      _landolt(c, o, 62, 0);
      for (var i = 0; i < 4; i++) {
        final a = i * math.pi / 2;
        final on = i == 0;
        final k = o + Offset.fromDirection(a, 70);
        c.drawCircle(k, 18, _fill(on ? AppColors.teal : AppColors.surface));
        final p = _stroke(on ? AppColors.onDark : AppColors.navy, 3);
        _arrow(
          c,
          k - Offset.fromDirection(a, 8),
          k + Offset.fromDirection(a, 8),
          p,
        );
      }
      _text(c, 'Abertura', const Offset(252, 146), size: 14);
      _text(c, 'a la derecha', const Offset(252, 164), size: 14);
    },
  );
}

/// Dial astigmático.
class DialIllustration extends StatelessWidget {
  const DialIllustration({super.key});

  @override
  Widget build(BuildContext context) =>
      _Scene('Dial con líneas en forma de reloj, numeradas del 1 al 12', (c) {
        const o = Offset(160, 95);
        c.drawCircle(o, 86, _fill(AppColors.surface));
        for (var h = 1; h <= 12; h++) {
          final a = h * math.pi / 6 - math.pi / 2;
          for (final d in [-3.2, 0.0, 3.2]) {
            final n = Offset.fromDirection(a + math.pi / 2, d);
            c.drawLine(
              o + Offset.fromDirection(a, 20) + n,
              o + Offset.fromDirection(a, 62) + n,
              Paint()
                ..color = AppColors.testBlack
                ..strokeWidth = 1.6,
            );
          }
          _text(c, '$h', o + Offset.fromDirection(a, 74), size: 12);
        }
      });
}

/// Prueba duocromática.
class DuochromeIllustration extends StatelessWidget {
  const DuochromeIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Dos mitades, una roja y otra verde, con anillos negros iguales',
    (c) {
      c.save();
      c.clipRRect(_rr(50, 28, 220, 110, 20));
      c.drawRect(
        const Rect.fromLTWH(50, 28, 110, 110),
        _fill(AppColors.duoRed),
      );
      c.drawRect(
        const Rect.fromLTWH(160, 28, 110, 110),
        _fill(AppColors.duoGreen),
      );
      c.restore();
      for (final x in [105.0, 215.0]) {
        _landolt(c, Offset(x, 83), 56, x < 160 ? 0 : math.pi);
      }
      _text(c, 'Rojo', const Offset(105, 158), size: 16);
      _text(c, 'Verde', const Offset(215, 158), size: 16);
    },
  );
}

/// Lámina de color con un número y el teclado.
class PlatesIllustration extends StatelessWidget {
  const PlatesIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Lámina de puntos de colores con el número 7 y un teclado para responder',
    (c) {
      const o = Offset(112, 95);
      c.drawCircle(o, 82, _fill(AppColors.surface));
      final rnd = math.Random(4);
      for (var y = -72.0; y <= 72; y += 10.5) {
        for (var x = -72.0; x <= 72; x += 10.5) {
          final p = Offset(
            x + rnd.nextDouble() * 4 - 2,
            y + rnd.nextDouble() * 4 - 2,
          );
          final radius = 3.2 + rnd.nextDouble() * 1.9;
          if (p.distance > 73) continue;
          final bar = p.dy > -46 && p.dy < -24 && p.dx.abs() < 32;
          final stemX = 22 - (p.dy + 35) * 0.42;
          final stem = p.dy >= -24 && p.dy < 48 && (p.dx - stemX).abs() < 12;
          c.drawCircle(
            o + p,
            radius,
            _fill(bar || stem ? AppColors.plateFigure : AppColors.plateDot),
          );
        }
      }
      for (var i = 0; i < 9; i++) {
        final x = 212.0 + (i % 3) * 32, y = 47.0 + (i ~/ 3) * 34;
        final on = i == 6;
        c.drawRRect(
          _rr(x, y, 28, 30, 8),
          _fill(on ? AppColors.teal : AppColors.surface),
        );
        _text(
          c,
          '${i + 1}',
          Offset(x + 14, y + 15),
          color: on ? AppColors.onDark : AppColors.navy,
        );
      }
    },
  );
}

/// Ajuste de la distancia con una regla.
class RulerIllustration extends StatelessWidget {
  const RulerIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Regla entre el ojo y la pantalla del teléfono, con 40 centímetros de '
    'separación',
    (c) {
      _profile(c, 72, 100);
      _phoneSide(c, 256, 100);
      c.drawRRect(_rr(99, 36, 157, 26, 4), _fill(AppColors.lamp));
      c.drawRRect(_rr(99, 36, 157, 26, 4), _stroke(AppColors.navy, 1.5));
      for (var i = 1; i < 20; i++) {
        final x = 99 + i * 157 / 20;
        c.drawLine(
          Offset(x, 36),
          Offset(x, i % 5 == 0 ? 49 : 43),
          _stroke(AppColors.navy, 1.4),
        );
      }
      final dash = _stroke(AppColors.teal, 2);
      for (final (x, y0) in [(99.0, 95.0), (256.0, 66.0)]) {
        for (var y = 66.0; y < y0; y += 8) {
          c.drawLine(Offset(x, y), Offset(x, y + 4), dash);
        }
      }
      _text(c, '0', const Offset(99, 24));
      _text(c, '40 cm', const Offset(252, 24), size: 16);
    },
  );
}

/// Lugar bien iluminado, sin reflejos en la pantalla.
class GoodLightIllustration extends StatelessWidget {
  const GoodLightIllustration({super.key});

  @override
  Widget build(BuildContext context) => _Scene(
    'Habitación con una lámpara encendida que ilumina de forma pareja a la '
    'persona y al teléfono',
    (c) {
      c.drawPath(
        Path()
          ..moveTo(138, 40)
          ..lineTo(182, 40)
          ..lineTo(292, 190)
          ..lineTo(28, 190)
          ..close(),
        _fill(AppColors.lamp.withValues(alpha: 0.4)),
      );
      c.drawLine(
        const Offset(160, 0),
        const Offset(160, 22),
        _stroke(AppColors.navy, 3),
      );
      c.drawCircle(const Offset(160, 40), 9, _fill(AppColors.lamp));
      c.drawPath(
        Path()
          ..moveTo(128, 40)
          ..quadraticBezierTo(134, 18, 160, 18)
          ..quadraticBezierTo(186, 18, 192, 40)
          ..close(),
        _fill(AppColors.navy),
      );
      c.save();
      c.translate(24, 47);
      c.scale(0.76);
      _profile(c, 78, 92);
      c.restore();
      _phoneFront(c, 196, 88, 58, 96);
      _openEye(c, const Offset(225, 136), 36);
      c.drawCircle(const Offset(254, 92), 15, _fill(AppColors.success));
      c.drawPath(
        Path()
          ..moveTo(247, 92)
          ..lineTo(252, 98)
          ..lineTo(262, 87),
        _stroke(AppColors.onDark, 3),
      );
    },
  );
}

/// Emblema de la app: un ojo dentro de un anillo Landolt.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 72});
  final double size;

  @override
  // Center con heightFactor 1: dentro de una Column con stretch, el
  // SizedBox recibiría todo el ancho y el dibujo invadiría el título.
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Center(
      heightFactor: 1,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _BrandPainter()),
      ),
    ),
  );
}

class _BrandPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    // El lado menor: el dibujo nunca sale de su caja aunque no sea cuadrada.
    final d = size.shortestSide;
    canvas.drawArc(
      Rect.fromCircle(center: o, radius: d * 0.44),
      0.28,
      2 * math.pi - 0.56,
      false,
      Paint()
        ..color = AppColors.tealBright
        ..style = PaintingStyle.stroke
        ..strokeWidth = d * 0.09,
    );
    _openEye(canvas, o, d * 0.62);
  }

  @override
  bool shouldRepaint(_BrandPainter old) => false;
}
