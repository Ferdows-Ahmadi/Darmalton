import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  static const brand = Color(0xFF46BEC2);
  static const action = Color(0xFF0756E4);
  static const ink = Color(0xFF101827);
  static const body = Color(0xFF334155);
  static const muted = Color(0xFF495970);
  static const surface = Color(0xFFF4F6FC);
  static const line = Color(0xFFDFE5F1);
  static const success = Color(0xFF117343);
  static const danger = Color(0xFFB4233C);
  static const favorite = Color(0xFFC03760);
  static const tint = Color(0xFFDDEAFF);
  static const ice = Color(0xFFEAF1FF);
  static const panelShadow = BoxShadow(
    color: Color(0x101E407D),
    blurRadius: 12,
    offset: Offset(0, 4),
  );
  static const gutter = EdgeInsets.symmetric(horizontal: 16);
  static const sectionGap = 24.0;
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
