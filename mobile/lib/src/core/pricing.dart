/// A server-authoritative exact-SKU price, with a short verification lifetime.
/// No client-side discount calculation is used to choose a selling price.
class PriceQuote {
  PriceQuote._(this.data, this.receivedAt);
  final Map<String, dynamic> data;
  final DateTime receivedAt;

  static PriceQuote? tryParse(Object? value, String medicineId, String? price) {
    if (value is! Map) return null;
    final q = PriceQuote._(
      Map<String, dynamic>.from(value),
      DateTime.now().toUtc(),
    );
    if (q.skuId != medicineId ||
        q.currencyCode != 'AFN' ||
        q.data['decimal_places'] != 2 ||
        q.pricingVersion.isEmpty ||
        q.serverTime == null ||
        q.quoteExpiresAt == null ||
        q.sellingPrice != price ||
        (price != null && moneyMinor(price) == null)) {
      return null;
    }
    return q;
  }

  String get skuId => data['sku_id'] as String? ?? '';
  String get sku => data['sku'] as String? ?? '';
  String get branchId => data['branch_id'] as String? ?? '';
  String get channel => data['channel'] as String? ?? '';
  String get currencyCode => data['currency_code'] as String? ?? '';
  String? get regularPrice => data['regular_price'] as String?;
  String? get sellingPrice => data['selling_price'] as String?;
  String? get promotionId => data['promotion_id'] as String?;
  String get pricingVersion => data['pricing_version'] as String? ?? '';
  int get discountPercent => data['discount_percent'] as int? ?? 0;
  bool get eligible => data['eligible'] == true;
  bool get isDevelopmentTest => data['is_development_test'] == true;
  DateTime? _date(String key) =>
      DateTime.tryParse(data[key] as String? ?? '')?.toUtc();
  DateTime? get startsAt => _date('starts_at');
  DateTime? get endsAt => _date('ends_at');
  DateTime? get quoteExpiresAt => _date('quote_expires_at');
  DateTime? get serverTime => _date('server_time');
  DateTime get serverTimeNow => (serverTime ?? receivedAt).add(
    DateTime.now().toUtc().difference(receivedAt),
  );
  bool get isFresh =>
      serverTime != null &&
      quoteExpiresAt != null &&
      serverTimeNow.isBefore(quoteExpiresAt!);
  bool get isCurrentOffer {
    final regular = moneyMinor(regularPrice),
        selling = moneyMinor(sellingPrice);
    return isFresh &&
        eligible &&
        promotionId?.isNotEmpty == true &&
        startsAt != null &&
        endsAt != null &&
        !serverTimeNow.isBefore(startsAt!) &&
        serverTimeNow.isBefore(endsAt!) &&
        regular != null &&
        selling != null &&
        selling > BigInt.zero &&
        regular > selling &&
        discountPercent > 0 &&
        discountPercent < 100 &&
        ((regular - selling) * BigInt.from(100)) ~/ regular ==
            BigInt.from(discountPercent);
  }

  Map<String, dynamic> toJson() => {
    ...data,
    'server_time': serverTimeNow.toIso8601String(),
  };
  static BigInt? moneyMinor(String? value) {
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(value ?? '');
    if (match == null) return null;
    return BigInt.parse(match[1]!) * BigInt.from(100) +
        BigInt.parse((match[2] ?? '').padRight(2, '0'));
  }
}
