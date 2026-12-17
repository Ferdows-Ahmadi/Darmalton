import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Favorites extends FavoritesController {
  @override
  Future<Set<String>> build() async => {};
}

Medicine _medicine({bool rx = false, bool available = true}) =>
    Medicine.fromJson({
      'id': rx ? 'rx' : 'ordinary',
      'sku': rx ? 'TEST-RX' : 'TEST-OTC',
      'brand_name': 'Calcium, magnesium and vitamin D3 with zinc supplement',
      'brand_name_dari': 'مکمل کلسیم و مگنیزیم با ویتامین دی و زینک',
      'dosage_form': {'name': 'Tablet', 'name_dari': 'قرص'},
      'pack_size': '30 tablets',
      'price': '150.00',
      'available_quantity': available ? 10 : 0,
      'prescription_required': rx,
    });

void main() {
  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.6]) {
      for (final rx in [false, true]) {
        testWidgets(
          'card footer is readable and clear $language/$scale Rx:$rx',
          (tester) async {
            DariStrings.configure(language);
            addTearDown(() => DariStrings.configure('fa'));
            await tester.binding.setSurfaceSize(const Size(390, 900));
            addTearDown(() => tester.binding.setSurfaceSize(null));
            final medicine = _medicine(rx: rx);
            final router = GoRouter(
              routes: [
                GoRoute(
                  path: '/',
                  builder: (_, _) =>
                      Scaffold(body: V2ProductRail(items: [medicine])),
                ),
                GoRoute(
                  path: '/medicines/:id',
                  builder: (_, state) => Scaffold(
                    body: Text('detail ${state.pathParameters['id']}'),
                  ),
                ),
              ],
            );
            addTearDown(router.dispose);
            await tester.pumpWidget(
              ProviderScope(
                overrides: [favoritesProvider.overrideWith(_Favorites.new)],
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
            expect(tester.takeException(), isNull);
            final name = tester.widget<Text>(find.text(medicine.displayName));
            expect(name.style!.fontSize, 12);
            expect(name.maxLines, 2);
            final stage = tester.getRect(
              find.byKey(ValueKey('card-image-stage-${medicine.id}')),
            );
            final button = find.byKey(
              ValueKey('product-card-open-${medicine.id}'),
            );
            expect(
              find.byKey(ValueKey('home-add-${medicine.id}')),
              findsNothing,
            );
            expect(tester.getRect(button).contains(stage.center), isTrue);
            expect(
              tester.getTopLeft(find.text(medicine.displayName)).dy,
              greaterThanOrEqualTo(stage.bottom),
            );
            expect(
              tester.getSize(button).shortestSide,
              greaterThanOrEqualTo(44),
            );
            expect(
              find.text(homeVariantMetadata(medicine, language)),
              findsOneWidget,
            );
            if (rx) {
              expect(
                find.byKey(ValueKey('home-rx-badge-${medicine.id}')),
                findsOneWidget,
              );
              await tester.tap(button);
              await tester.pumpAndSettle();
              expect(find.text('detail rx'), findsOneWidget);
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  testWidgets('compact English home badge uses a short order status', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final medicine = _medicine(available: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [favoritesProvider.overrideWith(_Favorites.new)],
        child: MaterialApp(
          theme: buildV2Theme(),
          home: Scaffold(
            body: SizedBox(
              width: 94,
              child: V2ProductCard(
                medicine: medicine,
                stitchHome: StitchHomeCard.shelf,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('Can’t order');
    expect(label, findsOneWidget);
    expect(find.text(DariStrings.unavailable), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home preserves unavailable state without a direct cart action', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    final medicine = _medicine(available: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [favoritesProvider.overrideWith(_Favorites.new)],
        child: MaterialApp(
          theme: buildV2Theme(),
          home: Scaffold(body: V2ProductRail(items: [medicine])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(DariStrings.unavailable), findsOneWidget);
    expect(find.byIcon(Icons.add_shopping_cart_outlined), findsNothing);
    expect(find.byIcon(Icons.info_outline), findsNothing);
    expect(find.byKey(const ValueKey('home-add-ordinary')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final placement in [null, ...StitchHomeCard.values]) {
    testWidgets('short pharmacy label and full card navigation on $placement', (
      tester,
    ) async {
      DariStrings.configure('fa');
      final medicine = Medicine.fromJson({
        ..._medicine(available: false).toJson(),
        'pharmacy_in_stock': true,
      });
      Medicine? opened;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [favoritesProvider.overrideWith(_Favorites.new)],
          child: MaterialApp(
            theme: buildV2Theme(),
            locale: const Locale('fa'),
            supportedLocales: const [Locale('fa')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: Scaffold(
              body: SizedBox(
                width: 105,
                child: V2ProductCard(
                  medicine: medicine,
                  stitchHome: placement,
                  onOpen: (item) => opened = item,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final badge = find.text('موجود');
      expect(badge, findsOneWidget);
      expect(tester.widget<Text>(badge).style!.fontSize, 9);
      expect(find.byIcon(Icons.info_outline), findsNothing);
      expect(find.byKey(const ValueKey('home-add-ordinary')), findsNothing);
      final rect = tester.getRect(
        find.byKey(const ValueKey('card-image-stage-ordinary')),
      );
      await tester.tapAt(rect.bottomLeft + const Offset(18, -18));
      await tester.pump();
      expect(opened?.id, medicine.id);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('discounted catalogue card adapts to enlarged text', (
    tester,
  ) async {
    DariStrings.configure('en');
    addTearDown(() => DariStrings.configure('fa'));
    await tester.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final at = DateTime.now().toUtc();
    final m = Medicine.fromJson({
      ..._medicine().toJson(),
      'price': '120.00',
      'pricing': {
        'sku_id': 'ordinary',
        'sku': 'TEST-OTC',
        'regular_price': '150.00',
        'selling_price': '120.00',
        'currency_code': 'AFN',
        'decimal_places': 2,
        'eligible': true,
        'discount_percent': 20,
        'promotion_id': 'test',
        'pricing_version': 'test-v1',
        'server_time': at.toIso8601String(),
        'starts_at': at.subtract(const Duration(hours: 1)).toIso8601String(),
        'ends_at': at.add(const Duration(days: 7)).toIso8601String(),
        'quote_expires_at': at
            .add(const Duration(minutes: 5))
            .toIso8601String(),
      },
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [favoritesProvider.overrideWith(_Favorites.new)],
        child: MaterialApp(
          theme: buildV2Theme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(body: V2ProductRail(items: [m])),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final card = tester.getRect(find.byType(V2ProductCard));
    final footer = tester.getRect(
      find.byKey(const ValueKey('card-discount-ordinary')),
    );
    expect(footer.bottom, lessThanOrEqualTo(card.bottom));
    expect(
      find.byKey(const ValueKey('card-discount-ordinary')),
      findsOneWidget,
    );
  });
}
