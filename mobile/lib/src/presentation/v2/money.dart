/// Format an API decimal without floating-point rounding or changing its value.
/// NBSP keeps currency with its amount; consumers can give long prices a row.
String formatV2Afn(String amount, String languageCode) {
  var value = amount.trim();
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(value) && value.contains('.')) {
    value = value
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }
  if (languageCode == 'en') return '$value\u00a0AFN';
  value = value.replaceAllMapped(
    RegExp(r'[0-9]'),
    (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
  );
  value = value.replaceAll('.', '٫');
  return '$value\u00a0افغانی';
}
