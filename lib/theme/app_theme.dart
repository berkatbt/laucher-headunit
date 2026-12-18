import 'package:flutter/material.dart';

import 'app_colors.dart';

ThemeData buildRetroHuTheme() {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: AppColors.accentCyan,
    brightness: Brightness.dark,
    surface: AppColors.background,
  ).copyWith(
    primary: AppColors.accentCyan,
    secondary: AppColors.accentLightBlue,
    surface: AppColors.panelSurface,
    onSurface: AppColors.primaryText,
    outline: AppColors.glassBorder,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: AppColors.background,
    textTheme: const TextTheme(),
    iconTheme: const IconThemeData(color: AppColors.primaryText),
  );
}
