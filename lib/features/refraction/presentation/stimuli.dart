import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../acuity/domain/acuity.dart';
import '../../acuity/presentation/landolt_c.dart';
import '../domain/refraction.dart';

/// Fondos de la duocromática, más oscuros que los primarios puros y de
/// luminancia relativa sRGB casi igual (WCAG 2.x): #B00000 = 0,0923 y
/// #006500 = 0,0931. El #00A000 propuesto en la investigación (sección B)
/// tiene 0,2514, casi 3 veces la del rojo, y haría que los anillos se vieran
/// con más contraste sobre verde; por eso se usa #006500. Regla propia del
/// prototipo.
const duochromeRed = Color(0xFFB00000);
const duochromeGreen = Color(0xFF006500);

/// Dial astigmático: 12 tríos de líneas paralelas negras sobre blanco, con su
/// hora y un disco central vacío, girados [rotationDeg] grados en sentido
/// horario (los números giran con su trío). El grosor de línea y el diámetro
/// son físicos y se calculan con [dpi] (ver domain/refraction.dart).
class AstigmaticDial extends StatelessWidget {
  const AstigmaticDial({super.key, required this.dpi, this.rotationDeg = 0});
  final double dpi;
  final int rotationDeg;

  /// Margen para los números alrededor de las líneas, en píxeles lógicos.
  static const double labelMargin = 24;

  /// Diámetro de las líneas en píxeles lógicos dentro de un cuadrado de lado
  /// [side]: [dialDiameterMm] si cabe, y si no, lo que deje el margen.
  static double diameter(double side, double dpi, double dpr) => math.max(
    0,
    math.min(mmToPx(dialDiameterMm, dpi) / dpr, side - 2 * labelMargin),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label:
        'Dial de 12 grupos de tres líneas, numerados del 1 al 12 como un '
        'reloj',
    child: _Dial(dpi, rotationDeg),
  );
}

class _Dial extends LeafRenderObjectWidget {
  const _Dial(this.dpi, this.rotationDeg);
  final double dpi;
  final int rotationDeg;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDial(MediaQuery.devicePixelRatioOf(context), dpi, rotationDeg);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderDial).update(
        MediaQuery.devicePixelRatioOf(context),
        dpi,
        rotationDeg,
      );
}

/// RenderBox por lo mismo que LandoltC: con el centro en un píxel físico, las
/// líneas vertical y horizontal se dibujan con idéntico borde.
class _RenderDial extends RenderBox {
  _RenderDial(this._dpr, this._dpi, this._rotationDeg);
  double _dpr;
  double _dpi;
  int _rotationDeg;

  void update(double dpr, double dpi, int rotationDeg) {
    if (dpr == _dpr && dpi == _dpi && rotationDeg == _rotationDeg) return;
    _dpr = dpr;
    _dpi = dpi;
    _rotationDeg = rotationDeg;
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
    // Grosor entero en píxeles físicos, igual para todas las líneas. Con
    // grosor par, el centro va al borde entre píxeles para que las líneas
    // horizontales y verticales cubran píxeles enteros.
    final w = dialLineWidthPx(_dpi);
    final half = w.isEven ? Offset(0.5, 0.5) / _dpr : Offset.zero;
    final c = offset + local + physicalPixelShift(this, local, _dpr) + half;
    final outer = AstigmaticDial.diameter(size.shortestSide, _dpi, _dpr) / 2;
    final inner = outer * dialCenterFraction;
    final labelR = outer + AstigmaticDial.labelMargin / 2;
    final lw = w / _dpr;
    final p = Paint()
      ..color = AppColors.testBlack
      ..strokeWidth = lw
      ..strokeCap = StrokeCap.butt;
    for (var h = 1; h <= 12; h++) {
      final dir = Offset.fromDirection(
        h * math.pi / 6 - math.pi / 2 + _rotationDeg * math.pi / 180,
      );
      final across = Offset(-dir.dy, dir.dx);
      // Trío: líneas de grosor w separadas por un espacio igual.
      for (var k = -1; k <= 1; k++) {
        final o = c + across * (2 * lw * k);
        canvas.drawLine(o + dir * inner, o + dir * outer, p);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '$h',
          style: AppText.label.copyWith(
            color: AppColors.testBlack,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, c + dir * labelR - tp.size.center(Offset.zero));
      tp.dispose();
    }
  }
}

/// Una mitad roja y otra verde, con los mismos anillos Landolt de tamaño
/// físico (filas de [duoRowsCenti]). [redOnLeft] elige el lado del rojo.
class DuochromePanel extends StatelessWidget {
  const DuochromePanel({super.key, required this.dpi, this.redOnLeft = true});
  final double dpi;
  final bool redOnLeft;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: redOnLeft
        ? 'Anillos negros pequeños iguales, sobre rojo a la izquierda y sobre '
              'verde a la derecha'
        : 'Anillos negros pequeños iguales, sobre verde a la izquierda y '
              'sobre rojo a la derecha',
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _Half(redOnLeft ? duochromeRed : duochromeGreen, dpi)),
        Expanded(child: _Half(redOnLeft ? duochromeGreen : duochromeRed, dpi)),
      ],
    ),
  );
}

class _Half extends StatelessWidget {
  const _Half(this.color, this.dpi);
  final Color color;
  final double dpi;

  /// Orientaciones fijas por fila, iguales en las dos mitades.
  static const _orientations = [
    [LandoltOrientation.right, LandoltOrientation.up, LandoltOrientation.left],
    [LandoltOrientation.down, LandoltOrientation.left, LandoltOrientation.up],
  ];

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: color,
    // Sin FittedBox: el tamaño de los anillos es físico y no se escala.
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.lg,
        children: [
          for (final (row, centi) in duoRowsCenti.indexed)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.md,
              children: [
                for (final o in _orientations[row])
                  LandoltC(
                    diameterPx: optotypeDiameterPxCenti(centi, dpi),
                    orientation: o,
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}
