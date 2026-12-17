Set<String> _ids(Object? value) =>
    (value as List? ?? const []).whereType<String>().toSet();

/// A single encrypted write moves guest saves to an account and records its
/// pending deltas. Unrelated accounts and concurrent server saves stay intact.
class FavoriteLedger {
  FavoriteLedger(this.guest, this.accounts);
  final Set<String> guest;
  final Map<String, FavoriteAccount> accounts;
  factory FavoriteLedger.decode(Object? json) {
    if (json is! Map) return FavoriteLedger(_ids(json), {});
    final accounts = json['accounts'] as Map? ?? const {};
    return FavoriteLedger(_ids(json['guest']), {
      for (final entry in accounts.entries)
        entry.key as String: FavoriteAccount.decode(entry.value as Map),
    });
  }
  FavoriteAccount claim(String owner) {
    final account = accounts.putIfAbsent(
      owner,
      () => FavoriteAccount({}, {}, {}),
    );
    account.change({...account.ids, ...guest});
    guest.clear();
    return account;
  }

  Map<String, dynamic> toJson() => {
    'guest': guest.toList(),
    'accounts': {
      for (final entry in accounts.entries) entry.key: entry.value.toJson(),
    },
  };
}

class FavoriteAccount {
  FavoriteAccount(this.ids, this.add, this.remove);
  Set<String> ids, add, remove;
  factory FavoriteAccount.decode(Map data) => FavoriteAccount(
    _ids(data['ids']),
    _ids(data['add']),
    _ids(data['remove']),
  );
  void change(Set<String> next) {
    final added = next.difference(ids), removed = ids.difference(next);
    add.removeAll(removed);
    remove.removeAll(added);
    add.addAll(added);
    remove.addAll(removed);
    ids = next;
  }

  Map<String, dynamic> toJson() => {
    'ids': ids.toList(),
    'add': add.toList(),
    'remove': remove.toList(),
  };
}
