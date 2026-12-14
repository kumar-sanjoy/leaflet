import 'package:material_ui/material_ui.dart';

/// Leaflet's palette: deep forest greens with a bright leaf accent.
abstract final class AppColors {
  static const background = Color(0xFF060B08);
  static const surface = Color(0xFF0E1712);
  static const surfaceHigh = Color(0xFF16231B);
  static const accent = Color(0xFFA8EC6E);
  static const accentDeep = Color(0xFF4F8F3C);
  static const onAccent = Color(0xFF0B1607);
  static const textPrimary = Color(0xFFF1F6ED);
  static const textMuted = Color(0xFF93A597);
  static const warning = Color(0xFFFFC168);
  static const danger = Color(0xFFFF8577);
  static const hairline = Color(0x1FFFFFFF);
}

ThemeData buildAppTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.accent,
    onPrimary: AppColors.onAccent,
    secondary: AppColors.accentDeep,
    onSecondary: AppColors.textPrimary,
    surface: AppColors.surface,
    onSurface: AppColors.textPrimary,
    error: AppColors.danger,
    onError: AppColors.background,
    outline: AppColors.hairline,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    splashFactory: InkSparkle.splashFactory,
  );

  final textTheme = base.textTheme
      .apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary)
      .copyWith(
        displaySmall: base.textTheme.displaySmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -1.0,
          height: 1.05,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          height: 1.1,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
        labelLarge: base.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      );

  return base.copyWith(
    textTheme: textTheme,
    splashColor: AppColors.accent.withValues(alpha: 0.12),
    highlightColor: Colors.transparent,
    sliderTheme: base.sliderTheme.copyWith(
      activeTrackColor: AppColors.accent,
      inactiveTrackColor: AppColors.hairline,
      thumbColor: AppColors.accent,
      overlayColor: AppColors.accent.withValues(alpha: 0.15),
      trackHeight: 3,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigh,
      contentTextStyle: TextStyle(color: AppColors.textPrimary),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Small helpers for the glassy panels used throughout the app.
BoxDecoration glassDecoration({
  double radius = 24,
  double alpha = 0.72,
  Color border = AppColors.hairline,
}) => BoxDecoration(
  color: AppColors.surface.withValues(alpha: alpha),
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: border),
);
