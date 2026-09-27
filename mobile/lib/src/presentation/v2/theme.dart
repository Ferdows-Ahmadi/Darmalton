import 'package:flutter/material.dart';
import 'tokens.dart';

ThemeData buildV2Theme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: Colors.white,
    colorScheme: ColorScheme.fromSeed(
      seedColor: V2.brand,
      primary: V2.action,
      onPrimary: Colors.white,
      surface: Colors.white,
      error: V2.danger,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: V2.text(
        30,
        weight: FontWeight.w700,
        color: V2.ink,
        height: 1.3,
      ),
      headlineMedium: V2.text(
        24,
        weight: FontWeight.w700,
        color: V2.ink,
        height: 1.35,
      ),
      headlineSmall: V2.text(20, weight: FontWeight.w700, color: V2.ink),
      titleLarge: V2.text(18, weight: FontWeight.w700, color: V2.ink),
      titleMedium: V2.text(16, weight: FontWeight.w600, color: V2.ink),
      bodyLarge: V2.text(15),
      bodyMedium: V2.text(14),
      bodySmall: V2.text(12, color: V2.muted),
      labelLarge: V2.text(14, weight: FontWeight.w700, color: V2.action),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: V2.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: V2.text(20, weight: FontWeight.w700, color: V2.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: V2.action,
        foregroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: V2.cardRadius),
        textStyle: V2.text(14, weight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: V2.action,
        side: const BorderSide(color: V2.action),
        shape: const RoundedRectangleBorder(borderRadius: V2.cardRadius),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.all(14),
      border: const OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: V2.line),
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: V2.line),
      ),
      focusedBorder: const OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: V2.action),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: Colors.transparent,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => V2.text(
          11,
          weight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: states.contains(WidgetState.selected) ? V2.action : V2.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected) ? V2.action : V2.muted,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(color: V2.line, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: V2.ink,
    ),
  );
}
