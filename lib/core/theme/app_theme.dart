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

    final surfaceBg = isDark ? const Color(0xFF0F1117) : const Color(0xFFF4F6F9);
    final cardBg = isDark ? const Color(0xFF1A1D26) : Colors.white;
    final elevatedBg = isDark ? const Color(0xFF232836) : Colors.grey.shade50;
    final borderSideColor = isDark ? Colors.white12 : Colors.grey.shade300;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      primaryColor: seedColor,
      colorScheme: colorScheme.copyWith(
        surface: cardBg,
        surfaceContainerHighest: isDark ? const Color(0xFF252A38) : const Color(0xFFEEF2F6),
      ),
      scaffoldBackgroundColor: surfaceBg,
      cardColor: cardBg,
      dividerColor: borderSideColor,
      fontFamily: 'Roboto',
      cardTheme: CardThemeData(
        color: cardBg,
        elevation: isDark ? 0 : 1,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: borderSideColor.withValues(alpha: isDark ? 0.6 : 0.45)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderSideColor),
      appBarTheme: AppBarTheme(
        backgroundColor: cardBg,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cardBg,
        surfaceTintColor: Colors.transparent,
        indicatorColor: seedColor.withValues(alpha: isDark ? 0.28 : 0.16),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: isDark ? const Color(0xFF262A36) : const Color(0xFFF1F5F9),
        selectedColor: seedColor,
        checkmarkColor: Colors.white,
        side: BorderSide(color: isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        labelStyle: TextStyle(
          color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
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
        fillColor: elevatedBg,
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
