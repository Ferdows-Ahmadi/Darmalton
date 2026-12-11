import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color first, Color second) {
  final a = first.computeLuminance();
  final b = second.computeLuminance();
  return a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
}

void main() {
  test('dark theme provides readable text in each palette role', () {
    final theme = buildV2Theme();
    final colors = theme.colorScheme;
    expect(colors.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, V2.surface);
    expect(theme.inputDecorationTheme.fillColor, V2.input);
    expect(theme.dialogTheme.backgroundColor, V2.ice);
    expect(theme.bottomSheetTheme.modalBackgroundColor, V2.ice);
    expect(theme.popupMenuTheme.color, V2.input);
    expect(theme.appBarTheme.backgroundColor, V2.surface);
    expect(theme.navigationBarTheme.backgroundColor, V2.surface);
    expect(theme.appBarTheme.systemOverlayStyle, darmaltonSystemBars);
    expect(darmaltonSystemBars.systemNavigationBarColor, V2.surface);
    expect(darmaltonSystemBars.statusBarIconBrightness, Brightness.light);
    expect(
      darmaltonSystemBars.systemNavigationBarIconBrightness,
      Brightness.light,
    );
    expect(colors.primary, V2.action);
    expect(colors.onPrimary, V2.onAction);
    expect(colors.primaryContainer, V2.tint);
    expect(colors.onPrimaryContainer, V2.selectedInk);
    for (final (ink, surface) in [
      (V2.onAction, V2.action),
      (V2.selectedInk, V2.tint),
      (V2.ink, V2.surface),
      (V2.ink, V2.ice),
      (V2.ink, V2.input),
      (V2.muted, V2.surface),
      (V2.muted, V2.ice),
      (V2.muted, V2.input),
      (V2.warning, V2.warningSurface),
      (V2.danger, V2.dangerSurface),
      (V2.success, V2.tint),
      (V2.informationInk, V2.informationSurface),
      (V2.imageInk, V2.imageSurface),
      (V2.imageAccent, V2.imageSurface),
      (V2.wordmark, V2.surface),
    ]) {
      expect(contrast(ink, surface), greaterThanOrEqualTo(4.5));
    }
  });

  test('order badges retain readable semantic colors', () {
    for (final state in [
      'PENDING',
      'CONFIRMED',
      'PREPARING',
      'READY_FOR_DELIVERY',
      'OUT_FOR_DELIVERY',
      'DELIVERED',
      'CANCELLED',
      'REJECTED',
    ]) {
      final role = trackingRole(state);
      expect(
        contrast(role.ink, role.surface),
        greaterThanOrEqualTo(4.5),
        reason: state,
      );
    }
    expect(trackingRole('CANCELLED').ink, V2.danger);
    expect(trackingRole('DELIVERED').ink, V2.success);
    expect(trackingRole('PREPARING').ink, V2.warning);
  });
}
