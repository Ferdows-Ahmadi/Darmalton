import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/money.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Favorites extends FavoritesController {
  @override
  Future<Set<String>> build() async => {};
  @override
  Future<void> toggleSku(Medicine medicine) async {
    final next = {...state.requireValue};
    if (!next.add(medicine.id)) next.remove(medicine.id);
    state = AsyncData(next);
  }
}

class _Cart extends CartController {
  final added = <Medicine>[];
  @override
  Future<Cart> build() async =>
      const Cart(id: 'test', items: [], subtotal: '0');
  @override
  Future<void> add(
    Medicine medicine, {
    int quantity = 1,
    String? prescriptionId,
  }) async => added.add(medicine);
}

Medicine _sku(
  String id, {
  bool rx = false,
  bool available = true,
  String? price = '150.00',
  String strength = '5mg',
  String pack = '20 tablets',
  String form = 'Tablet',
}) => Medicine.fromJson({
  'id': id,
  'sku': 'SKU-$id',
  'brand_name': 'Amoxicillin + clavulanate with a long authoritative name',
  'brand_name_dari': 'داروی دارای نام طولانی و اطلاعات اصلی کاتالوگ',
  'dosage_form': {'name': form},
  'strength': strength,
  'pack_size': pack,
  'price': price,
  'available_quantity': available ? 10 : 0,
  'prescription_required': rx,
});
Medicine _offer(
  String id, {
  int percent = 20,
  String regular = '140.00',
  String selling = '112.00',
  bool rx = false,
}) {
  final now = DateTime.now().toUtc();
  return Medicine.fromJson({
    ..._sku(
      id,
      rx: rx,
      strength: '250mg',
      pack: '6 capsules',
      form: 'Capsule',
      price: selling,
    ).toJson(),
    'pricing': {
      'sku_id': id,
      'sku': 'SKU-$id',
      'regular_price': regular,
      'selling_price': selling,
      'currency_code': 'AFN',
      'decimal_places': 2,
      'eligible': true,
      'discount_percent': percent,
      'promotion_id': 'component-test',
      'pricing_version': 'component-test-v1',
      'server_time': now.toIso8601String(),
      'starts_at': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'ends_at': now.add(const Duration(days: 7)).toIso8601String(),
      'quote_expires_at': now.add(const Duration(minutes: 5)).toIso8601String(),
    },
  });
}

