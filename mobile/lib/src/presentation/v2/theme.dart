import 'package:flutter/material.dart';
import 'tokens.dart';

ThemeData buildV2Theme({Brightness brightness = Brightness.light}) {
  final palette = brightness == Brightness.dark
      ? const CustomerPalette.dark()
      : const CustomerPalette.light();
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: palette.surface,
    colorScheme: ColorScheme.fromSeed(
      brightness: brightness,
      seedColor: V2.action,
      primary: palette.action,
      onPrimary: palette.dark ? const Color(0xff171b1e) : Colors.white,
      surface: palette.panel,
      onSurface: palette.ink,
      onSurfaceVariant: palette.muted,
      secondary: palette.action,
      secondaryContainer: palette.tint,
      onSecondaryContainer: palette.ink,
      surfaceContainer: palette.ice,
      surfaceContainerLow: palette.surface,
      surfaceContainerHighest: palette.tint,
      surfaceTint: Colors.transparent,
      primaryContainer: palette.tint,
      onPrimaryContainer: palette.ink,
      outline: palette.muted,
      outlineVariant: palette.line,
      error: palette.danger,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: palette.text(
        30,
        weight: FontWeight.w700,
        color: palette.ink,
        height: 1.3,
      ),
      headlineMedium: palette.text(
        24,
        weight: FontWeight.w700,
        color: palette.ink,
        height: 1.35,
      ),
      headlineSmall: palette.text(
        20,
        weight: FontWeight.w700,
        color: palette.ink,
      ),
      titleLarge: palette.text(18, weight: FontWeight.w700, color: palette.ink),
      titleMedium: palette.text(
        16,
        weight: FontWeight.w600,
        color: palette.ink,
      ),
      bodyLarge: palette.text(15),
      bodyMedium: palette.text(14),
      bodySmall: palette.text(12, color: palette.muted),
      labelLarge: palette.text(
        14,
        weight: FontWeight.w700,
        color: palette.action,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.surface,
      foregroundColor: palette.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: palette.text(
        20,
        weight: FontWeight.w700,
        color: palette.ink,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        backgroundColor: palette.action,
        foregroundColor: base.colorScheme.onPrimary,
        disabledBackgroundColor: palette.tint,
        disabledForegroundColor: palette.muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: palette.text(14, weight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: palette.action,
        side: BorderSide(color: palette.action),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.panel,
      contentPadding: const EdgeInsets.all(14),
      border: OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: palette.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: palette.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: V2.cardRadius,
        borderSide: BorderSide(color: palette.action),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      elevation: 0,
      backgroundColor: palette.panel,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.tint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => palette.text(
          11,
          weight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? palette.action
              : palette.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? palette.action
              : palette.muted,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      color: palette.panel,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: V2.cardRadius,
        side: BorderSide(color: palette.line),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.panel,
      showDragHandle: true,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: DividerThemeData(color: palette.line, thickness: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: V2.ink,
      contentTextStyle: TextStyle(color: Colors.white, fontFamily: 'Vazirmatn'),
      actionTextColor: Color(0xfff2f4f5),
    ),
  );
}
