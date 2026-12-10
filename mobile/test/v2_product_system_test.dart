import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/local_cache.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> sku(String id, String family) => {
  'id': id,
  'brand_name': 'Medicine',
  'family_code': family,
  'strength': id == 'a' ? '5mg' : '10mg',
  'manufacturer': {'name': 'Real manufacturer'},
  'price': '120.50',
  'available_quantity': 8,
  'prescription_required': true,
};
Medicine family() => Medicine.fromJson({
  ...sku('a', 'f'),
  'family_variants': [sku('a', 'f'), sku('b', 'f')],
});

class FavoriteCache extends LocalCacheStore {
  Set<String> ids = {'b'};
  bool fail = false;
  @override
  Future<Set<String>> readFavoriteIds() async => {...ids};
  @override
  Future<void> writeFavoriteIds(Set<String> next) async {
    await Future<void>.delayed(Duration.zero);
    if (fail) throw StateError('disk unavailable');
    ids = {...next};
  }

  @override
  Future<void> rememberFavoriteMetadata(Medicine m) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf'));
    await loader.load();
  });
  test(
    'real family members survive cache, but all nested sale values are removed',
    () {
      final cached = Medicine.fromJson(family().toCacheJson());
      expect(cached.variants.map((m) => m.id), ['a', 'b']);
      expect(cached.price, isNull);
      expect(
        cached.variants.every(
          (m) => m.price == null && m.availableQuantity == 0,
        ),
        isTrue,
      );
      expect(
        groupMedicineFamilies([
          Medicine.fromJson(sku('a', 'f')),
          Medicine.fromJson(sku('b', 'f')),
        ]).length,
        1,
      );
      expect(
        groupMedicineFamilies([
          Medicine.fromJson(sku('a', '')),
          Medicine.fromJson(sku('b', '')),
        ]).length,
        2,
      );
      expect(
        groupMedicineFamilies([
          Medicine.fromJson(sku('a', 'f')),
          Medicine.fromJson(sku('b', 'unrelated')),
        ]).length,
        2,
      );
    },
  );
  test(
    'family favorite removes legacy member IDs, serializes rapid changes and never fakes failed save',
    () async {
      final cache = FavoriteCache();
      final c = ProviderContainer(
        overrides: [localCacheProvider.overrideWithValue(cache)],
      );
      addTearDown(c.dispose);
      await c.read(favoritesProvider.future);
      await c.read(favoritesProvider.notifier).toggleFamily(family());
      expect(cache.ids, isEmpty);
      await Future.wait([
        c.read(favoritesProvider.notifier).toggle('a'),
        c.read(favoritesProvider.notifier).toggle('b'),
      ]);
      expect(cache.ids, {'a', 'b'});
      cache.fail = true;
      await expectLater(
        c.read(favoritesProvider.notifier).toggle('a'),
        throwsStateError,
      );
      expect(c.read(favoritesProvider).value, {'a', 'b'});
    },
  );
  for (final language in ['fa', 'en']) {
    for (final width in [320.0, 390.0]) {
      testWidgets(
        'family card $language $width preserves explicit Rx and selection without overflow',
        (tester) async {
          DariStrings.configure(language);
          addTearDown(() => DariStrings.configure('fa'));
          await tester.binding.setSurfaceSize(Size(width, 850));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                localCacheProvider.overrideWithValue(FavoriteCache()),
              ],
              child: MaterialApp(
                theme: buildV2Theme(),
                home: Directionality(
                  textDirection: language == 'fa'
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  child: Scaffold(body: V2ProductRail(items: [family()])),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.descendant(
              of: find.byKey(const ValueKey('home-rx-badge-a')),
              matching: find.text(DariStrings.t('نسخه‌ای', 'Rx')),
            ),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('home-rx-badge-a')), findsOneWidget);
          expect(find.byIcon(Icons.add_shopping_cart_outlined), findsNothing);
          expect(
            find.text(DariStrings.t('انتخاب گونه', 'Select a variant')),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
