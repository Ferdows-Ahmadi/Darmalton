import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/home_feed.dart';
import 'package:darmalton_pharmacy/src/features/home/home_screen.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class Guest extends AuthController {
  @override
  Future<User?> build() async => null;
}

class EmptyCart extends CartController {
  @override
  Future<Cart> build() async =>
      const Cart(id: 'guest', items: [], subtotal: '0');
}

class Settings extends AppSettingsController {
  @override
  Future<AppSettings> build() async => const AppSettings(languageCode: 'en');
}

class Feed extends HomeFeedController {
  Feed(this.result);
  final HomeFeedState result;
  @override
  Future<HomeFeedState> build() async => result;
}

void main() {
  for (final cached in [false, true]) {
    testWidgets(
      'whole Home with ${cached ? 'cached' : 'empty'} data stays honest and renderable',
      (tester) async {
        DariStrings.configure('en');
        addTearDown(() => DariStrings.configure('fa'));
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final state = HomeFeedState(
          items: cached
              ? [
                  Medicine.fromJson({
                    'id': 'cached',
                    'brand_name': 'Cached medicine',
                  }),
                ]
              : [],
          cached: cached,
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authProvider.overrideWith(Guest.new),
              cartProvider.overrideWith(EmptyCart.new),
              appSettingsProvider.overrideWith(Settings.new),
              homeFeedProvider.overrideWith(() => Feed(state)),
              homeRecentProductsProvider.overrideWith((ref) async => []),
              homeCollectionsProvider.overrideWith((ref) async => []),
              categoriesProvider.overrideWith((ref) => Stream.value([])),
              manufacturersProvider.overrideWith((ref) async => []),
              promotionalBannersProvider.overrideWith(
                (ref) => Stream.value([]),
              ),
              healthArticlesProvider.overrideWith((ref) => Stream.value([])),
              medicinesProvider.overrideWith((ref, query) => Stream.value([])),
            ],
            child: MaterialApp(
              theme: buildV2Theme(),
              home: const V2HomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (cached) {
          expect(find.text('Refresh live price and stock'), findsOneWidget);
          expect(find.byTooltip('Add to cart'), findsNothing);
        } else {
          expect(find.text('No products to show yet.'), findsOneWidget);
        }
      },
    );
  }
}
