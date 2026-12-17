import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

const _guestCartKey = 'darmalton_guest_cart_v1';
const _guestPromptKey = 'darmalton_guest_prompt_seen_v1';

class GuestCartEntry {
  const GuestCartEntry({
    required this.medicine,
    required this.quantity,
    this.lineId,
    this.previous = 0,
  });

  factory GuestCartEntry.fromJson(Map<String, dynamic> json) {
    final cached = Map<String, dynamic>.from(
      json['medicine'] as Map<String, dynamic>,
    );
    cached['price'] = null;
    cached['pricing'] = null;
    cached['available_quantity'] = 0;
    cached['pharmacy_in_stock'] = false;
    return GuestCartEntry(
      medicine: Medicine.fromJson(cached),
      quantity: json['quantity'] as int,
      previous: json['previous'] as int? ?? 0,
      lineId: json['line'] as String?,
    );
  }

  final Medicine medicine;
  final int quantity;
  final String? lineId;
  final int previous;
  bool get changed => quantity != previous;
  bool get safe =>
      quantity >= 0 &&
      previous >= 0 &&
      medicine.id.isNotEmpty &&
      !medicine.requiresPrescriptionForPurchase &&
      medicine.canOrder;

  Map<String, dynamic> toJson() => {
    'medicine': {...medicine.toCacheJson(), 'family_variants': const []},
    'quantity': quantity,
    'previous': previous,
    'line': lineId,
  };

  GuestCartEntry copyWith({Medicine? medicine, int? quantity}) =>
      GuestCartEntry(
        medicine: medicine ?? this.medicine,
        quantity: quantity ?? this.quantity,
        lineId: lineId,
        previous: previous,
      );
}

/// Only OTC metadata, last-known display prices, existing line id and quantities
/// survive. Never persist an authorization, prescription, address or order here.
class CartDraft {
  const CartDraft(this.cartId, this.lines);
  final String cartId;
  final List<GuestCartEntry> lines;
  bool get pending => lines.any((e) => e.changed);
  factory CartDraft.capture(Cart cart) => CartDraft(cart.id, [
    for (final line in cart.items)
      if (!line.requiresPrescription &&
          line.prescriptionId == null &&
          line.authorization == null &&
          line.medicine.dispensingStatus == 'non_prescription')
        GuestCartEntry(
          medicine: line.medicine,
          quantity: line.quantity,
          previous: line.quantity,
          lineId: line.id,
        ),
  ]);
  String encode() => jsonEncode({
    'id': cartId,
    'items': [
      for (final e in lines)
        if (e.safe) e.toJson(),
    ],
  });
  factory CartDraft.decode(String source) {
    final raw = jsonDecode(source) as Map<String, dynamic>;
    final rows = (raw['items'] as List).map(
      (row) => GuestCartEntry.fromJson(row as Map<String, dynamic>),
    );
    return CartDraft(
      raw['id'] as String,
      rows
          .where(
            (e) => e.safe && e.medicine.dispensingStatus == 'non_prescription',
          )
          .toList(),
    );
  }
}

final cartDraftStoreProvider = Provider<CartDraftStore>(
  (ref) => CartDraftStore(),
);

class CartDraftStore {
  CartDraftStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  String _key(String owner) =>
      'darmalton_cart_draft_v1_${base64Url.encode(utf8.encode(owner))}';
  Future<CartDraft?> read(String owner) async {
    final data = await _storage.read(key: _key(owner));
    if (data == null) return null;
    try {
      return CartDraft.decode(data);
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  Future<void> write(String owner, CartDraft draft) => draft.lines.isEmpty
      ? _storage.delete(key: _key(owner))
      : _storage.write(key: _key(owner), value: draft.encode());
  Future<void> clear(String owner) async {
    await _storage.delete(key: _key(owner));
    await _storage.delete(key: '${_key(owner)}_receipt');
  }

  Future<String?> receipt(String owner) =>
      _storage.read(key: '${_key(owner)}_receipt');
  Future<void> rememberReceipt(String owner, String? version) =>
      _storage.write(key: '${_key(owner)}_receipt', value: version);
}

bool draftCart(Cart? cart) => cart?.id.startsWith('draft:') == true;

abstract interface class GuestSessionStore {
  Future<List<GuestCartEntry>> loadCart();
  Future<void> saveCart(List<GuestCartEntry> entries);
  Future<bool> hasSeenAccountPrompt();
  Future<void> markAccountPromptSeen();
}

class SecureGuestSessionStore implements GuestSessionStore {
  SecureGuestSessionStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<List<GuestCartEntry>> loadCart() async {
    final value = await _storage.read(key: _guestCartKey);
    if (value == null || value.isEmpty) return const [];
    try {
      final decoded = jsonDecode(value) as List<dynamic>;
      return decoded
          .map((item) => GuestCartEntry.fromJson(item as Map<String, dynamic>))
          .where((entry) => entry.safe && entry.quantity > 0)
          .toList();
    } on FormatException {
      await _storage.delete(key: _guestCartKey);
      return const [];
    } on TypeError {
      await _storage.delete(key: _guestCartKey);
      return const [];
    }
  }

  @override
  Future<void> saveCart(List<GuestCartEntry> entries) async {
    if (entries.isEmpty) {
      await _storage.delete(key: _guestCartKey);
      return;
    }
    await _storage.write(
      key: _guestCartKey,
      value: jsonEncode(
        entries
            .where((entry) => entry.safe && entry.quantity > 0)
            .map((entry) => entry.toJson())
            .toList(),
      ),
    );
  }

  @override
  Future<bool> hasSeenAccountPrompt() async =>
      await _storage.read(key: _guestPromptKey) == 'true';

  @override
  Future<void> markAccountPromptSeen() =>
      _storage.write(key: _guestPromptKey, value: 'true');
}

int moneyToMinorUnits(String? value) {
  final parts = (value ?? '0').split('.');
  final whole = int.tryParse(parts.first) ?? 0;
  final fraction = parts.length > 1
      ? int.tryParse(parts[1].padRight(2, '0').substring(0, 2)) ?? 0
      : 0;
  return whole * 100 + fraction;
}

String minorUnitsToMoney(int value) =>
    '${value ~/ 100}.${(value % 100).toString().padLeft(2, '0')}';
