import 'package:flutter/material.dart';

/// Quản lý giao diện Sáng / Tối tập trung (SRP).
class AppTheme {
  static const Color seedColor = Color(0xFFF43F5E);

  static ThemeData get light => _buildTheme(Brightness.light);

  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      primary: seedColor,
      brightness: brightness,
    );

    final surfaceBg = isDark ? const Color(0xFF121216) : Colors.grey.shade100;
    final cardBg = isDark ? const Color(0xFF1C1C22) : Colors.white;
    final borderSideColor = isDark ? Colors.white12 : Colors.grey.shade300;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      primaryColor: seedColor,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceBg,
      cardColor: cardBg,
      fontFamily: 'Roboto',
      appBarTheme: AppBarTheme(
        backgroundColor: cardBg,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardBg,
        indicatorColor: seedColor.withValues(alpha: isDark ? 0.25 : 0.16),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: seedColor,
          foregroundColor: Colors.white,
          minimumSize: const Size(double.infinity, 50),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          elevation: isDark ? 0 : 2,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? const Color(0xFF23232B) : Colors.grey.shade50,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderSideColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: borderSideColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: seedColor, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.red, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      ),
    );
  }
}
