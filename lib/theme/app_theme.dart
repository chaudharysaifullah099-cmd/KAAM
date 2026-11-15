import 'package:flutter/material.dart';

import 'theme_controller.dart';

export 'theme_scope.dart';

const kGreen = Color(0xFF0A9F6E);

/// Fixed dark navy that stays dark in both themes (used behind white text).
const kNavy = Color(0xFF10202B);

bool get _isDark => ThemeController.instance.isDark;

const Color _lightText = Color(0xFF10202B);
const Color _darkText = Color(0xFFEAF1F6);
const Color _lightMuted = Color(0xFF6B7A86);
const Color _darkMuted = Color(0xFF9DB0BC);
const Color _lightBorder = Color(0xFFE2E8EE);
const Color _darkBorder = Color(0xFF2A3B47);
const Color _lightSoft = Color(0xFFE8F6EF);
const Color _darkSoft = Color(0xFF153A30);
const Color _darkSurface = Color(0xFF0E1A22);
const Color _darkCard = Color(0xFF16262F);

/// Main text color.
Color get kDark => _isDark ? _darkText : _lightText;

/// Secondary / muted text color.
Color get kGrey => _isDark ? _darkMuted : _lightMuted;

/// Borders and dividers.
Color get kBorder => _isDark ? _darkBorder : _lightBorder;

/// Soft green tint used for chips, badges and icons.
Color get kLightGreen => _isDark ? _darkSoft : _lightSoft;

/// Screen background.
Color get kSurface => _isDark ? _darkSurface : Colors.white;

/// Cards and elevated surfaces.
Color get kCard => _isDark ? _darkCard : Colors.white;

ThemeData buildLightTheme() {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: _lightBorder),
  );
  return ThemeData(
    fontFamily: 'Poppins',
    brightness: Brightness.light,
    scaffoldBackgroundColor: Colors.white,
    colorScheme: ColorScheme.fromSeed(
      seedColor: kGreen,
      brightness: Brightness.light,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: _lightText,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: const TextStyle(fontSize: 13, color: _lightMuted),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: kGreen),
      ),
    ),
  );
}

ThemeData buildDarkTheme() {
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: _darkBorder),
  );
  return ThemeData(
    fontFamily: 'Poppins',
    brightness: Brightness.dark,
    scaffoldBackgroundColor: _darkSurface,
    cardColor: _darkCard,
    dividerColor: _darkBorder,
    canvasColor: _darkSurface,
    dialogTheme: const DialogThemeData(backgroundColor: _darkCard),
    colorScheme: ColorScheme.fromSeed(
      seedColor: kGreen,
      brightness: Brightness.dark,
    ).copyWith(surface: _darkSurface),
    appBarTheme: const AppBarTheme(
      backgroundColor: _darkSurface,
      foregroundColor: _darkText,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: const TextStyle(fontSize: 13, color: _darkMuted),
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: kGreen),
      ),
    ),
    iconTheme: const IconThemeData(color: _darkMuted),
    textTheme: const TextTheme(
      bodyMedium: TextStyle(color: _darkText),
      bodySmall: TextStyle(color: _darkMuted),
    ),
  );
}
