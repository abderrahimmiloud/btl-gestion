import 'package:flutter/material.dart';

class BtlColors {
  static const red = Color(0xFFFE330A);
  static const navy = Color(0xFF0B0246);
  static const background = Color(0xFFF5F4FA);
  static const green = Color(0xFF1B8A4B);
  static const orange = Color(0xFFC75B00);
  static const grey = Color(0xFF6B6880);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: BtlColors.navy,
    primary: BtlColors.navy,
    secondary: BtlColors.red,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: BtlColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: BtlColors.navy,
      foregroundColor: Colors.white,
      centerTitle: false,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: BtlColors.red,
      foregroundColor: Colors.white,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
    ),
  );
}