Future<_Cart> _pump(
  WidgetTester tester,
  List<Medicine> items, {
  String language = 'en',
  double scale = 1,
  bool live = true,
  double width = 390,
  StitchHomeCard? shelf,

  ValueNotifier<int>? redraw,
  bool scrollableHome = false,

  ProductCardPresentation presentation = ProductCardPresentation.homeDiscovery,
}) async {
  DariStrings.configure(language);
  addTearDown(() => DariStrings.configure('fa'));
  await tester.binding.setSurfaceSize(Size(width, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final cart = _Cart();
  Widget rail() => V2ProductRail(
    items: List.of(items),
    stitchHome: shelf,

    presentation: presentation,
    live: live,
  );
  Widget body() {
    final content = redraw == null
        ? rail()
        : ValueListenableBuilder<int>(
            valueListenable: redraw,
            builder: (_, _, _) => rail(),
          );
    return scrollableHome
        ? SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [content, const SizedBox(height: 1600)],
            ),
          )
        : content;
  }

  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: body()),
      ),
      GoRoute(
        path: '/medicines/:id',
        builder: (_, state) =>
            Scaffold(body: Text('detail ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        favoritesProvider.overrideWith(_Favorites.new),
        cartProvider.overrideWith(() => cart),
      ],
      child: MaterialApp.router(
        theme: buildV2Theme(),
        routerConfig: router,
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return cart;
}

Finder _card(String id) => find.byWidgetPredicate(
  (widget) => widget is V2ProductCard && widget.medicine.id == id,
);
void main() {
  test('exact international pack syntax and known ingredient translations', () {
    final item = Medicine.fromJson({
      ..._sku('record').toJson(),
      'generic_name': 'Iron',
      'generic_name_dari': 'آهن',
      'strength': 'Iron 5 mg per capsule',
      'pack_size': '100 CAPSULE(S) in 1 BOTTLE, PLASTIC',
    });
    final localized = homeVariantMetadata(item, 'fa');
    expect(localized, contains('آهن ۵ میلی‌گرام در هر کپسول'));
    expect(localized, contains('۱۰۰ کپسول در ۱ بوتل, پلاستیکی'));
    expect(
      homeVariantMetadata(item, 'en'),
      contains('100 CAPSULE(S) in 1 BOTTLE, PLASTIC'),
    );
    expect(
      homeVariantMetadata(_sku('veg', pack: '120 Vegetable Cap(s)'), 'fa'),
      contains('۱۲۰ کپسول گیاهی'),
    );
    expect(
      homeVariantMetadata(_sku('tray', pack: '12 BAG in 1 CASE'), 'fa'),
      contains('۱۲ کیسه در ۱ جعبهٔ حمل'),
    );
    expect(
      homeVariantMetadata(
        _sku('cards', pack: '14 administration cards / carton'),
        'fa',
      ),
      contains('۱۴ کارت مصرف دوا / کارتن'),
    );
    final compound = _sku(
      'record',
      strength: 'Botanical X + 7 mcg per 2 softgels',
      pack: '15 TABLET, EXTENDED RELEASE in 1 CARTON',
    );
    expect(
      homeVariantMetadata(compound, 'fa'),
      contains('Botanical X + ۷ میکروگرام در هر ۲ کپسول نرم'),
    );
    expect(
      homeVariantMetadata(compound, 'fa'),
      contains('۱۵ قرص, با رهایش طولانی در ۱ کارتن'),
    );
  });
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Medium.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });

  for (final width in [360.0, 390.0, 411.4, 430.0]) {
    testWidgets('initial shelf shows three whole price labels at $width', (
      tester,
    ) async {
      await _pump(
        tester,
        [_sku('a'), _sku('b'), _sku('c'), _sku('d')],
        width: width,
        shelf: StitchHomeCard.shelf,
      );
      expect(tester.getRect(_card('a')).right, closeTo(width - 14, .01));
      expect(tester.getRect(_card('c')).left, closeTo(14, .01));
      expect(tester.getRect(_card('d')).right, lessThan(14));
    });
  }
  for (final language in ['en', 'fa']) {
    for (final width in [360.0, 390.0, 430.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'Stitch shelf, exact pack, and deliberate detail navigation $language/$width/$scale',
          (tester) async {
            final items = [
              _sku('a'),
              _sku('b', rx: true),
              _sku('c', available: false),
              _sku('d'),
            ];
            final cart = await _pump(
              tester,
              items,
              language: language,
              scale: scale,
              width: width,
            );
            final a = tester.getRect(_card('a')),
                b = tester.getRect(_card('b'));
            expect(a.top, b.top);
            expect(a.width, closeTo((width - 44) / 3, .1));
            expect((a.left - b.left).abs(), closeTo(a.width + 8, .1));
            final stage = tester.getRect(
              find.byKey(const ValueKey('card-image-stage-a')),
            );
            expect(stage.height, closeTo(stage.width, .01));
            expect(find.byKey(const ValueKey('home-add-a')), findsNothing);
            final action = find.byKey(const ValueKey('product-card-open-a'));
            expect(tester.getSize(action).width, greaterThanOrEqualTo(44));
            final metadata = find.text(
              homeVariantMetadata(items.first, language),
            );
            expect(metadata, findsWidgets);
            expect(
              tester.widget<Text>(metadata.first).textDirection,
              language == 'en' ? TextDirection.ltr : TextDirection.rtl,
            );
            await tester.tap(action);
            await tester.pumpAndSettle();
            expect(find.text('detail a'), findsOneWidget);
            expect(cart.added, isEmpty);
            Navigator.of(tester.element(find.text('detail a'))).pop();
            await tester.pumpAndSettle();
            final rxAction = find.byKey(const ValueKey('product-card-open-b'));
            await tester.tap(rxAction);
            await tester.pumpAndSettle();
            expect(find.text('detail b'), findsOneWidget);
            expect(cart.added, isEmpty);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
    testWidgets(
      'available offer is bound to exact pack and stale prices are withheld $language',
      (tester) async {
        final m = _offer('sale');
        await _pump(tester, [
          m,
          _sku('no-price', price: null),
        ], language: language);
        expect(find.text(formatV2Afn('112.00', language)), findsOneWidget);
        final previous = tester.widget<Text>(
          find.byKey(const ValueKey('card-previous-price-sale')),
        );
        expect(previous.data, formatV2Afn('140.00', language));
        expect(previous.style?.decoration, TextDecoration.lineThrough);
        expect(find.text(formatV2Percent(20, language)), findsOneWidget);
        final unavailable = DariStrings.t(
          'قیمت در دسترس نیست',
          'Price unavailable',
        );
        expect(find.text(unavailable), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'offline pack never exposes a live price or invokes cart $language',
      (tester) async {
        final cart = await _pump(
          tester,
          [_offer('sale')],
          live: false,
          language: language,
        );
        expect(find.byKey(const ValueKey('card-discount-sale')), findsNothing);
        expect(find.text(formatV2Afn('112.00', language)), findsNothing);
        expect(find.byKey(const ValueKey('home-add-sale')), findsNothing);
        expect(find.byIcon(Icons.info_outline), findsNothing);
        await tester.tap(find.byKey(const ValueKey('card-image-stage-sale')));
        await tester.pumpAndSettle();
        expect(cart.added, isEmpty);
        expect(find.text('detail sale'), findsOneWidget);
      },
    );
  }
}
