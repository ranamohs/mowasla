import 'package:flutter/material.dart';

class AppTheme {
  static const primary = Color(0xFF2946D3);
  static const background = Color(0xFFF6F8FC);
  static const surface = Colors.white;
  static const subtleSurface = Color(0xFFEDF1F7);
  static const accent = Color(0xFFE7EDFF);
  static const outline = Color(0xFFD3DBE8);
  static const text = Color(0xFF182235);
  static const mutedText = Color(0xFF526078);
  static const warning = Color(0xFF865600);
  static const error = Color(0xFFB42337);

  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: accent,
      onPrimaryContainer: text,
      surface: surface,
      onSurface: text,
      onSurfaceVariant: mutedText,
      outlineVariant: outline,
      error: error,
      brightness: Brightness.light,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      dividerColor: outline,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 34,
          height: 1.1,
          fontWeight: FontWeight.w800,
          color: text,
        ),
        headlineMedium: TextStyle(
          fontSize: 24,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: text,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          height: 1.4,
          color: text,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.4,
          color: mutedText,
        ),
      ),
      appBarTheme: const AppBarTheme(
        surfaceTintColor: Colors.transparent,
        backgroundColor: background,
        foregroundColor: text,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        hintStyle: TextStyle(color: mutedText),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
      ),
      iconTheme: const IconThemeData(color: primary),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: const BorderSide(color: outline),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        side: BorderSide.none,
        selectedColor: accent,
        backgroundColor: surface,
        labelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          color: text,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      dividerTheme: const DividerThemeData(color: outline),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: surface,
        contentTextStyle: const TextStyle(color: text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        behavior: SnackBarBehavior.floating,
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: text,
          side: const BorderSide(color: outline),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary;
          }
          return mutedText;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return primary.withValues(alpha: 0.4);
          }
          return subtleSurface;
        }),
      ),
    );
  }
}

