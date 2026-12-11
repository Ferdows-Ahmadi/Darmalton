import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  static const action = Color(0xFF008069);
  static const brand = action;
  static const onAction = Color(0xFFFFFFFF);
  static const selectedInk = Color(0xFF075E54);
  static const ink = Color(0xFF111B21);
  static const body = ink;
  // Slightly deeper than #667781 to keep small text readable on filled inputs.
  static const muted = Color(0xFF5A6B75);
  static const surface = Color(0xFFFFFFFF);
  static const line = Color(0xFFE9EDEF);
  static const input = Color(0xFFF0F2F5);
  static const transparentSurface = Color(0x00FFFFFF);
  static const success = Color(0xFF0E6B38);
  static const danger = Color(0xFFB3261E);
  static const warning = Color(0xFF87551F);
  static const warningSurface = Color(0xFFF9EAD9);
  static const dangerSurface = Color(0xFFF8EEEE);
  static const informationInk = Color(0xFF285882);
  static const informationSurface = Color(0xFFEDF3FF);
  static const favorite = action;
  static const tint = Color(0xFFD9FDD3);
  static const ice = Color(0xFFF7F8FA);
  static const panelShadow = BoxShadow(
    color: Color(0x0D111B21),
    blurRadius: 12,
    offset: Offset(0, 4),
  );
  static const gutter = EdgeInsets.symmetric(horizontal: 14);
  static const sectionGap = 16.0;
  static const cardRadius = BorderRadius.all(Radius.circular(16));
  static const campaignRadius = BorderRadius.all(Radius.circular(20));
  static TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = body,
    double height = 1.5,
  }) => TextStyle(
    fontFamily: 'Vazirmatn',
    fontSize: size,
    fontWeight: weight,
    height: height,
    color: color,
  );
}
