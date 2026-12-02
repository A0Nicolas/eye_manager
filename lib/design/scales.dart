import 'package:material_ui/material_ui.dart';

import '../core/models.dart';
import 'tokens.dart';

String _decimal(int centi) =>
    (centi / 100).toStringAsFixed(2).replaceAll('.', ',');

/// Escala LogMAR 1,0 → 0,0 en celdas de una línea (0,1). [centi] en
/// centésimas; null = peor que 1,0. Un valor entre dos líneas ocupa la celda
/// de la línea peor, para que 0,32 no se vea en la zona de 0,30.
class LogMarScale extends StatelessWidget {
  const LogMarScale({
    super.key,
    required this.centi,
    this.label,
    this.neutral = false,
  });
  final int? centi;

  /// Sesión no válida: muestra el valor sin clasificarlo.
  final bool neutral;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final c = centi;
    final value = c == null ? 'Peor que 1,0' : _decimal(c);
    const limit = Protocol.referralAboveCenti;
    final ok = c != null && c <= limit;
    // Línea (en décimas) cuya celda ocupa el valor; 11 = peor que 1,0.
    final line = c == null || c > 100 ? 11 : (c / 10).ceil().clamp(0, 10);
    const cut = 11 - limit ~/ 10;
    return _Scale(
      label: label ?? 'LogMAR',
      value: value,
      semantics:
          '${label ?? 'Agudeza'}: LogMAR $value. '
          '${neutral ? 'Dato no válido.' : '${ok ? 'Dentro' : 'Fuera'} del criterio de tamizaje, '
                    '${_decimal(limit)} o menos.'}',
      // Celda 0 = peor que 1,0; celdas 1..11 = 1,0..0,0.
      painter: _CellPainter(
        count: 12,
        index: 11 - line,
        kindOf: (i) => neutral
            ? StatusKind.neutral
            : i >= cut
            ? StatusKind.ok
            : StatusKind.warning,
        cuts: neutral ? const [] : const [cut],
        ticks: {
          0: '>1',
          1: '1,0',
          6: '0,5',
          if (!neutral) cut: '0,3',
          11: '0,0',
        },
      ),
      legend: [
        if (!neutral)
          (StatusKind.warning, 'Conviene revisar: más de ${_decimal(limit)}'),
        if (!neutral)
          (StatusKind.ok, 'Dentro del criterio: ${_decimal(limit)} o menos'),
      ],
    );
  }
}

/// Aciertos en las láminas: ≤13 sospecha, 14–16 repetir, ≥17 normal.
class ScoreScale extends StatelessWidget {
  const ScoreScale({
    super.key,
    required this.score,
    this.total = 21,
    this.neutral = false,
  });
  final int score;

  /// Sesión no válida: muestra el valor sin clasificarlo.
  final bool neutral;
  final int total;

  static StatusKind _kind(int s) => s >= 17
      ? StatusKind.ok
      : s >= 14
      ? StatusKind.warning
      : StatusKind.error;

  @override
  Widget build(BuildContext context) {
    final kind = _kind(score);
    final zone = switch (kind) {
      StatusKind.ok => 'Normal',
      StatusKind.warning => 'Conviene repetir',
      _ => 'Sospecha rojo-verde',
    };
    return _Scale(
      label: 'Aciertos',
      value: '$score de $total',
      semantics:
          'Aciertos: $score de $total. ${neutral ? 'Dato no válido' : zone}.',
      painter: _CellPainter(
        count: total + 1,
        index: score.clamp(0, total),
        kindOf: neutral ? (_) => StatusKind.neutral : _kind,
        cuts: neutral ? const [] : const [14, 17],
        ticks: {
          0: '0',
          if (!neutral) 14: '14',
          if (!neutral) 17: '17',
          total: '$total',
        },
      ),
      legend: [
        if (!neutral) (StatusKind.error, '0–13 Sospecha'),
        if (!neutral) (StatusKind.warning, '14–16 Repetir'),
        if (!neutral) (StatusKind.ok, '17–$total Normal'),
      ],
    );
  }
}

class _Scale extends StatelessWidget {
  const _Scale({
    required this.label,
    required this.value,
    required this.semantics,
    required this.painter,
    required this.legend,
  });
  final String label;
  final String value;
  final String semantics;
  final CustomPainter painter;
  final List<(StatusKind, String)> legend;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: semantics,
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: AppSpacing.sm,
          children: [
            Text(label, style: AppText.caption),
            Text(value, style: AppText.heading),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        SizedBox(height: 58, child: CustomPaint(painter: painter)),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: 12,
          runSpacing: AppSpacing.xs,
          children: [
            for (final (kind, text) in legend)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(kind.icon, size: 16, color: kind.color),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      text,
                      style: AppText.caption.copyWith(fontSize: 13),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
}

class _CellPainter extends CustomPainter {
  _CellPainter({
    required this.count,
    required this.index,
    required this.kindOf,
    required this.cuts,
    required this.ticks,
  });
  final int count;
  final int index;
  final StatusKind Function(int) kindOf;

  /// Celdas donde empieza una zona nueva (se marca una línea a su izquierda).
  final List<int> cuts;
  final Map<int, String> ticks;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / count;
    const top = 16.0, bottom = 36.0;
    for (var i = 0; i < count; i++) {
      final rect = Rect.fromLTRB(i * w + 1, top, (i + 1) * w - 1, bottom);
      final r = RRect.fromRectAndRadius(rect, const Radius.circular(4));
      final kind = kindOf(i);
      final on = i == index;
      canvas.drawRRect(r, Paint()..color = on ? kind.color : kind.soft);
      if (!on) {
        canvas.drawRRect(
          r.deflate(0.5),
          Paint()
            ..style = PaintingStyle.stroke
            ..color = kind.color.withValues(alpha: 0.45),
        );
      }
    }
    for (final c in cuts) {
      canvas.drawLine(
        Offset(c * w, top - 5),
        Offset(c * w, bottom + 5),
        Paint()
          ..color = AppColors.navy
          ..strokeWidth = 2,
      );
    }
    final x = (index + 0.5) * w;
    canvas.drawPath(
      Path()
        ..moveTo(x - 7, 2)
        ..lineTo(x + 7, 2)
        ..lineTo(x, 13)
        ..close(),
      Paint()..color = AppColors.navy,
    );
    for (final MapEntry(:key, :value) in ticks.entries) {
      final tp = TextPainter(
        text: TextSpan(
          text: value,
          style: AppText.caption.copyWith(
            fontSize: 12,
            height: 1,
            letterSpacing: -0.3,
            color: AppColors.ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tx = ((key + 0.5) * w - tp.width / 2).clamp(
        0.0,
        (size.width - tp.width).clamp(0.0, double.infinity),
      );
      tp.paint(canvas, Offset(tx, 43));
      tp.dispose();
    }
  }

  @override
  bool shouldRepaint(_CellPainter old) =>
      old.index != index || old.count != count;
}
