import 'package:material_ui/material_ui.dart';

import '../../../core/device_service.dart';
import '../../../core/distance.dart';
import '../../../core/models.dart';
import '../../../design/design.dart';
import '../domain/distance_estimator.dart';
import '../domain/ruler_adjustable.dart';
import 'camera_problem.dart';
import 'confirm_dialog.dart';

/// Corrige la distancia con una regla a 40 cm. [monitor] debe implementar
/// [RulerAdjustable].
class RulerAdjustScreen extends StatefulWidget {
  const RulerAdjustScreen({
    super.key,
    required this.monitor,
    this.device = const DeviceService(),
  });
  final DistanceMonitor monitor;
  final DeviceService device;

  @override
  State<RulerAdjustScreen> createState() => _RulerAdjustScreenState();
}

class _RulerAdjustScreenState extends State<RulerAdjustScreen> {
  bool _busy = false;
  String? _message;
  StatusKind _kind = StatusKind.ok;

  RulerAdjustable get _ruler => widget.monitor as RulerAdjustable;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.monitor.start().ignore();
    });
  }

  /// [job] devuelve el mensaje de error, o null si todo fue bien.
  Future<void> _run(Future<String?> Function() job, String ok) async {
    if (_busy) return;
    setState(() => _busy = true);
    final error = await job();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = error ?? ok;
      _kind = error == null ? StatusKind.ok : StatusKind.error;
    });
  }

  Future<void> _save() => _run(() async {
    final e = _ruler.eyes;
    if (e == null || !e.stable) {
      return 'Se perdió la medida. Quédate quieto e inténtalo de nuevo.';
    }
    final ratio = DistanceEstimator.ratioFromRuler(
      eyeDistancePx: e.eyeDistancePx,
      longSidePx: e.longSidePx,
    );
    if (ratio == null || !_ruler.acceptsFocalRatio(ratio)) {
      return 'No se guardó: la medida no es creíble para 40 cm. Revisa la '
          'regla e inténtalo de nuevo.';
    }
    // Se guarda la medida de este momento, no la de después del aviso.
    if (!mounted ||
        !await showConfirm(
          context,
          title: '¿Guardar el ajuste?',
          message:
              'Afectará a todas las evaluaciones en este teléfono, también '
              'a las de otras personas, e incluye tu distancia entre ojos. '
              'Guárdalo solo si la regla marca 40 cm exactos.',
          confirmLabel: 'Guardar ajuste',
        )) {
      return 'No se guardó ningún cambio.';
    }
    return await _ruler.saveFocalRatio(ratio)
        ? null
        : 'No se pudo guardar el ajuste. Inténtalo de nuevo.';
  }, 'Ajuste guardado.');

  Future<void> _reset() => _run(
    () async => await _ruler.resetFocalRatio()
        ? null
        : 'No se pudo restablecer. Inténtalo de nuevo.',
    'Ajuste restablecido.',
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.monitor,
    builder: (context, _) {
      final stable = _ruler.eyes?.stable ?? false;
      final cm = widget.monitor.distanceCm;
      return FlowScaffold(
        title: 'Ajuste con regla',
        step: FlowStep.calibration,
        footer: Column(
          children: [
            PrimaryButton(
              label: 'Estoy a 40 cm: guardar',
              onPressed: stable && !_busy ? _save : null,
            ),
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              label: 'Volver',
              icon: Icons.arrow_back_rounded,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_message != null) ...[
              Semantics(
                liveRegion: true,
                child: NoticeBanner(message: _message!, kind: _kind),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            const RulerIllustration(),
            const SizedBox(height: AppSpacing.md),
            const Text(
              'Con ayuda de otra persona, coloca la regla desde tus ojos '
              'hasta la pantalla. Cuando mida 40 cm exactos, mira de frente, '
              'quédate quieto y guarda.',
              style: AppText.body,
            ),
            const SizedBox(height: AppSpacing.md),
            ConditionTile(
              icon: Icons.face_rounded,
              title: 'La app calcula',
              value: cm == null ? 'Sin medida' : '${Protocol.shownCm(cm)} cm',
              kind: stable ? StatusKind.ok : StatusKind.neutral,
              statusLabel: stable ? 'Rostro estable' : 'Esperando',
              hint: stable
                  ? null
                  : 'Mira de frente a la cámara, con los dos ojos '
                        'destapados y sin moverte.',
            ),
            if (!_ruler.needsCalibration)
              CameraProblem(monitor: widget.monitor, device: widget.device),
            const SizedBox(height: AppSpacing.lg),
            SecondaryButton(
              label: 'Restablecer ajuste',
              icon: Icons.restart_alt_rounded,
              onPressed: _busy ? null : _reset,
            ),
          ],
        ),
      );
    },
  );
}
