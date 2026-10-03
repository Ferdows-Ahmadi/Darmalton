import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  static const brand = Color(0xFF42C1C6);
  static const action = Color(0xFF0B5960);
  static const ink = Color(0xFF172D39);
  static const body = Color(0xFF465A60);
  static const muted = Color(0xFF6B7F85);
  static const surface = Color(0xFFF5F8F8);
  static const line = Color(0xFFE3EAEA);
  static const success = Color(0xFF247446);
  static const danger = Color(0xFFAD3147);
  static const favorite = Color(0xFFE75B73);
  static const gutter = EdgeInsets.symmetric(horizontal: 16);
  static const sectionGap = 24.0;
  static const cardRadius = BorderRadius.all(Radius.circular(12));
  static const campaignRadius = BorderRadius.all(Radius.circular(16));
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
