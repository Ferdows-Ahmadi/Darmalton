import 'package:flutter/widgets.dart';

/// Isolate data runs without changing their values or the surrounding direction.
/// FSI lets real Dari pack labels keep RTL while Latin strength/SKU stays LTR.
String isolateMetadata(String value) => '\u2068$value\u2069';

String productMetadata(String strength, String packSize) => [
  strength,
  packSize,
].where((v) => v.isNotEmpty).map(isolateMetadata).join(' · ');

/// Use the first letter, ignoring neutral punctuation and numeric prefixes.
/// Never rewrite the editing value: selection and IME composition stay intact.
TextDirection searchTextDirection(String value, TextDirection fallback) {
  final letter = RegExp(r'\p{L}', unicode: true);
  for (final rune in value.runes) {
    if (!letter.hasMatch(String.fromCharCode(rune))) continue;
    return (rune >= 0x590 && rune <= 0x8ff) ||
            (rune >= 0xfb1d && rune <= 0xfdff) ||
            (rune >= 0xfe70 && rune <= 0xfeff)
        ? TextDirection.rtl
        : TextDirection.ltr;
  }
  return fallback;
}
