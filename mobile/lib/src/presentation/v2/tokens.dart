import 'package:flutter/material.dart';

/// V2 visual roles. Business values and copy never live in the theme.
abstract final class V2 {
  /// Keep quantities, units, prices and punctuation in the language's order
  /// even when a surrounding row has a fixed physical layout.
  static TextDirection readingDirection(BuildContext context) =>
      Localizations.localeOf(context).languageCode == 'en'
      ? TextDirection.ltr
      : TextDirection.rtl;

  static CustomerPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? const CustomerPalette.dark()
      : const CustomerPalette.light();
  static const brand = Color(0xFF202628);
  static const action = Color(0xFF202628);
  static const ink = Color(0xFF16191b);
  static const body = Color(0xFF303639);
  static const muted = Color(0xFF596165);
  static const surface = Color(0xFFffffff);
  static const line = Color(0xFFe2e5e7);
  static const success = Color(0xFF087246);
  static const danger = Color(0xFFb72439);
  static const favorite = Color(0xffba3148);
  static const tint = Color(0xFFeef1f2);
  static const deepTintInk = Color(0xFF343c41);
  static const ice = Color(0xFFf5f6f6);
  static const panelShadow = BoxShadow(
    color: Color(0x0D16191b),
    blurRadius: 12,
    offset: Offset(0, 4),
  );
  static const gutter = EdgeInsets.symmetric(horizontal: 14);
  static const sectionGap = 20.0;
  static const cardRadius = BorderRadius.all(Radius.circular(14));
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

/// Neutral surfaces, readable type and restrained status colors.
class CustomerPalette {
  const CustomerPalette.light() : dark = false;
  const CustomerPalette.dark() : dark = true;
  final bool dark;
  Color get brand => dark ? const Color(0xfff2f4f5) : V2.brand;
  Color get action => dark ? const Color(0xfff2f4f5) : V2.action;
  Color get ink => dark ? const Color(0xfff7f8f9) : V2.ink;
  Color get body => dark ? const Color(0xffe3e6e8) : V2.body;
  Color get muted => dark ? const Color(0xffb3bbbf) : V2.muted;
  Color get surface => dark ? const Color(0xff14181b) : V2.surface;
  Color get panel => dark ? const Color(0xff202527) : Colors.white;
  Color get line => dark ? const Color(0xff393f42) : V2.line;
  Color get successSurface =>
      dark ? const Color(0xff18382a) : const Color(0xffe5f6ed);
  Color get success => dark ? const Color(0xff76dda6) : V2.success;
  Color get danger => dark ? const Color(0xffff99a9) : V2.danger;
  Color get favorite => dark ? const Color(0xffff94a7) : V2.favorite;
  Color get tint => dark ? const Color(0xff30373a) : V2.tint;
  Color get deepTintInk => dark ? const Color(0xffe5eaed) : V2.deepTintInk;
  Color get ice => dark ? const Color(0xff282e31) : V2.ice;
  Color adapt(Color light, Color alternate) => dark ? alternate : light;
  TextStyle text(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color? color,
    double height = 1.5,
  }) => V2.text(size, weight: weight, color: color ?? body, height: height);
}
