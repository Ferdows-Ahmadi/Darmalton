import '../../core/pricing.dart';

/// Format an API decimal without floating-point rounding or changing its value.
/// NBSP keeps currency with its amount; consumers can give long prices a row.
String formatV2Afn(String amount, String languageCode) {
  var value = amount.trim();
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(value) && value.contains('.')) {
    final parts = value.split('.');
    final fraction = parts.last.replaceFirst(RegExp(r'0+$'), '');
    // Both storefronts display two AFN subunit digits for fractional prices.
    // Preserve any additional meaningful digits in legacy cached values.
    value = fraction.isEmpty
        ? parts.first
        : "${parts.first}.${fraction.padRight(2, '0')}";
  }
  if (languageCode == 'en') return '$value\u00a0AFN';
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(value)) {
    final parts = value.split('.');
    parts[0] = parts[0].replaceAllMapped(
      RegExp(r'[0-9](?=(?:[0-9]{3})+$)'),
      (m) => '${m[0]}٬',
    );
    value = parts.join('.');
  }
  value = _persianDigits(value);
  value = value.replaceAll('.', '٫');
  return languageCode == 'ps' ? '$value\u00a0افغانۍ' : '$value\u00a0افغانی';
}

String _persianDigits(String value) => value.replaceAllMapped(
  RegExp(r'[0-9]'),
  (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
);

String formatV2Count(int value, String language) =>
    language == 'en' ? value.toString() : _persianDigits(value.toString());

String formatV2Percent(int percentage, String language) =>
    '${formatV2Count(percentage, language)}${language == 'en' ? '%' : '٪'}';

String? calculateV2Subtotal(String? unitPrice, int quantity) {
  final cents = PriceQuote.moneyMinor(unitPrice);
  if (cents == null || quantity < 1) return null;
  final base = BigInt.from(100);
  final total = cents * BigInt.from(quantity);
  return '${total ~/ base}.${(total % base).toString().padLeft(2, '0')}';
}
