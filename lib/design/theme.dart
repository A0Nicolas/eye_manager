import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Iconos oscuros en las barras del sistema, para pantallas claras.
const lightOverlay = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: AppColors.surface,
  systemNavigationBarIconBrightness: Brightness.dark,
);

/// Único tema de la app. No hay tema oscuro: alteraría las pruebas.
ThemeData buildAppTheme() {
  const scheme = ColorScheme.light(
    primary: AppColors.teal,
    onPrimary: AppColors.onDark,
    primaryContainer: AppColors.tealSoft,
    onPrimaryContainer: AppColors.navy,
    secondary: AppColors.navy,
    onSecondary: AppColors.onDark,
    surface: AppColors.surface,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkMuted,
    error: AppColors.error,
    onError: AppColors.onDark,
    outline: AppColors.outline,
    outlineVariant: AppColors.divider,
  );
  return ThemeData(
    colorScheme: scheme,
    brightness: Brightness.light,
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.divider,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    textTheme: const TextTheme(
      displaySmall: AppText.display,
      headlineSmall: AppText.title,
      titleMedium: AppText.heading,
      bodyLarge: AppText.body,
      bodyMedium: AppText.body,
      bodySmall: AppText.caption,
      labelLarge: AppText.button,
    ),
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        for (final p in TargetPlatform.values) p: const _SoftTransition(),
      },
    ),
  );
}

class _SoftTransition extends PageTransitionsBuilder {
  const _SoftTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final a = CurvedAnimation(parent: animation, curve: AppMotion.curve);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0.04, 0),
          end: Offset.zero,
        ).animate(a),
        child: child,
      ),
    );
  }
}
