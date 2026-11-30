/// PilahPanen look and feel (plans/design.md): brand colours, verdict colours and the app theme.
/// The brand is general (sorting harvests); the verdict colours carry meaning on every screen.
library;

import 'package:flutter/material.dart';

class Brand {
  static const teal = Color(0xFF0E6B5C);
  static const amber = Color(0xFFE8A317);

  /// Amber dark enough for text on white.
  static const amberText = Color(0xFF8A5E00);
  static const surface = Colors.white;
  static const ink = Color(0xFF1C2421);
}

/// Bagus / Rusak / Belum yakin, with light container tints for cards.
class VerdictColors {
  static const good = Color(0xFF2E7D32);
  static const damaged = Color(0xFFC62828);
  static const unsure = Color(0xFFE07B00);
  static const goodContainer = Color(0xFFE8F5E9);
  static const damagedContainer = Color(0xFFFDECEA);
  static const unsureContainer = Color(0xFFFFF3E0);
}

const _radius = 16.0;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: Brand.teal).copyWith(
    primary: Brand.teal,
    secondary: Brand.amber,
    onSecondary: Brand.ink,
    tertiary: Brand.amber,
    surface: Brand.surface,
    onSurface: Brand.ink,
  );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final text = base.textTheme.apply(bodyColor: Brand.ink, displayColor: Brand.ink).copyWith(
        bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 16, color: Brand.ink),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15, color: Brand.ink),
        titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700, color: Brand.ink),
        titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: Brand.ink),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: Brand.ink),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700, color: Brand.ink),
        displayMedium: base.textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800, color: Brand.ink),
      );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(_radius));
  return base.copyWith(
    scaffoldBackgroundColor: Brand.surface,
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Brand.surface,
      foregroundColor: Brand.ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        shape: shape,
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: shape,
        side: BorderSide(color: scheme.outline),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
  );
}
