import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/distance.dart';
import '../core/models.dart';
import 'surfaces.dart';
import 'tokens.dart';

/// Instrucción que corresponde a cada estado de distancia.
extension DistanceStatusUi on DistanceStatus {
  String get instruction => switch (this) {
    DistanceStatus.starting => 'Iniciando la cámara…',
    DistanceStatus.ok => 'Distancia correcta. Quédate así',
    DistanceStatus.tooClose => 'Aléjate un poco',
    DistanceStatus.tooFar => 'Acércate un poco',
    DistanceStatus.faceTurned => 'Mira de frente',
    DistanceStatus.noFace => 'Coloca tu rostro frente a la cámara',
    DistanceStatus.noPermission => 'Permite el uso de la cámara',
    DistanceStatus.error => 'No se pudo usar la cámara',
  };

  StatusKind get kind => switch (this) {
    DistanceStatus.starting => StatusKind.neutral,
    DistanceStatus.ok => StatusKind.ok,
    DistanceStatus.tooClose ||
    DistanceStatus.tooFar ||
    DistanceStatus.faceTurned ||
    DistanceStatus.noFace => StatusKind.warning,
    DistanceStatus.noPermission || DistanceStatus.error => StatusKind.error,
  };

  IconData get icon => switch (this) {
    DistanceStatus.starting => Icons.hourglass_top_rounded,
    DistanceStatus.ok => Icons.check_circle_rounded,
    DistanceStatus.tooClose => Icons.zoom_out_map_rounded,
    DistanceStatus.tooFar => Icons.zoom_in_map_rounded,
    DistanceStatus.faceTurned => Icons.face_rounded,
    DistanceStatus.noFace => Icons.face_retouching_off_rounded,
    DistanceStatus.noPermission => Icons.no_photography_rounded,
    DistanceStatus.error => Icons.error_rounded,
  };
}

/// Medidor de distancia en vivo. [distanceCm] null oculta la aguja.
class DistanceMeter extends StatelessWidget {
  const DistanceMeter({super.key, required this.status, this.distanceCm});
  final DistanceStatus status;
  final double? distanceCm;

  static const min = Protocol.targetDistanceCm - Protocol.distanceToleranceCm;
  static const max = Protocol.targetDistanceCm + Protocol.distanceToleranceCm;

  @override
  Widget build(BuildContext context) {
    final cm = distanceCm;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.medium;
    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          ExcludeSemantics(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: AspectRatio(
                aspectRatio: 1.9,
                child: cm == null
                    ? CustomPaint(painter: _GaugePainter(null, status.kind))
                    : TweenAnimationBuilder<double>(
                        tween: Tween(end: cm),
                        duration: duration,
                        curve: AppMotion.curve,
                        builder: (_, v, _) =>
                            CustomPaint(painter: _GaugePainter(v, status.kind)),
                      ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            cm == null ? '– – cm' : '${Protocol.shownCm(cm)} cm',
            style: AppText.number,
            semanticsLabel: cm == null
                ? 'Distancia sin medir'
                : 'Distancia: ${Protocol.shownCm(cm)} centímetros',
          ),
          Text(
            'Debe estar entre ${min.round()} y ${max.round()} cm',
            style: AppText.caption,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            container: true,
            child: AnimatedContainer(
              duration: duration,
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: status.kind.soft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(status.icon, color: status.kind.color),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      status.instruction,
                      style: AppText.heading.copyWith(color: status.kind.color),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(this.cm, this.kind);
  final double? cm;
  final StatusKind kind;

  static const _lo = 20.0, _hi = 60.0;
  static double _angle(double v) =>
      math.pi * (1 + (v.clamp(_lo, _hi) - _lo) / (_hi - _lo));

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height - 10);
    final r = math.min(size.width / 2 - 14, size.height - 40);
    final rect = Rect.fromCircle(center: c, radius: r);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..color = AppColors.surfaceMuted;
    canvas.drawArc(rect, math.pi, math.pi, false, p);
    const a0 = DistanceMeter.min, a1 = DistanceMeter.max;
    p
      ..strokeCap = StrokeCap.butt
      ..color = AppColors.teal;
    canvas.drawArc(rect, _angle(a0), _angle(a1) - _angle(a0), false, p);
    for (final v in [a0, a1]) {
      final tp = TextPainter(
        text: TextSpan(
          text: '${v.round()}',
          style: AppText.label.copyWith(color: AppColors.teal),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final o = c + Offset.fromDirection(_angle(v), r + 20);
      tp.paint(canvas, o - Offset(tp.width / 2, tp.height / 2));
      tp.dispose();
    }
    if (cm != null) {
      final tip = c + Offset.fromDirection(_angle(cm!), r - 2);
      canvas.drawLine(
        c,
        tip,
        Paint()
          ..color = AppColors.navy
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(c, 9, Paint()..color = AppColors.navy);
      canvas.drawCircle(c, 4, Paint()..color = AppColors.surface);
    } else {
      canvas.drawCircle(c, 9, Paint()..color = AppColors.divider);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.cm != cm || old.kind != kind;
}
