import 'package:darmalton_pharmacy/src/presentation/v2/tokens.dart';
import 'dart:ui' as ui;
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/widgets.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/money.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_system.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  ValueNotifier<int>? redraw,
  bool scrollableHome = false,

  ProductCardPresentation presentation = ProductCardPresentation.homeDiscovery,
  ProductCardActionAccent accent = ProductCardActionAccent.cobalt,
}) async {
  DariStrings.configure(language);
  addTearDown(() => DariStrings.configure('fa'));
  await tester.binding.setSurfaceSize(const Size(392.72727, 1200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final cart = _Cart();
  Widget rail() => V2ProductRail(
    items: List.of(items),

    presentation: presentation,
    actionAccent: accent,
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
          child: child!,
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
Finder _price(String amount, String language) => find.byWidgetPredicate(
  (widget) =>
      widget is Semantics &&
      widget.properties.label == formatV2Afn(amount, language),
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
  for (final language in ['en', 'fa']) {
    testWidgets('three-card Home keeps photos and wraps names $language', (
      tester,
    ) async {
      final items = [_sku('a'), _sku('b'), _sku('c'), _sku('d')];
      await _pump(tester, items, language: language);
      final cards = items
          .take(3)
          .map((m) => tester.getRect(_card(m.id)))
          .toList();
      for (final card in cards) {
        expect(card.width, closeTo(114.90909, .01));
        expect(card.left, greaterThanOrEqualTo(15.99));
        expect(card.right, lessThanOrEqualTo(376.74));
        expect(card.top, cards.first.top);
        expect(card.height, cards.first.height);
      }
      expect(
        tester.getSize(find.byKey(const ValueKey('card-image-stage-a'))).height,
        closeTo(80.26909, .01),
      );
      expect(find.byKey(const ValueKey('home-add-a')), findsOneWidget);
      expect(find.byIcon(Icons.add_shopping_cart_outlined), findsNWidgets(4));
      final title = tester.widget<Text>(
        find.text(items.first.displayName).first,
      );
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
      expect(title.style!.fontSize, 13.25);
      final fourth = tester.getRect(_card('d'));
      expect(fourth.top, closeTo(cards.first.bottom + V2MedicineGrid.gap, .01));
      expect(fourth.left, closeTo(cards.first.left, .01));
      await tester.drag(find.byType(ListView), const Offset(-200, 0));
      await tester.pumpAndSettle();
      expect(tester.getRect(_card('a')), cards.first);
      expect(tester.takeException(), isNull);
    });
    testWidgets('metadata groups naturally and no phantom rows $language', (
      tester,
    ) async {
      final detailed = _sku('detailed'),
          sparse = _sku('sparse', strength: '', pack: '', form: ''),
          discounted = _offer('discounted', rx: true);
      await _pump(tester, [detailed, sparse, discounted], language: language);
      final footer = tester.getRect(
            find.byKey(const ValueKey('card-footer-detailed')),
          ),
          metadata = tester.getRect(
            find.text(homeVariantMetadata(detailed, language)),
          ),
          title = tester.getRect(
            find.descendant(
              of: _card('detailed'),
              matching: find.text(detailed.displayName),
            ),
          );
      expect(metadata.top - title.bottom, closeTo(4.5, .6));
      final stock = tester.getRect(
        find.descendant(
          of: _card('detailed'),
          matching: find.text(DariStrings.t('موجود در انبار', 'In stock')),
        ),
      );
      expect(stock.top - metadata.bottom, closeTo(4, .1));
      expect(footer.top - stock.bottom, greaterThanOrEqualTo(5.9));
      expect(footer.height, greaterThanOrEqualTo(44));
      final metadataText = tester.widget<Text>(
        find.text(homeVariantMetadata(detailed, language)),
      );
      expect(metadataText.maxLines, 3);
      expect(metadataText.softWrap, isNot(false));
      expect(metadataText.overflow, TextOverflow.ellipsis);
      expect(
        find.byTooltip(homeVariantMetadata(detailed, language)),
        findsOneWidget,
      );
      final sparseFooter = tester.getRect(
            find.byKey(const ValueKey('card-footer-sparse')),
          ),
          sparseTitle = tester.getRect(
            find.descendant(
              of: _card('sparse'),
              matching: find.text(sparse.displayName),
            ),
          );
      final sparseStock = tester.getRect(
        find.descendant(
          of: _card('sparse'),
          matching: find.text(DariStrings.t('موجود در انبار', 'In stock')),
        ),
      );
      expect(sparseStock.top - sparseTitle.bottom, inInclusiveRange(4, 45));
      expect(sparseFooter.top - sparseStock.bottom, greaterThanOrEqualTo(5.9));
      expect(sparseFooter.bottom, closeTo(footer.bottom, .1));
      expect(
        find.byKey(const ValueKey('card-discount-detailed')),
        findsNothing,
      );
      expect(
        ['detailed', 'sparse', 'discounted']
            .map(
              (id) => tester
                  .getRect(find.byKey(ValueKey('card-image-stage-$id')))
                  .top,
            )
            .toSet()
            .length,
        1,
      );
      expect(
        [
          'detailed',
          'sparse',
          'discounted',
        ].map((id) => tester.getSize(_card(id)).height).toSet().length,
        1,
      );
      expect(tester.takeException(), isNull);
    });
    testWidgets(
      'card opens exact SKU and Favorites remains independent $language',
      (tester) async {
        final cart = await _pump(tester, [
          _sku('exact'),
          _sku('second'),
          _sku('third'),
        ], language: language);
        final cardRebuilds = <String>[];
        final favoriteRebuilds = <String>[];
        final previousHook = debugOnRebuildDirtyWidget;
        debugOnRebuildDirtyWidget = (element, builtOnce) {
          previousHook?.call(element, builtOnce);
          final widget = element.widget;
          if (widget is V2ProductCard) {
            cardRebuilds.add(widget.medicine.id);
          }
          if (widget is V2FavoriteButton) {
            favoriteRebuilds.add(widget.medicine.id);
          }
        };
        addTearDown(() => debugOnRebuildDirtyWidget = previousHook);
        await tester.tap(find.byKey(const ValueKey('favorite-exact')));
        await tester.pumpAndSettle();
        expect(cardRebuilds, isEmpty);
        expect(favoriteRebuilds, ['exact']);
        debugOnRebuildDirtyWidget = previousHook;
        expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
        expect(find.text('detail exact'), findsNothing);
        expect(cart.added, isEmpty);
        await tester.tap(find.byKey(const ValueKey('product-card-open-exact')));
        await tester.pumpAndSettle();
        expect(find.text('detail exact'), findsOneWidget);
        expect(cart.added, isEmpty);
      },
    );
    testWidgets(
      'family card opens the exact SKU shown in image, metadata and price $language',
      (tester) async {
        final five = Medicine.fromJson({
              ..._sku('five', price: '60.00').toJson(),
              'sku': 'MED-0058',
            }),
            ten = _sku('ten', price: '100.00', strength: '10mg');
        final family = Medicine.fromJson({
          ...ten.toJson(),
          'id': 'ten',
          'family_code': 'family-085a7515e640e437',
          'family_variants': [ten.toJson(), five.toJson()],
        });
        final cart = await _pump(tester, [family], language: language);
        expect(
          find.text(language == 'en' ? 'Select a variant' : 'انتخاب گونه'),
          findsNothing,
        );
        expect(_price('60.00', language), findsNothing);
        expect(_price('100.00', language), findsOneWidget);
        expect(find.text(homeVariantMetadata(ten, language)), findsOneWidget);
        expect(
          tester.widget<MedicineImage>(find.byType(MedicineImage)).medicine.id,
          ten.id,
        );
        await tester.tap(find.byKey(const ValueKey('product-card-open-ten')));
        await tester.pumpAndSettle();
        expect(find.text('detail ten'), findsOneWidget);
        expect(cart.added, isEmpty);
      },
    );
    testWidgets('Rx is inline, minimal and localized $language', (
      tester,
    ) async {
      final cart = await _pump(tester, [
        _sku('rx', rx: true),
      ], language: language);
      final mark = tester.getRect(
        find.byKey(const ValueKey('home-rx-badge-rx')),
      );
      expect(find.text('Rx'), findsNothing);
      final indicatorIcon = find.descendant(
        of: find.byKey(const ValueKey('home-rx-badge-rx')),
        matching: find.byIcon(Icons.description_outlined),
      );
      expect(indicatorIcon, findsOneWidget);
      expect(tester.widget<Icon>(indicatorIcon).color, V2.action);
      expect(mark.size, const Size(17, 17));
      expect(
        mark.overlaps(
          tester.getRect(find.byKey(const ValueKey('card-image-stage-rx'))),
        ),
        isFalse,
      );
      expect(
        mark.overlaps(
          tester.getRect(find.byKey(const ValueKey('favorite-rx'))),
        ),
        isFalse,
      );
      expect(
        find.byTooltip(
          language == 'en' ? 'Prescription required' : 'نیاز به نسخه',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('product-card-open-rx')));
      await tester.pumpAndSettle();
      expect(find.text('detail rx'), findsOneWidget);
      expect(cart.added, isEmpty);
    });
    for (final offer in [
      (regular: '60.00', selling: '54.00', percent: 10),
      (regular: '80.00', selling: '68.00', percent: 15),
      (regular: '140.00', selling: '112.00', percent: 20),
    ]) {
      testWidgets(
        'ordinary ${offer.selling} discount and selling price share footer $language',
        (tester) async {
          await _pump(tester, [
            _offer(
              'inline',
              percent: offer.percent,
              regular: offer.regular,
              selling: offer.selling,
            ),
          ], language: language);
          final old = tester.getRect(
                find.byKey(const ValueKey('card-previous-price-inline')),
              ),
              selling = tester.getRect(_price(offer.selling, language));
          final pill = tester.getRect(
            find.byKey(const ValueKey('card-discount-inline')),
          );
          final footer = tester.getRect(
            find.byKey(const ValueKey('card-footer-inline')),
          );
          final action = tester.getRect(
            find.byKey(const ValueKey('home-add-inline')),
          );
          expect(action.size, const Size(44, 44));
          expect(old.center.dy, closeTo(pill.center.dy, .1));
          if (language == 'en') {
            expect(pill.left, greaterThanOrEqualTo(old.right));
          } else {
            expect(pill.right, lessThanOrEqualTo(old.left));
          }
          for (final rect in [old, pill, selling]) {
            expect(footer.contains(rect.center), isTrue);
            expect(rect.overlaps(action), isFalse);
          }
          expect(selling.overlaps(old), isFalse);
          expect(selling.overlaps(pill), isFalse);
          expect(tester.takeException(), isNull);
        },
      );
    }
    testWidgets(
      'catalogue metadata preserves the complete strength and pack $language',
      (tester) async {
        final medicine = _sku(
          'catalogue-metadata',
          strength: '156.25mg/5ml',
          pack: '1 bottle 100ml',
          form: 'Suspension',
        );
        await _pump(
          tester,
          [medicine],
          language: language,

          scale: 1.5,
          presentation: ProductCardPresentation.catalogue,
        );
        final metadataTooltip = find.descendant(
          of: _card(medicine.id),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Tooltip &&
                widget.message != null &&
                widget.message!.contains(
                  language == 'en' ? '156.25' : '۱۵۶.۲۵',
                ),
          ),
        );
        expect(metadataTooltip, findsOneWidget);
        final text = tester.widget<Text>(
          find.descendant(of: metadataTooltip, matching: find.byType(Text)),
        );
        expect(text.maxLines, isNull);
        expect(text.softWrap, isNot(false));
        expect(text.overflow, isNull);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'enlarged offer keeps natural price text without clipping $language',
      (tester) async {
        await _pump(
          tester,
          [
            _offer(
              'large-offer',
              percent: 20,
              regular: '140.00',
              selling: '112.00',
            ),
          ],
          language: language,
          scale: 2,
        );
        final current = _price('112.00', language),
            footer = tester.getRect(
              find.byKey(const ValueKey('card-footer-large-offer')),
            );
        expect(current, findsOneWidget);
        expect(
          tester.getRect(current).bottom,
          lessThanOrEqualTo(footer.bottom),
        );
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets('family selection stays readable at150percent $language', (
      tester,
    ) async {
      final family = Medicine.fromJson({
        ..._sku('parent').toJson(),
        'family_variants': [
          _sku('first').toJson(),
          _sku('second', strength: '10mg').toJson(),
        ],
      });
      await _pump(
        tester,
        [family, _sku('ordinary'), _offer('discounted')],
        language: language,
        scale: 1.5,
      );
      expect(
        find.text(language == 'en' ? 'Select a variant' : 'انتخاب گونه'),
        findsNothing,
      );
      expect(
        tester.getRect(find.byKey(const ValueKey('card-footer-first'))).bottom,
        lessThanOrEqualTo(tester.getRect(_card('parent')).bottom),
      );
      expect(tester.takeException(), isNull);
    });
    for (final scale in [1.0, 1.5, 2.0]) {
      testWidgets('whole long amount and AFN stay inline $language/$scale', (
        tester,
      ) async {
        final m = _offer(
          'long-price',
          percent: 15,
          regular: '12345678.80',
          selling: '10493826.98',
        );
        await _pump(tester, [m], language: language, scale: scale);
        final price = _price('10493826.98', language);
        expect(price, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(
          find.descendant(of: price, matching: find.byType(RichText)),
        );
        final text = formatV2Afn('10493826.98', language);
        expect(paragraph.text.toPlainText(), text);
        expect(paragraph.maxLines, 1);
        expect(paragraph.didExceedMaxLines, isFalse);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length),
          boxHeightStyle: ui.BoxHeightStyle.max,
        );
        for (final box in boxes.skip(1)) {
          expect(box.top, closeTo(boxes.first.top, .01));
        }
        final previous = tester.widget<Text>(
          find.byKey(const ValueKey('card-previous-price-long-price')),
        );
        expect(previous.overflow, isNot(TextOverflow.ellipsis));
        expect(previous.data, language == 'en' ? '12345678.80' : '۱۲۳۴۵۶۷۸٫۸۰');
        expect(previous.style!.decoration, TextDecoration.lineThrough);
        expect(previous.style!.decorationThickness, 1.6);
        expect(
          tester
              .getRect(find.byKey(const ValueKey('card-footer-long-price')))
              .bottom,
          lessThanOrEqualTo(tester.getRect(_card(m.id)).bottom),
        );
        expect(tester.takeException(), isNull);
      });
    }
    for (final percentage in [1, 5, 10, 15, 20, 99]) {
      testWidgets('percentage pill alignment $language/$percentage', (
        tester,
      ) async {
        final m = _offer(
          'pill',
          percent: percentage,
          regular: '100.00',
          selling: (100 - percentage).toStringAsFixed(2),
        );
        await _pump(tester, [m], language: language, scale: 1.5);
        final pillFinder = find.byKey(const ValueKey('card-discount-pill'));
        expect(pillFinder, findsOneWidget);
        final textFinder = find.descendant(
          of: pillFinder,
          matching: find.byType(Text),
        );
        final text = tester.widget<Text>(textFinder);
        expect(text.textDirection, TextDirection.ltr);
        expect(text.style!.color, Colors.white);
        final pill = tester.getRect(pillFinder),
            label = tester.getRect(textFinder);
        expect(label.center.dx, closeTo(pill.center.dx, .01));
        expect(label.center.dy, closeTo(pill.center.dy, .01));
        expect(label.top, greaterThanOrEqualTo(pill.top));
        expect(label.bottom, lessThanOrEqualTo(pill.bottom));
        expect(tester.takeException(), isNull);
      });
    }
    testWidgets(
      'all shelf rows remain in their original order after a rebuild $language',
      (tester) async {
        final redraw = ValueNotifier(0);
        addTearDown(redraw.dispose);
        final rows = List.generate(8, (i) => _sku('$i'));
        await _pump(tester, rows, language: language, redraw: redraw);
        final before = [
          for (final value in rows) tester.getRect(_card(value.id)),
        ];
        redraw.value++;
        await tester.pumpAndSettle();
        expect([
          for (final value in rows) tester.getRect(_card(value.id)),
        ], before);
        expect(before.last.top, greaterThan(before[3].top));
        expect(tester.takeException(), isNull);
      },
    );
    for (final count in [1, 2]) {
      testWidgets(
        'short $count-item shelf does not reserve a terminal card $language',
        (tester) async {
          await _pump(
            tester,
            List.generate(count, (i) => _sku('$i')),
            language: language,
          );
          expect(find.byKey(const ValueKey('home-see-all-test')), findsNothing);
          expect(find.byType(V2ProductCard), findsNWidgets(count));
          expect(tester.getSize(_card('0')).width, closeTo(114.90909, .01));
        },
      );
    }
    testWidgets('vertical rail drag scrolls Home $language', (tester) async {
      await _pump(
        tester,
        [_sku('a'), _sku('b'), _sku('c')],
        language: language,
        scrollableHome: true,
      );
      await tester.drag(find.byType(ListView), const Offset(0, -160));
      await tester.pumpAndSettle();
      final outer = find
              .descendant(
                of: find.byType(SingleChildScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
          inner = find.descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          );
      expect(
        tester.state<ScrollableState>(outer).position.pixels,
        greaterThan(80),
      );
      expect(tester.state<ScrollableState>(inner).position.pixels, 0);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'ordinary price omits discount row and unpriced stock stays truthful',
    (tester) async {
      await _pump(tester, [_sku('ordinary'), _sku('unpriced', price: null)]);
      expect(
        find.byKey(const ValueKey('card-discount-ordinary')),
        findsNothing,
      );
      expect(find.text('In stock'), findsNWidgets(2));
      expect(find.byIcon(Icons.check_circle), findsNothing);
      expect(find.text('Price unavailable'), findsOneWidget);
      final unavailable = tester.widget<Text>(find.text('Price unavailable'));
      expect(unavailable.style!.fontSize, 11.5);
      expect(unavailable.style!.color, V2.muted);
      expect(find.text(DariStrings.unavailable), findsNothing);
      expect(find.byTooltip('Add to cart'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'retained controls describe exact Add, variant selection and details truthfully',
    (tester) async {
      final exact = _sku('exact'),
          family = Medicine.fromJson({
            ..._sku('parent').toJson(),
            'family_variants': [_sku('one').toJson(), _sku('two').toJson()],
          });
      final cart = await _pump(tester, [
        exact,
        family,
        _sku('unpriced', price: null),
      ], presentation: ProductCardPresentation.catalogue);
      expect(find.byTooltip('Add to cart'), findsNWidgets(2));
      expect(find.byTooltip('Select a variant'), findsNothing);
      expect(find.byTooltip('View product details'), findsOneWidget);
      expect(find.byIcon(Icons.tune_rounded), findsNothing);
      expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('home-add-exact')));
      await tester.pumpAndSettle();
      expect(cart.added.single.id, exact.id);
      await tester.tap(find.byKey(const ValueKey('home-add-one')));
      await tester.pumpAndSettle();
      expect(cart.added.last.id, 'one');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'a stocked OTC sibling cannot enable sale of the unavailable Rx representative',
    (tester) async {
      final otc = _sku('otc', strength: '5mg', price: '45.00');
      final rx = _sku(
        'rx',
        rx: true,
        available: false,
        strength: '10mg',
        price: '80.00',
      );
      final family = Medicine.fromJson({
        ...rx.toJson(),
        'family_code': 'same-family',
        'family_variants': [otc.toJson(), rx.toJson()],
      });
      final cart = await _pump(tester, [
        family,
      ], presentation: ProductCardPresentation.catalogue);
      expect(find.text(DariStrings.unavailable), findsOneWidget);
      expect(find.text('In stock'), findsNothing);
      expect(_price('80.00', 'en'), findsOneWidget);
      expect(_price('45.00', 'en'), findsNothing);
      expect(find.byTooltip('Add to cart'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('home-add-rx')));
      await tester.pumpAndSettle();
      expect(find.text('detail rx'), findsOneWidget);
      expect(cart.added, isEmpty);
    },
  );
  testWidgets('retained Rx action never directly adds', (tester) async {
    final cart = await _pump(tester, [
      _sku('rx', rx: true),
    ], presentation: ProductCardPresentation.catalogue);
    expect(find.byTooltip('View prescription flow'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-add-rx')),
        matching: find.byIcon(Icons.description_outlined),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('home-add-rx')));
    await tester.pumpAndSettle();
    expect(find.text('detail rx'), findsOneWidget);
    expect(cart.added, isEmpty);
  });
  testWidgets(
    'all shopping surfaces use the same blue action and pressed state',
    (tester) async {
      final medicine = _sku('color');
      Color color() =>
          (tester
                      .widget<Container>(
                        find
                            .descendant(
                              of: find.byKey(
                                const ValueKey('home-action-surface-color'),
                              ),
                              matching: find.byType(Container),
                            )
                            .first,
                      )
                      .decoration!
                  as BoxDecoration)
              .color!;
      await _pump(tester, [
        medicine,
      ], presentation: ProductCardPresentation.catalogue);
      expect(color(), V2.action);
      final gesture = await tester.startGesture(
        tester.getCenter(
          find.byKey(const ValueKey('home-action-surface-color')),
        ),
      );
      await tester.pump();
      expect(color(), const Color(0xFF073EA5));
      await gesture.cancel();
      await tester.pumpAndSettle();
      await _pump(
        tester,
        [medicine],
        presentation: ProductCardPresentation.catalogue,
        accent: ProductCardActionAccent.brandTeal,
      );
      expect(color(), V2.action);
      expect(tester.takeException(), isNull);
    },
  );
}
