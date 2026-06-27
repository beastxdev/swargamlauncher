import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const _bg = Color(0xFF121212);
  static const _panel = Color(0xFF171717);
  static const _surface = Color(0xFF1D1D1D);
  static const _accent = Color(0xFF38D66B);

  static ThemeData get dark {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _bg,
      fontFamily: 'Segoe UI',
      colorScheme: const ColorScheme.dark(
        primary: _accent,
        secondary: _accent,
        surface: _surface,
      ),
      dividerColor: const Color(0xFF242424),
      cardTheme: const CardThemeData(
        color: _panel,
        shape: RoundedRectangleBorder(),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: _surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: Color(0xFF2B2B2B)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: Color(0xFF2B2B2B)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.zero,
          borderSide: BorderSide(color: _accent),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: _accent,
          foregroundColor: Colors.black,
          elevation: 0,
          shape: const RoundedRectangleBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          textStyle: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 0),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const RoundedRectangleBorder(),
          side: const BorderSide(color: Color(0xFF303030)),
        ),
      ),
    );
  }
}
