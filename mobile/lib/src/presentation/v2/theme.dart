import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'tokens.dart';

const darmaltonSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: V2.surface,
  systemNavigationBarDividerColor: V2.surface,
  systemNavigationBarIconBrightness: Brightness.light,
  systemStatusBarContrastEnforced: false,
  systemNavigationBarContrastEnforced: false,
);

ThemeData buildV2Theme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Vazirmatn',
    scaffoldBackgroundColor: V2.surface,
    colorScheme: ColorScheme.fromSeed(
      seedColor: V2.action,
      brightness: Brightness.dark,
      primary: V2.action,
      onPrimary: V2.onAction,
      surface: V2.surface,
      onSurface: V2.ink,
      onSurfaceVariant: V2.muted,
      surfaceContainerLowest: V2.surface,
      surfaceContainerLow: V2.ice,
      surfaceContainer: V2.ice,
      surfaceContainerHigh: V2.input,
      surfaceContainerHighest: V2.input,
      secondary: V2.action,
      onSecondary: V2.onAction,
      secondaryContainer: V2.tint,
      onSecondaryContainer: V2.selectedInk,
      primaryContainer: V2.tint,
      onPrimaryContainer: V2.selectedInk,
      tertiary: V2.selectedInk,
      onTertiary: V2.surface,
      tertiaryContainer: V2.ice,
      onTertiaryContainer: V2.ink,
      outline: V2.muted,
      outlineVariant: V2.line,
      error: V2.danger,
      onError: V2.dangerSurface,
      errorContainer: V2.dangerSurface,
      onErrorContainer: V2.danger,
      inverseSurface: V2.input,
      onInverseSurface: V2.ink,
      inversePrimary: V2.action,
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
      backgroundColor: V2.surface,
      foregroundColor: V2.ink,
      systemOverlayStyle: darmaltonSystemBars,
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
        foregroundColor: V2.onAction,
        disabledBackgroundColor: V2.input,
        disabledForegroundColor: V2.muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: V2.text(14, weight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: V2.action,
        side: const BorderSide(color: V2.action),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: V2.input,
      hintStyle: const TextStyle(color: V2.muted),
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
      backgroundColor: V2.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: V2.tint,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => V2.text(
          11,
          weight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w400,
          color: states.contains(WidgetState.selected)
              ? V2.selectedInk
              : V2.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? V2.selectedInk
              : V2.muted,
        ),
      ),
    ),
    cardTheme: const CardThemeData(
      color: V2.ice,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: V2.cardRadius,
        side: BorderSide(color: V2.line),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: V2.ice,
      modalBackgroundColor: V2.ice,
      dragHandleColor: V2.muted,
      showDragHandle: true,
      surfaceTintColor: Colors.transparent,
    ),
    dividerTheme: const DividerThemeData(color: V2.line, thickness: 1),
    dialogTheme: const DialogThemeData(
      backgroundColor: V2.ice,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: V2.input,
      surfaceTintColor: Colors.transparent,
    ),
    badgeTheme: const BadgeThemeData(
      backgroundColor: V2.action,
      textColor: V2.onAction,
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: V2.input,
      contentTextStyle: TextStyle(color: V2.ink),
      actionTextColor: V2.action,
    ),
  );
}
