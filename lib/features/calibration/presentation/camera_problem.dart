import 'package:material_ui/material_ui.dart';

import '../../../core/device_service.dart';
import '../../../core/distance.dart';
import '../../../design/design.dart';
import '../domain/ruler_adjustable.dart';

/// Aviso con la acción que resuelve un problema de cámara; vacío si no hay.
class CameraProblem extends StatelessWidget {
  const CameraProblem({super.key, required this.monitor, required this.device});
  final DistanceMonitor monitor;
  final DeviceService device;

  @override
  Widget build(BuildContext context) {
    final Object m = monitor;
    if (monitor.status == DistanceStatus.noPermission) {
      return _layout(
        'Sin permiso de cámara no se puede medir la distancia. La cámara no '
        'guarda ni envía imágenes.',
        Icons.no_photography_rounded,
        [
          SecondaryButton(
            label: 'Permitir cámara',
            icon: Icons.photo_camera_front_rounded,
            onPressed: () => monitor.start().ignore(),
          ),
          const SizedBox(height: AppSpacing.sm),
          SecondaryButton(
            label: 'Abrir ajustes',
            icon: Icons.settings_rounded,
            onPressed: () => device.openAppSettings().ignore(),
          ),
        ],
      );
    }
    if (monitor.status != DistanceStatus.error) return const SizedBox.shrink();
    if (m is RulerAdjustable && m.needsCalibration) {
      return _layout(
        'El teléfono no informa los datos de su cámara. Para medir la '
        'distancia hace falta el ajuste con regla de la calibración.',
        Icons.straighten_rounded,
        const [],
      );
    }
    return _layout(
      'No se pudo usar la cámara. Cierra otras apps que la estén usando e '
      'inténtalo de nuevo.',
      Icons.error_rounded,
      [
        SecondaryButton(
          label: 'Reintentar',
          icon: Icons.refresh_rounded,
          onPressed: () => monitor.start().ignore(),
        ),
      ],
    );
  }

  Widget _layout(String message, IconData icon, List<Widget> actions) =>
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            NoticeBanner(message: message, kind: StatusKind.error, icon: icon),
            if (actions.isNotEmpty) const SizedBox(height: AppSpacing.sm),
            ...actions,
          ],
        ),
      );
}
