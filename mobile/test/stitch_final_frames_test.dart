import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/addresses/address_editor_screen.dart';
import 'package:darmalton_pharmacy/src/features/addresses/addresses_screen.dart';
import 'package:darmalton_pharmacy/src/features/auth/splash_screen.dart';
import 'package:darmalton_pharmacy/src/features/cart/cart_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/favorites_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/listing_controller.dart';
import 'package:darmalton_pharmacy/src/features/catalog/medicine_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:darmalton_pharmacy/src/features/catalog/search_results_screen.dart';
import 'package:darmalton_pharmacy/src/features/checkout/checkout_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_offers.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/features/notifications/notifications_screen.dart';
import 'package:darmalton_pharmacy/src/features/notifications/push_runtime.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_confirmation_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_detail_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_provider.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_history_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_receipt_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_returns_screen.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_refresh.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_screen.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_picker.dart';
import 'package:darmalton_pharmacy/src/features/profile/account_data.dart';
import 'package:darmalton_pharmacy/src/features/profile/profile_edit_screen.dart';
import 'package:darmalton_pharmacy/src/features/profile/profile_screen.dart';
import 'package:darmalton_pharmacy/src/features/settings/account_settings_screen.dart';
import 'package:darmalton_pharmacy/src/features/support/support_center.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
// The in-memory file implements the cache manager's file interface for tests.
// ignore: depend_on_referenced_packages
import 'package:file/memory.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import 'fixtures/stitch/review_data.dart';
import 'prescription_camera_test.dart' show FakePicker;
import 'v2_account_test.dart' show Auth, profile;
import 'v2_addresses_test.dart' show MemoryCache;
import 'v2_checkout_test.dart' show ReviewCart;
import 'v2_home_screen_test.dart' show Feed;
import 'v2_listing_test.dart' show Pages;

const output = String.fromEnvironment('FINAL_STITCH_OUTPUT');
const viewport = Size(390, 884);
const boundaryKey = ValueKey('final-stitch-frame');

class _StitchCache extends MemoryCache {
  @override
  Future<List<String>> readRecentlyViewedIds() async => [];

  @override
  Future<void> writeRecentlyViewedIds(List<String> ids) async {}

  @override
  Future<List<String>> readRecentSearches() async => [
    'ویتامین D3',
    'پاراستامول',
    'امگا ۳',
    'دستگاه فشار',
  ];

  @override
  Future<void> writeRecentSearches(List<String> searches) async {}
}

class _FixturePhotos implements BaseCacheManager, ImageCacheManager {
  _FixturePhotos() {
    for (final source in Directory(
      'test/fixtures/stitch/photos',
    ).listSync().whereType<File>()) {
      final name = source.uri.pathSegments.last;
      fs.file('/$name').writeAsBytesSync(source.readAsBytesSync());
    }
  }

  final fs = MemoryFileSystem();

