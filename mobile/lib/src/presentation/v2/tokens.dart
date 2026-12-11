import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  static const brand = Color(0xFFA84629);
  static const action = Color(0xFFA84629);
  static const ink = Color(0xFF181715);
  static const body = Color(0xFF39352F);
  static const muted = Color(0xFF645F57);
  static const surface = Color(0xFFFAF7F2);
  static const line = Color(0xFFE7E2D9);
  static const success = Color(0xFF0E6B38);
  static const danger = Color(0xFFB3261E);
  static const favorite = Color(0xFFA84629);
  static const tint = Color(0xFFF7DFCE);
  static const deepTintInk = Color(0xFF8F3C14);
  static const ice = Color(0xFFF2EFE9);
  static const panelShadow = BoxShadow(
    color: Color(0x0D181715),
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
