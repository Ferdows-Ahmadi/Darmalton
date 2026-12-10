import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_card.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_system.dart';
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
            expect(name.style!.fontSize, 13.25);
            expect(name.maxLines, scale <= 1.25 ? 2 : null);
            expect(name.overflow, scale <= 1.25 ? TextOverflow.ellipsis : null);
            final metadata = homeVariantMetadata(medicine, language);
            final pack = tester.widget<Text>(find.text(metadata));
            expect(pack.style!.fontSize, 11.5);
            final nameBounds = tester.getRect(find.text(medicine.displayName));
            final packBounds = tester.getRect(find.text(metadata));
            expect(packBounds.top - nameBounds.bottom, greaterThanOrEqualTo(3.9));
            final image = tester.getRect(
              find.byKey(ValueKey('card-image-stage-${medicine.id}')),
            );
            final footer = tester.getRect(
              find.byKey(ValueKey('card-footer-${medicine.id}')),
            );
            final action = tester.getRect(
              find.byKey(ValueKey('home-add-${medicine.id}')),
            );
            expect(action.width, closeTo(44, .01));
            expect(action.height, closeTo(44, .01));
            expect(action.overlaps(image), isFalse);
            expect(footer.top, greaterThan(packBounds.bottom));
            expect(footer.contains(action.center), isTrue);
            expect(
              find.text(DariStrings.t('موجود در انبار', 'In stock')),
              findsOneWidget,
            );
            expect(find.byIcon(Icons.check_circle), findsNothing);
            if (rx) {
              expect(find.byType(V2PrescriptionBadge), findsNothing);
              expect(find.text('Rx'), findsNothing);
              expect(
                find.descendant(
                  of: find.byKey(ValueKey('home-rx-badge-${medicine.id}')),
                  matching: find.byIcon(Icons.description_outlined),
                ),
                findsOneWidget,
              );
              expect(
                find.descendant(
                  of: find.byKey(ValueKey('home-add-${medicine.id}')),
                  matching: find.byIcon(Icons.description_outlined),
                ),
                findsOneWidget,
              );
              await tester.tap(find.byKey(ValueKey('home-add-${medicine.id}')));
              await tester.pumpAndSettle();
              expect(find.text('detail rx'), findsOneWidget);
            } else {
              expect(find.byType(V2PrescriptionBadge), findsNothing);
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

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
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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
      find.byKey(const ValueKey('card-footer-ordinary')),
    );
    expect(footer.bottom, lessThanOrEqualTo(card.bottom));
    expect(
      find.byKey(const ValueKey('card-discount-ordinary')),
      findsOneWidget,
    );
  });
}