  @override
  Stream<FileResponse> getImageFile(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
    int? maxHeight,
    int? maxWidth,
  }) => getFileStream(
    url,
    key: key,
    headers: headers,
    withProgress: withProgress,
  );

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) {
    final uri = Uri.parse(url);
    if (uri.host != 'stitch-fixture.invalid') {
      throw StateError('Non-fixture media blocked');
    }
    final file = fs.file('/${uri.pathSegments.last}');
    if (!file.existsSync()) throw StateError('Missing fixture image $url');
    return Stream.value(
      FileInfo(file, FileSource.Cache, DateTime.utc(2040), url),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async =>
      const AppSettings(languageCode: 'fa', reduceMotion: true);
}

class _UnresolvedAuth extends AuthController {
  @override
  Future<User?> build() => Completer<User?>().future;
}

class _Case {
  const _Case(
    this.page, {
    this.afterLayout,
    this.empty = false,
    this.offline = false,
    this.loading = false,
    this.initialLocation = '/',
  });
  final Widget page;
  final Future<void> Function(WidgetTester)? afterLayout;
  final bool empty, offline, loading;
  final String initialLocation;
}

Future<void> _openMedical(WidgetTester tester) async {
  final tile = find.byKey(const Key('profile-medical'));
  await tester.ensureVisible(tile);
  await tester.tap(tile);
}

Future<void> _openProductDetails(WidgetTester tester) async {
  final title = find.text('توضیحات محصول').first;
  expect(title, findsOneWidget);
  await tester.ensureVisible(title);
  await tester.tap(title);
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final element = find.byKey(key);
  expect(element, findsOneWidget);
  await tester.ensureVisible(element);
  await tester.tap(element);
}

Future<ui.Image> _snapshot(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  return (await tester.runAsync(boundary.toImage))!;
}

Future<void> _save(WidgetTester tester, String name, ui.Image frame) async {
  await tester.runAsync(() async {
    final bytes = (await frame.toByteData(format: ui.ImageByteFormat.png))!;
    await File('$output/$name.png').writeAsBytes(bytes.buffer.asUint8List());
  });
}

ScrollableState? _primaryScroll(WidgetTester tester) {
  final visible = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where((s) {
        final position = s.position;
        if (!position.hasContentDimensions ||
            !position.hasPixels ||
            position.maxScrollExtent < 1 ||
            !position.maxScrollExtent.isFinite) {
          return false;
        }
        final direction = s.widget.axisDirection;
        final box = s.context.findRenderObject();
        return direction == AxisDirection.down &&
            box is RenderBox &&
            box.hasSize &&
            box.size.width >= 280 &&
            box.size.height >= 250;
      })
      .toList();
  if (visible.isEmpty) return null;
  visible.sort(
    (a, b) =>
        b.position.viewportDimension.compareTo(a.position.viewportDimension),
  );
  return visible.first;
}

Future<void> _record(
  WidgetTester tester,
  String name, {
  required bool loading,
}) async {
  Future<void> settle() async {
    if (loading) {
      await tester.pump(const Duration(milliseconds: 120));
    } else {
      // Paint image decode completions before screenshotting the viewport.
      for (var i = 0; i < 3; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 70)),
        );
        await tester.pump(const Duration(milliseconds: 120));
      }
    }
    expect(tester.takeException(), isNull, reason: name);
  }

  await settle();
  expect(find.textContaining('GoException:'), findsNothing, reason: name);
  if (name == 'v3_splash') {
    expect(find.byType(SplashScreen), findsOneWidget);
    final branding = tester.widgetList<RawImage>(find.byType(RawImage));
    expect(branding.length, 2);
    expect(branding.every((image) => image.image != null), isTrue);
  }
  final scrolling = _primaryScroll(tester);
  final position = scrolling?.position;
  position?.jumpTo(0);
  if (name != 'v3_splash') await settle();
  final first = await _snapshot(tester);
  await _save(tester, name, first);
  final chunks = <(ui.Image, int)>[];
  var scrollArea = 0;
  if (scrolling case final s?) {
    final box = s.context.findRenderObject()! as RenderBox;
    final top = box
        .localToGlobal(Offset.zero)
        .dy
        .round()
        .clamp(0, first.height);
    final bottom = (top + box.size.height.round()).clamp(top, first.height);
    final limit = (bottom - top - 10).clamp(1, first.height);
    final p = s.position;
    while ((p.maxScrollExtent - p.pixels).round() > 0) {
      expect(
        chunks.length,
        lessThan(16),
        reason: 'scroll did not settle in $name',
      );
      final previous = p.pixels.round();
      p.jumpTo(math.min(p.maxScrollExtent, p.pixels + limit));
      await settle();
      final shift = p.pixels.round() - previous;
      if (shift <= 0) break;
      chunks.add((await _snapshot(tester), shift));
      scrollArea += shift;
    }
    if (chunks.isNotEmpty) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint();
      canvas.drawImageRect(
        first,
        Rect.fromLTWH(0, 0, viewport.width, bottom.toDouble()),
        Rect.fromLTWH(0, 0, viewport.width, bottom.toDouble()),
        paint,
      );
      var y = bottom.toDouble();
      for (final (frame, shift) in chunks) {
        canvas.drawImageRect(
          frame,
          Rect.fromLTWH(
            0,
            (bottom - shift).toDouble(),
            viewport.width,
            shift.toDouble(),
          ),
          Rect.fromLTWH(0, y, viewport.width, shift.toDouble()),
          paint,
        );
        y += shift;
      }
      final footer = first.height - bottom;
      if (footer > 0) {
        canvas.drawImageRect(
          chunks.last.$1,
          Rect.fromLTWH(
            0,
            bottom.toDouble(),
            viewport.width,
            footer.toDouble(),
          ),
          Rect.fromLTWH(0, y, viewport.width, footer.toDouble()),
          paint,
        );
      }
      final picture = recorder.endRecording();
      final full = (await tester.runAsync(
        () => picture.toImage(first.width, first.height + scrollArea),
      ))!;
      await _save(tester, '$name-full', full);
      full.dispose();
      picture.dispose();
    }
  }
  await tester.runAsync(
    () => File('$output/$name.json').writeAsString(
      jsonEncode({
        'viewport': [390, 884],
        'scrollPixels': scrollArea,
        'segments': chunks.length + 1,
      }),
    ),
  );
  for (final (frame, _) in chunks) {
    frame.dispose();
  }
  first.dispose();
}

