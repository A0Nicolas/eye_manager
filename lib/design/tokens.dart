import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  // Marca
  static const navy = Color(0xFF0B2545);
  static const navyLight = Color(0xFF17406D);
  static const teal = Color(0xFF0B6E74);
  static const tealBright = Color(0xFF5FD4CC);
  static const tealSoft = Color(0xFFDDF2F1);

  // Superficies
  static const background = Color(0xFFF3F7FA);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceMuted = Color(0xFFE9F0F5);
  static const divider = Color(0xFFD8E2EA);

  /// Borde de controles (≥ 3:1 sobre blanco y fondo).
  static const outline = Color(0xFF6B7D91);

  // Texto
  static const ink = navy;
  static const inkMuted = Color(0xFF4A5B70);
  static const onDark = Color(0xFFFFFFFF);
  static const onDarkMuted = Color(0xFFCFE0EE);
  static const disabledSurface = Color(0xFFDDE5EC);
  static const disabledInk = Color(0xFF526274);

  // Estados
  static const success = Color(0xFF136A3D);
  static const successSoft = Color(0xFFE0F3E8);
  static const warning = Color(0xFF855000);
  static const warningSoft = Color(0xFFFDF0D5);
  static const error = Color(0xFFB3261E);
  static const errorSoft = Color(0xFFFCE8E6);
  static const info = Color(0xFF1B5A9E);
  static const infoSoft = Color(0xFFE4EFFA);

  // Neutros de prueba: acromáticos para no interferir con los estímulos.
  static const testWhite = Color(0xFFFFFFFF);
  static const testBlack = Color(0xFF000000);
  static const testInk = Color(0xFF1F1F1F);
  static const testOutline = Color(0xFF767676);
  static const testSurface = Color(0xFFF2F2F2);
  static const testPressed = Color(0xFFD9D9D9);
  static const testDisabledInk = Color(0xFF6B6B6B);

  // Ilustraciones (decorativos)
  static const skin = Color(0xFFE9B993);
  static const skinShade = Color(0xFFD39A70);
  static const hair = Color(0xFF3A2A25);
  static const lamp = Color(0xFFFFD36B);
  static const duoRed = Color(0xFFD8433A);
  static const duoGreen = Color(0xFF4DAA57);
  static const plateDot = Color(0xFF9DB8A0);
  static const plateFigure = Color(0xFFD9824B);
}

/// Espaciado en base 8 (4 solo para ajustes finos).
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Objetivo táctil mínimo y altura de los botones.
  static const double touch = 48;
  static const double control = 56;
}

abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double pill = 999;
}

abstract final class AppShadows {
  static const card = [
    BoxShadow(color: Color(0x0F0B2545), blurRadius: 24, offset: Offset(0, 8)),
    BoxShadow(color: Color(0x0A0B2545), blurRadius: 2, offset: Offset(0, 1)),
  ];
}

abstract final class AppMotion {
  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const curve = Curves.easeOutCubic;
}

abstract final class AppText {
  static const display = TextStyle(
    fontSize: 32,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: AppColors.ink,
  );
  static const title = TextStyle(
    fontSize: 24,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
    color: AppColors.ink,
  );
  static const heading = TextStyle(
    fontSize: 18,
    height: 1.3,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: AppColors.ink,
  );
  static const body = TextStyle(
    letterSpacing: 0,
    fontSize: 16,
    height: 1.45,
    color: AppColors.ink,
  );
  static const bodyMuted = TextStyle(
    letterSpacing: 0,
    fontSize: 16,
    height: 1.45,
    color: AppColors.inkMuted,
  );
  static const label = TextStyle(
    letterSpacing: 0,
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );
  static const caption = TextStyle(
    letterSpacing: 0,
    fontSize: 14,
    height: 1.4,
    color: AppColors.inkMuted,
  );
  static const button = TextStyle(
    letterSpacing: 0,
    fontSize: 17,
    height: 1.25,
    fontWeight: FontWeight.w700,
  );
  static const number = TextStyle(
    fontSize: 40,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -1,
    color: AppColors.ink,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Estado de un dato. Siempre se muestra con icono y texto.
enum StatusKind {
  ok(
    AppColors.success,
    AppColors.successSoft,
    Icons.check_circle_rounded,
    'Correcto',
  ),
  warning(
    AppColors.warning,
    AppColors.warningSoft,
    Icons.warning_rounded,
    'Atención',
  ),
  error(
    AppColors.error,
    AppColors.errorSoft,
    Icons.cancel_rounded,
    'No cumple',
  ),
  neutral(
    AppColors.inkMuted,
    AppColors.surfaceMuted,
    Icons.schedule_rounded,
    'Pendiente',
  ),
  info(AppColors.info, AppColors.infoSoft, Icons.info_rounded, 'Información');

  const StatusKind(this.color, this.soft, this.icon, this.defaultLabel);
  final Color color;
  final Color soft;
  final IconData icon;
  final String defaultLabel;
}
