import 'dart:async';

import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/pricing_session.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/medicine_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/motion.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_detail_components.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'v2_listing_test.dart' as listing;
import 'v2_product_detail_test.dart' as detail;

/// Focused regression/characterization tests for the actual production route.
/// Keep the real provider's watched dependency semantics; gate only the I/O.
class _ControlledDetail {
  ProductDetailData data = ProductDetailData(detail.family(), live: true);
  Completer<ProductDetailData>? request;
  int requests = 0;

  Widget page() => ProviderScope(
    overrides: [
      productDetailProvider('a').overrideWith((ref) {
        ref.watch(pricingRevisionProvider);
        requests++;
        return request?.future ?? Future.value(data);
      }),
      productRelatedProvider.overrideWith((_, _) async => []),
      appSettingsProvider.overrideWith(() => listing.Settings('en')),
      cartProvider.overrideWith(detail.CartSpy.new),
      localCacheProvider.overrideWithValue(detail.Cache()),
    ],
    child: MaterialApp(
      theme: buildV2Theme(),
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          padding: const EdgeInsets.only(top: 30, bottom: 20),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: const MedicineDetailScreen(id: 'a'),
    ),
  );
}

Future<ProviderContainer> _selectSecondSkuAndTwoUnits(
  WidgetTester tester,
  _ControlledDetail controlled,
) async {
  await tester.pumpWidget(controlled.page());
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const ValueKey('variant-b')));
  await tester.tap(find.byKey(const ValueKey('variant-b')));
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.byKey(const Key('quantity-plus')));
  await tester.tap(find.byKey(const Key('quantity-plus')));
  await tester.pumpAndSettle();
  expect(
    tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
    '100\u00a0AFN',
  );
  expect(
    tester.widget<V2QuantitySelector>(find.byType(V2QuantitySelector)).quantity,
    2,
  );
  return ProviderScope.containerOf(
    tester.element(find.byType(MedicineDetailScreen)),
    listen: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
    await font.load();
  });
  setUp(() => DariStrings.configure('en'));
  tearDown(() => DariStrings.configure('fa'));

  testWidgets(
    'withdrawn selected strength cannot silently become another SKU',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controlled = _ControlledDetail();
      final scope = await _selectSecondSkuAndTwoUnits(tester, controlled);
      controlled.data = ProductDetailData(
        Medicine.fromJson(detail.sku('a')),
        live: true,
      );
      scope.read(pricingRevisionProvider.notifier).refresh();
      await tester.pumpAndSettle();
      expect(find.text('Product not found'), findsOneWidget);
      expect(find.byKey(const Key('detail-purchase')), findsNothing);
      expect(
        (scope.read(cartProvider.notifier) as detail.CartSpy).added,
        isEmpty,
      );
    },
  );

  testWidgets(
    'P19 dependency reload retains content, exact SKU and quantity without duplicate Back',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controlled = _ControlledDetail();
      final container = await _selectSecondSkuAndTwoUnits(tester, controlled);
      controlled.request = Completer<ProductDetailData>();

      // Same event produced by quote expiry, lifecycle resume and branch change.
      container.read(pricingRevisionProvider.notifier).refresh();
      await tester.pump();
      expect(container.read(productDetailProvider('a')).isReloading, isTrue);
      expect(find.byKey(const Key('detail-name')), findsOneWidget);
      expect(find.byType(V2Shimmer), findsNothing);
      expect(find.byType(V2DetailBackButton), findsOneWidget);
      expect(
        tester
            .widget<V2QuantitySelector>(find.byType(V2QuantitySelector))
            .quantity,
        2,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
        '100\u00a0AFN',
      );

      controlled.request!.complete(controlled.data);
      await tester.pumpAndSettle();
      expect(controlled.requests, 2);
      // The existing body survives revalidation and keeps deliberate SKU b/2.
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
        '100\u00a0AFN',
      );
      expect(
        tester
            .widget<V2QuantitySelector>(find.byType(V2QuantitySelector))
            .quantity,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P19 explicit invalidation retains content because skipLoadingOnRefresh is true',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controlled = _ControlledDetail();
      final container = await _selectSecondSkuAndTwoUnits(tester, controlled);
      controlled.request = Completer<ProductDetailData>();
      container.invalidate(productDetailProvider('a'));
      await tester.pump();
      expect(container.read(productDetailProvider('a')).isRefreshing, isTrue);
      expect(find.byKey(const Key('detail-name')), findsOneWidget);
      expect(find.byType(V2Shimmer), findsNothing);
      expect(
        tester
            .widget<V2QuantitySelector>(find.byType(V2QuantitySelector))
            .quantity,
        2,
      );
      controlled.request!.complete(controlled.data);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-price'))).data,
        '100\u00a0AFN',
      );
      expect(
        tester
            .widget<V2QuantitySelector>(find.byType(V2QuantitySelector))
            .quantity,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'P04 scrolling preserves the header and clips product text at its viewport',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controlled = _ControlledDetail();
      // A real description can extend this route beyond the first viewport.
      // This test-only text controls scroll geometry, not catalogue contents.
      controlled.data = ProductDetailData(
        Medicine.fromJson({
          ...detail.family().toJson(),
          'family_variants': [
            for (final medicine in detail.family().variants)
              {
                ...medicine.toJson(),
                'description': List.filled(
                  25,
                  'Catalogue description text used only for scroll geometry.',
                ).join(' '),
              },
          ],
        }),
        live: true,
      );
      await tester.pumpWidget(controlled.page());
      await tester.pumpAndSettle();
      final list = find.byKey(const PageStorageKey('detail-a'));
      final description = find.byKey(const PageStorageKey('detail-info-a'));
      await tester.scrollUntilVisible(
        description,
        180,
        scrollable: find
            .descendant(of: list, matching: find.byType(Scrollable))
            .first,
      );
      await tester.ensureVisible(description);
      await tester.tap(description);
      await tester.pumpAndSettle();
      final identity = find.byKey(const Key('detail-name'));
      final scrollable = find
          .descendant(of: list, matching: find.byType(Scrollable))
          .first;
      final position = tester.state<ScrollableState>(scrollable).position;
      position.jumpTo(0);
      await tester.pumpAndSettle();
      final initialTop = tester.getTopLeft(identity).dy;
      final viewportTop = tester.getTopLeft(list).dy;
      expect(viewportTop, greaterThan(30));
      expect(tester.widget<ListView>(list).clipBehavior, Clip.hardEdge);
      position.jumpTo(initialTop - viewportTop - 8);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(identity).dy, closeTo(viewportTop + 8, .1));
      position.jumpTo(initialTop - viewportTop + 8);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(identity).dy, lessThan(viewportTop));
      expect(tester.getTopLeft(list).dy, viewportTop);
      expect(tester.takeException(), isNull);
    },
  );
}