void main() {
  if (output.isEmpty) return;
  TestWidgetsFlutterBinding.ensureInitialized();
  // A new synthetic customer has no uncertain checkout attempt. A missing
  // plugin would instead trigger the real encrypted-receipt recovery error.
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUpAll(() async {
    Directory(output).createSync(recursive: true);
    final fonts = FontLoader('Vazirmatn');
    for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
      fonts.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await fonts.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    await (FontLoader(
      'StitchSymbols',
    )..addFont(rootBundle.load('assets/fonts/StitchSymbols.ttf'))).load();
    CachedNetworkImageProvider.defaultCacheManager = _FixturePhotos();
  });

  final receipt = Order.fromJson(
    reviewOrder('84920', 'PENDING', confirmation: true),
  );
  final returned = Order.fromJson(reviewOrder('84102', 'CANCELLED'));
  const privacyNotice =
      'عکس پروفایل و معلومات صحی اختیاری از راه حساب شما در دسترس است.\n\nنسخه‌های ارسالی فقط برای مالک و کارکنان مجاز قابل دسترس است.';
  final catalog = const SearchResultsScreen(directory: true);
  const search = SearchResultsScreen(initialQuery: 'ویتامین');
  final cases = <String, _Case>{
    'v3_homepage_final': const _Case(V2HomeScreen()),
    'v3_catalog_final': _Case(catalog),
    'v3_product_details_final': const _Case(
      MedicineDetailScreen(id: 'paracetamol'),
    ),
    'v3_search_filters_sorting': const _Case(search),
    'v3_favorites_final': const _Case(FavoritesScreen()),
    'v3_cart_final': const _Case(CartScreen()),
    'v3_checkout_final': _Case(
      const CheckoutScreen(),
      afterLayout: (tester) async {
        final express = find.byKey(const ValueKey('checkout-method-express'));
        if (express.evaluate().isNotEmpty) await tester.tap(express);
      },
    ),
    'states-checkout-expanded': _Case(
      const CheckoutScreen(),
      afterLayout: (tester) =>
          _tapKey(tester, const Key('checkout-expand-items')),
    ),
    'v3_order_confirmation': _Case(OrderConfirmationScreen(order: receipt)),
    'v3_detailed_receipt': _Case(OrderReceiptScreen(id: receipt.id)),
    'v3_orders_final': const _Case(OrderHistoryScreen()),
    'v3_order_tracking': _Case(OrderDetailScreen(id: reviewOrders.first.id)),
    'v3_order_cancellation_refund_media_viewer': _Case(
      OrderReturnsScreen(id: returned.id),
    ),
    'states-order-product-zoom': _Case(
      OrderReturnsScreen(id: returned.id),
      afterLayout: (tester) async => tester.tap(find.text('بزرگ‌نمایی')),
    ),
    'states-order-prescription-attachment': _Case(
      OrderReturnsScreen(id: returned.id),
      afterLayout: (tester) async => tester.tap(find.text('پیوست نسخه')),
    ),
    'v3_prescription_final': const _Case(PrescriptionScreen()),
    'v3_prescription_history_details': const _Case(
      PrescriptionScreen(recordId: '20419'),
    ),
    'v3_delivery_addresses_final': const _Case(AddressesScreen()),
    'v3_add_edit_address_coverage': _Case(
      AddressEditorScreen(address: reviewAddresses.first),
    ),
    'v3_account_final': const _Case(ProfileScreen()),
    'v3_edit_profile_final': const _Case(ProfileEditScreen()),
    'v3_edit_profile_medical_expanded': const _Case(
      ProfileEditScreen(),
      afterLayout: _openMedical,
    ),
    'v3_account_security_email_password_deletion': const _Case(
      SecuritySettingsScreen(),
    ),
    'v3_notifications_details': const _Case(NotificationsScreen()),
    'v3_customer_support_final': const _Case(SupportCenter()),
    'v3_support_chat': const _Case(
      SupportChat(
        owner: 'customer',
        topic: 'prescription',
        thread: 'consultation',
      ),
    ),
    'v3_privacy_policy_support_history': const _Case(
      SupportHistoryScreen(
        privacyNotice: privacyNotice,
        showPrivacyFirst: false,
      ),
    ),
    'v3_empty_loading_system_states': const _Case(CartScreen(), empty: true),
    'v3_splash': const _Case(SplashScreen(), initialLocation: '/splash'),
    'states-empty-favorites': const _Case(FavoritesScreen(), empty: true),
    'states-empty-orders': const _Case(OrderHistoryScreen(), empty: true),
    'states-empty-prescriptions': const _Case(
      PrescriptionScreen(),
      empty: true,
    ),
    'states-empty-notifications': const _Case(
      NotificationsScreen(),
      empty: true,
    ),
    'states-prescription-camera-denied': _Case(
      const PrescriptionScreen(),
      afterLayout: (tester) async =>
          _tapKey(tester, const Key('prescription-direct-camera')),
    ),
    'states-search-loading': const _Case(search, loading: true),
    'states-search-offline': const _Case(search, offline: true),
    'states-search-empty': const _Case(
      SearchResultsScreen(initialQuery: 'کالای یافت‌نشده'),
      empty: true,
    ),
    'states-search-filter-sheet': _Case(
      search,
      afterLayout: (t) => _tapKey(t, const Key('listing-filter')),
    ),
    'states-search-sort-sheet': _Case(
      search,
      afterLayout: (t) => _tapKey(t, const Key('listing-sort')),
    ),
    'states-product-information-expanded': const _Case(
      MedicineDetailScreen(id: 'paracetamol'),
      afterLayout: _openProductDetails,
    ),
    'states-address-new': const _Case(AddressEditorScreen()),
    'states-privacy-tab': const _Case(
      SupportHistoryScreen(
        privacyNotice: privacyNotice,
        showPrivacyFirst: true,
      ),
    ),
  };

  for (final item in cases.entries) {
    testWidgets('record ${item.key}', (tester) async {
      final scenario = item.value;
      await tester.binding.setSurfaceSize(viewport);
      tester.view.devicePixelRatio = 1;
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(tester.view.resetDevicePixelRatio);
      DariStrings.configure('fa');
      final router = GoRouter(
        initialLocation: scenario.initialLocation,
        routes: [
          GoRoute(
            path: scenario.initialLocation,
            builder: (_, _) => scenario.page,
          ),
          if (scenario.initialLocation != '/')
            GoRoute(path: '/', builder: (_, _) => const SizedBox()),
        ],
      );
      final orders = [receipt, returned, ...reviewOrders];
      List<Medicine> selectFeed() => [
        for (final index in [1, 2, 3, 9, 5, 0, 4, 10, 7, 6, 8, 11, 14, 12])
          stitchPack(index),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authProvider.overrideWith(
              () => item.key == 'v3_splash'
                  ? _UnresolvedAuth()
                  : Auth(
                      User.fromJson({
                        ...profile(first: 'احمد', last: 'فرهاد'),
                        'email': 'ahmad.farhad@example.af',
                        'preferred_language': 'fa',
                      }),
                    ),
            ),
            localCacheProvider.overrideWithValue(_StitchCache()),
            appSettingsProvider.overrideWith(_Settings.new),
            apiClientProvider.overrideWithValue(
              StitchApi(empty: scenario.empty),
            ),
            prescriptionPickerProvider.overrideWithValue(
              FakePicker()
                ..error = PlatformException(code: 'camera_access_denied'),
            ),
            favoritesProvider.overrideWith(
              () => StitchFavorites(
                scenario.empty
                    ? {}
                    : switch (item.key) {
                        'v3_favorites_final' =>
                          stitchFavorites.map((p) => p.id).toSet(),
                        'v3_cart_final' => {stitchPack(2).id},
                        _ => <String>{},
                      },
              ),
            ),
            favoriteProductsProvider.overrideWith(
              (_) async =>
                  FavoriteProducts(scenario.empty ? [] : stitchFavorites, true),
            ),
            cartProvider.overrideWith(
              () => ReviewCart(stitchCart(empty: scenario.empty)),
            ),
            addressesProvider.overrideWith(
              (_) => Stream.value(reviewAddresses),
            ),
            selectedAddressIdProvider.overrideWith((_) async => 'home'),
            ordersProvider.overrideWith(
              (_) async => scenario.empty ? [] : reviewOrders,
            ),
            orderHistoryProvider.overrideWith(
              (_) async => scenario.empty ? [] : reviewOrders,
            ),
            trackingOrderProvider.overrideWith(
              (_, id) async => orders.firstWhere((order) => order.id == id),
            ),
            orderProvider.overrideWith(
              (_, id) async => orders.firstWhere((order) => order.id == id),
            ),
            orderReturnsProvider.overrideWith(
              (_, id) async => id == returned.id
                  ? [
                      {
                        'order_id': id,
                        'return_number': '#DRM-84102',
                        'status': 'COMPLETED',
                        'refund_status': 'COMPLETED',
                        'approved_refund_amount': '280.00',
                        'reason': 'تغییر زمان تحویل',
                        'items': <Map<String, dynamic>>[],
                      },
                    ]
                  : [],
            ),
            prescriptionsProvider.overrideWith(
              (_) async => scenario.empty
                  ? []
                  : reviewPrescriptions.map(Prescription.fromJson).toList(),
            ),
            accountVersionProvider.overrideWith((_) async => '1.0.0'),
            pushStatusProvider.overrideWith(
              (_) async => {
                'configured': true,
                'allowed': true,
                'channels': true,
              },
            ),
            listingRepositoryProvider.overrideWithValue(
              Pages((query, page) async {
                if (scenario.loading) return Completer<ListingPage>().future;
                if (scenario.offline) throw const ApiException('Offline');
                final products = scenario.empty
                    ? <Medicine>[]
                    : query.search.isEmpty
                    ? stitchProducts
                    : stitchSearch;
                if (query.search.isNotEmpty || products.length <= 12) {
                  return ListingPage(products, products.length, null);
                }
                return page == 1
                    ? ListingPage(
                        products.take(12).toList(),
                        products.length,
                        2,
                      )
                    : ListingPage(
                        products.skip(12).toList(),
                        products.length,
                        null,
                      );
              }),
            ),
            categoriesProvider.overrideWith((_) => Stream.value([])),
            manufacturersProvider.overrideWith((_) async => []),
            productDetailProvider.overrideWith(
              (_, _) async => ProductDetailData(stitchDetail(), live: true),
            ),
            productRelatedProvider.overrideWith(
              (_, _) async => [stitchPack(6), stitchPack(1), stitchPack(7)],
            ),
            homeFeedProvider.overrideWith(
              () => Feed(HomeFeedState(items: selectFeed())),
            ),
            homeRecentProductsProvider.overrideWith((_) async => []),
            homeOffersProvider.overrideWith((_) async => []),
            homeWellnessPreviewProvider.overrideWith(
              (_, _) async => [stitchPack(11), stitchPack(14), stitchPack(9)],
            ),
            promotionalBannersProvider.overrideWith((_) => Stream.value([])),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              if (item.key != 'v3_splash' &&
                  ref.watch(authProvider).isLoading) {
                return const SizedBox();
              }
              return MaterialApp.router(
                routerConfig: router,
                theme: buildV2Theme(),
                locale: const Locale('fa'),
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                supportedLocales: const [Locale('fa'), Locale('en')],
                debugShowCheckedModeBanner: false,
                builder: (_, child) =>
                    RepaintBoundary(key: boundaryKey, child: child!),
              );
            },
          ),
        ),
      );
      if (item.key == 'v3_splash') {
        // _record advances a further 360 ms for decoding. Stay inside the
        // real 650 ms slow-session fallback so we capture the splash itself.
        await tester.pump(const Duration(milliseconds: 20));
      } else {
        // Bounded pumping also covers intentionally persistent skeletons.
        for (var n = 0; n < 5; n++) {
          await tester.pump(const Duration(milliseconds: 120));
        }
        await scenario.afterLayout?.call(tester);
        await tester.pump(const Duration(milliseconds: 400));
      }
      await _record(tester, item.key, loading: scenario.loading);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      router.dispose();
    });
  }
}
