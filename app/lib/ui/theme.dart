import 'package:flutter/material.dart';

class Brand {
  static const orange = Color(0xFFF26B21);
  static const navy = Color(0xFF0F1B2A);
  static const sky = Color(0xFF6DA9D2);
  static const blue = Color(0xFF1A73E8);
  static const green = Color(0xFF1F8A4C);
  static const red = Color(0xFFC9302C);
  static const gold = Color(0xFFE0A100);
  static const mute = Color(0xFF5B6876);
  static const card = Color(0xFFF2F6F9);

  static const categoryColors = <String, Color>{
    'Home repairs': Color(0xFF2A6F9E),
    'Cleaning and garden': Color(0xFF1F8A4C),
    'Appliances and cars': Color(0xFFC98A00),
    'Beauty and grooming': Color(0xFFC74B8A),
  };

  static Color forCategory(String? c) => categoryColors[c] ?? const Color(0xFF2A6F9E);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Brand.orange, brightness: Brightness.light).copyWith(
    primary: Brand.orange,
    onPrimary: Colors.white,
    secondary: Brand.navy,
    onSecondary: Colors.white,
    surface: Colors.white,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, scaffoldBackgroundColor: Colors.white);
  return base.copyWith(
    appBarTheme: const AppBarTheme(backgroundColor: Colors.white, foregroundColor: Brand.navy, elevation: 0, scrolledUnderElevation: 0.5, centerTitle: false),
    textTheme: base.textTheme.apply(bodyColor: Brand.navy, displayColor: Brand.navy),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.orange,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.navy,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: Brand.navy, width: 1.6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFD3DBE3))),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Brand.navy),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Brand.orange.withValues(alpha: 0.14),
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    ),
  );
}
