/// Isolate data runs without changing their values or the surrounding direction.
/// FSI lets real Dari pack labels keep RTL while Latin strength/SKU stays LTR.
String isolateMetadata(String value) => '\u2068$value\u2069';

String productMetadata(String strength, String packSize) => [
  strength,
  packSize,
].where((v) => v.isNotEmpty).map(isolateMetadata).join(' · ');

String productPrice(String amount, String currency) =>
    '${isolateMetadata(amount)} ${isolateMetadata(currency)}';
