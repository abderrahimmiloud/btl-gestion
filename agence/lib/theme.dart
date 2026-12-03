import 'package:flutter/material.dart';

class AppColors {
  /// Orange du logo Born To Leave
  static const brand = Color(0xFFFF8001);
  static const navy = Color(0xFF140746);
  static const background = Color(0xFFF6F5FA);
  static const green = Color(0xFF1B8A4B);

  /// Orange foncé pour le texte (lisible sur fond blanc)
  static const orange = Color(0xFFB35400);
  static const grey = Color(0xFF6B6880);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.navy,
    primary: AppColors.navy,
    secondary: AppColors.brand,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.navy,
      foregroundColor: Colors.white,
      centerTitle: false,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.brand,
      foregroundColor: AppColors.navy,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
    ),
  );
}
