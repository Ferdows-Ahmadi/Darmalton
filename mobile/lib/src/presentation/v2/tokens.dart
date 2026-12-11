import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  static const action = Color(0xFF21C063);
  static const brand = surface;
  static const onAction = surface;
  static const selectedInk = Color(0xFFC8F5D8);
  static const ink = Color(0xFFF5F6F6);
  static const body = ink;
  static const muted = Color(0xFFA0AAAF);
  static const surface = Color(0xFF0D1215);
  static const line = Color(0xFF2B3338);
  static const input = Color(0xFF22282C);
  static const transparentSurface = Color(0x000D1215);
  static const wordmark = Colors.white;
  // Artwork stages keep a neutral backing and separate text colors.
  static const imageSurface = Color(0xFFF7F8FA);
  static const imageInk = Color(0xFF111B21);
  static const imageAccent = Color(0xFF075E54);
  static const success = Color(0xFF75E1A2);
  static const danger = Color(0xFFFFABA5);
  static const warning = Color(0xFFFFCF86);
  static const warningSurface = Color(0xFF382A1B);
  static const dangerSurface = Color(0xFF3C2526);
  static const informationInk = Color(0xFFA9D1F6);
  static const informationSurface = Color(0xFF1A2D3A);
  static const favorite = action;
  static const tint = Color(0xFF123B2D);
  static const ice = Color(0xFF1A2024);
  static const panelShadow = BoxShadow(
    color: Color(0x33000000),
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
