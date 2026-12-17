import 'dart:async';
import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:darmalton_pharmacy/src/core/pricing_session.dart';
import 'package:darmalton_pharmacy/src/features/home/home_sections.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row(
  String id, {
  String category = '',
  bool photo = true,
}) => {
  'id': id,
  'brand_name': id,
  'category': {'slug': category},
  'image_url': photo ? '/catalogue/$id.jpg' : '/medicine-fallback.svg',
};

Medicine product(String id, {String category = '', bool photo = true}) =>
    Medicine.fromJson(row(id, category: category, photo: photo));

class CategoryApi extends ApiClient {
  CategoryApi(this.fetch);
  final Map<String, dynamic> Function(String, int) fetch;
  final calls = <(String, int)>[];

  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(path, '/medicines/');
    expect(skipAuthorization, isTrue);
    expect(query!['family_listing'], isTrue);
    final category = query['category'] as String;
    final page = query['page'] as int;
    calls.add((category, page));
    return Response<T>(
      data: fetch(category, page) as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

class OffersApi extends ApiClient {
  OffersApi(this.responses);
  final Map<int, Map<String, dynamic>> responses;
  int calls = 0;
  @override
  Future<Response<T>> get<T>(
    String path, {
    Map<String, dynamic>? query,
    bool skipAuthorization = false,
  }) async {
    expect(path, '/medicines/');
    expect(skipAuthorization, isTrue);
    expect(query!['offers'], isTrue);
    expect(query['family_listing'], isTrue);
    expect(query['include_variants'], isFalse);
    calls++;
    return Response<T>(
      data: responses[query['page']] as T,
      requestOptions: RequestOptions(path: path),
    );
  }
}

Map<String, dynamic> offered(
  String id, {
  bool eligible = true,
  bool expired = false,
}) {
  final at = DateTime.now().toUtc();
  return {
    ...row(id),
    'sku': 'SKU-$id',
    'price': '90.00',
    'available_quantity': 10,
    'pricing': {
      'sku_id': id,
      'sku': 'SKU-$id',
      'regular_price': '100.00',
      'selling_price': '90.00',
      'currency_code': 'AFN',
      'decimal_places': 2,
      'eligible': eligible,
      'promotion_id': 'promotion-$id',
      'pricing_version': 'version-$id',
      'discount_percent': 10,
      'server_time': at.toIso8601String(),
      'starts_at': at.subtract(const Duration(hours: 1)).toIso8601String(),
      'ends_at': at.add(const Duration(days: 7)).toIso8601String(),
      'quote_expires_at': at
          .add(Duration(minutes: expired ? -1 : 5))
          .toIso8601String(),
    },
  };
}

Map<String, dynamic> page(List<Map<String, dynamic>> rows, {String? next}) => {
  'count': 50,
  'results': rows,
  'next': next,
};

void main() {
  test(
    'discovery joins parent and children by explicit relationships only',
    () {
      Medicine member(String id, String family) => Medicine.fromJson({
        ...row(id),
        'brand_name': 'The same displayed medicine name',
        'family_code': family,
        'sku': 'SKU-$id',
      });
      final first = member('first', 'family-a');
      final second = member('second', 'family-a');
      final unrelated = member('unrelated', 'family-b');
      final parent = Medicine.fromJson({
        ...first.toJson(),
        'family_variants': [first.toJson(), second.toJson()],
      });
      final grouped = homeFamilyPhotoProducts([
        second,
        parent,
        first,
        unrelated,
      ]);
      expect(grouped.map((m) => m.id), ['first', 'unrelated']);
      expect(grouped.first.variants.map((m) => m.id), ['first', 'second']);
      expect(grouped.first.variants.length, 2);
      expect(grouped.last.familyCode, 'family-b');
      final selection = HomeRailSelection(
        products: [
          for (var i = 0; i < homeRailProductLimit; i++) product('leading-$i'),
          parent,
          first,
          second,
          unrelated,
        ],
        collections: const [],
        recent: [second, first],
      );
      expect(selection.discovery.map((m) => m.id), ['first', 'unrelated']);
      expect(selection.discovery.first.variants.length, 2);
    },
  );

  test('explicit parent child IDs cover older rows missing family codes', () {
    final first = product('a');
    final second = product('b');
    final parent = Medicine.fromJson({
      ...first.toJson(),
      'family_variants': [first.toJson(), second.toJson()],
    });
    final rows = homeFamilyPhotoProducts([second, parent, first]);
    expect(rows.length, 1);
    expect(rows.single.id, 'a');
    expect(rows.single.variants.map((m) => m.id), ['a', 'b']);
  });

  test(
    'general shelves vary leading families without removing promoted SKUs',
    () {
      final offer = Medicine.fromJson({
        ...row('discounted', category: 'antibiotic'),
        'family_code': 'offered-family',
      });
      final parent = Medicine.fromJson({
        ...offer.toJson(),
        'family_variants': [
          offer.toJson(),
          {...row('strength-two'), 'family_code': 'offered-family'},
        ],
      });
      final rows = [
        parent,
        product('antibiotic-a', category: 'antibiotic'),
        product('antibiotic-b', category: 'antibiotic'),
        product('dietary', category: 'dietary-supplement'),
        product('pain', category: 'pain-relief'),
      ];
      final selection = HomeRailSelection(
        products: rows,
        collections: const [],
        promoted: [offer],
      );
      expect(selection.featured.take(3).map((m) => m.id), [
        'antibiotic-a',
        'dietary',
        'pain',
      ]);
      expect(selection.featured.last.familyCode, 'offered-family');
      expect(selection.featured.last.variants.first.id, 'discounted');
      final antibiotics = homeVaryLeadingProducts(
        rows.where((m) => m.categorySlug == 'antibiotic'),
        awayFrom: [offer, selection.featured.first],
      );
      expect(antibiotics.first.id, 'antibiotic-b');
      expect(antibiotics.map((m) => m.id).toSet(), {
        'discounted',
        'antibiotic-a',
        'antibiotic-b',
      });
    },
  );

  test('shelves cap genuine unique identities and retain append order', () {
    final catalogue = List.generate(28, (i) => product('product-$i'));
    final supplements = [
      for (var i = 0; i < 13; i++)
        product('supplement-$i', category: 'dietary-supplement'),
      product('supplement-0', category: 'dietary-supplement'),
      product('other-category', category: 'nutrition-and-dietary-supplements'),
      product('missing-photo', category: 'dietary-supplement', photo: false),
    ];
    final before = HomeRailSelection(
      products: [...catalogue.take(22), catalogue.first],
      collections: supplements,
    );
    final after = HomeRailSelection(
      products: catalogue,
      collections: supplements,
      recent: [catalogue.last, catalogue.first],
    );
    expect(
      before.featured.map((m) => m.id),
      List.generate(homeRailProductLimit, (i) => 'product-$i'),
    );
    expect(
      before.discovery.map((m) => m.id),
      List.generate(
        homeRailProductLimit,
        (i) => 'product-${i + homeRailProductLimit}',
      ),
    );
    expect(after.discovery.map((m) => m.id), before.discovery.map((m) => m.id));
    expect(before.supplements.length, homeRailProductLimit);
    expect(
      before.supplements.map((m) => m.id).toSet().length,
      homeRailProductLimit,
    );
    expect(
      before.supplements.every((m) => m.categorySlug == 'dietary-supplement'),
      isTrue,
    );
    expect(
      before.supplementListingLocation,
      '/search?category=dietary-supplement',
    );
    expect(before.supplements.any((m) => m.id == 'other-category'), isFalse);
  });

  test(
    'few eligible category products stay few and use their exact fallback listing',
    () {
      final selection = HomeRailSelection(
        products: [product('featured')],
        collections: [
          product('real', category: 'nutrition-and-dietary-supplements'),
          product('real', category: 'nutrition-and-dietary-supplements'),
          product('absent', category: 'dietary-supplement', photo: false),
        ],
      );
      expect(selection.featured.length, 1);
      expect(selection.supplements.map((m) => m.id), ['real']);
      expect(selection.discovery, isEmpty);
      expect(
        selection.supplementListingLocation,
        '/search?category=nutrition-and-dietary-supplements',
      );
    },
  );

  test(
    'category preview follows bounded local forward pages and filters exact membership',
    () async {
      final api = CategoryApi(
        (slug, number) => page([
          if (number == 1) row('missing', category: slug, photo: false),
          row('shared', category: slug),
          row('wrong-category-$number', category: 'antibiotic'),
          for (var i = 0; i < 5; i++) row('$number-$i', category: slug),
        ], next: 'https://untrusted.example/unsafe?page=${number + 1}'),
      );
      final products = await HomeCollectionRepository(
        api,
      ).category('dietary-supplement');
      expect(api.calls, [('dietary-supplement', 1), ('dietary-supplement', 2)]);
      expect(products.length, 10);
      expect(products.map((m) => m.id).toSet().length, 10);
      expect(
        products.every((m) => m.categorySlug == 'dietary-supplement'),
        isTrue,
      );
    },
  );

  test(
    'category continuation terminates repeated/backward pages and has a request cap',
    () async {
      final repeated = CategoryApi(
        (slug, number) =>
            page([row('real', category: slug)], next: '/medicines/?page=1'),
      );
      expect(
        (await HomeCollectionRepository(
          repeated,
        ).category('dietary-supplement')).length,
        1,
      );
      expect(repeated.calls.length, 1);
      final sparse = CategoryApi(
        (slug, number) => page([
          row('real', category: slug),
        ], next: '/medicines/?page=${number + 1}'),
      );
      expect(
        (await HomeCollectionRepository(
          sparse,
        ).category('dietary-supplement')).length,
        1,
      );
      expect(sparse.calls.map((call) => call.$2), [1, 2, 3]);
    },
  );

  test(
    'collection provider requests only existing useful categories and retains the result',
    () async {
      final api = CategoryApi(
        (slug, number) => page([row('$slug-product', category: slug)]),
      );
      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith(
            (ref) => Stream.value([
              for (final slug in [
                'dietary-supplement',
                'iron-supplement',
                'antibiotic',
              ])
                Category(id: slug, name: slug, nameDari: '', slug: slug),
            ]),
          ),
          homeCollectionRepositoryProvider.overrideWithValue(
            HomeCollectionRepository(api),
          ),
        ],
      );
      addTearDown(container.dispose);
      // Riverpod 3 pauses unobserved stream subscriptions. Home observes this
      // collection and the categories stream while the route is visible.
      final subscription = container.listen(homeCollectionsProvider, (_, _) {});
      addTearDown(subscription.close);
      final first = await container.read(homeCollectionsProvider.future);
      expect(first.map((m) => m.id), [
        'dietary-supplement-product',
        'iron-supplement-product',
      ]);
      await container.read(homeCollectionsProvider.future);
      expect(api.calls, [('dietary-supplement', 1), ('iron-supplement', 1)]);
    },
  );

  test(
    'cached and fresh category emissions do not repeat retained previews',
    () async {
      final categories = StreamController<List<Category>>();
      addTearDown(categories.close);
      final api = CategoryApi(
        (slug, number) => page([row('real', category: slug)]),
      );
      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith((ref) => categories.stream),
          homeCollectionRepositoryProvider.overrideWithValue(
            HomeCollectionRepository(api),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(homeCollectionsProvider, (_, _) {});
      addTearDown(subscription.close);
      final first = container.read(homeCollectionsProvider.future);
      const category = Category(
        id: 'dietary',
        name: 'Dietary',
        nameDari: '',
        slug: 'dietary-supplement',
      );
      categories.add([category]);
      await first;
      categories.add([
        category,
        const Category(
          id: 'antibiotic',
          name: 'Antibiotic',
          nameDari: '',
          slug: 'antibiotic',
        ),
      ]);
      await container.pump();
      await container.read(homeCollectionsProvider.future);
      expect(api.calls, [('dietary-supplement', 1)]);
    },
  );

  test(
    'empty preferred category uses a real fallback without mixing membership',
    () async {
      final api = CategoryApi(
        (slug, number) => page([
          if (slug != 'dietary-supplement')
            row('real-fallback', category: slug),
        ]),
      );
      final container = ProviderContainer(
        overrides: [
          categoriesProvider.overrideWith(
            (ref) => Stream.value([
              for (final slug in homeSupplementCategories)
                Category(id: slug, name: slug, nameDari: '', slug: slug),
            ]),
          ),
          homeCollectionRepositoryProvider.overrideWithValue(
            HomeCollectionRepository(api),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(homeCollectionsProvider, (_, _) {});
      addTearDown(subscription.close);
      final products = await container.read(homeCollectionsProvider.future);
      final selection = HomeRailSelection(
        products: const [],
        collections: products,
      );
      expect(api.calls, [
        ('dietary-supplement', 1),
        ('nutrition-and-dietary-supplements', 1),
      ]);
      expect(selection.supplements.map((m) => m.id), ['real-fallback']);
      expect(
        selection.supplementListingLocation,
        '/search?category=nutrition-and-dietary-supplements',
      );
    },
  );
  test(
    'offers preview accepts current exact SKU quotes only and caps unique results',
    () async {
      final api = OffersApi({
        1: page([
          offered('one'),
          offered('one'),
          offered('disabled', eligible: false),
          offered('expired', expired: true),
          row('ordinary'),
          {
            ...offered('family'),
            'family_variants': [offered('child-a'), offered('child-b')],
          },
          for (var i = 0; i < 3; i++) offered('offer-$i'),
        ], next: '/medicines/?page=2'),
        2: page([for (var i = 3; i < 15; i++) offered('offer-$i')]),
      });
      final offers = await HomeCollectionRepository(api).offers();
      expect(offers.length, homeRailProductLimit);
      expect(offers.map((m) => m.id).toSet().length, homeRailProductLimit);
      expect(
        offers.every(
          (m) => m.pricing!.isCurrentOffer && m.variants.length == 1,
        ),
        isTrue,
      );
      expect(
        offers.any(
          (m) => ['ordinary', 'disabled', 'expired', 'family'].contains(m.id),
        ),
        isFalse,
      );
      expect(api.calls, 2);
    },
  );

  test(
    'additional shelves stay exact-category and hide empty photo membership',
    () async {
      final api = CategoryApi(
        (slug, number) => page([
          if (slug != 'vitamins') row('$slug-product', category: slug),
          row('$slug-missing', category: slug, photo: false),
          row('wrong-$slug', category: 'unrelated'),
        ]),
      );
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          categoriesProvider.overrideWith(
            (ref) => Stream.value([
              for (final slug in [
                'antibiotic',
                'dietary-supplement',
                'vitamins',
                'unrelated',
              ])
                Category(id: slug, slug: slug, name: slug, nameDari: slug),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        homeAdditionalShelvesProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final first = await container.read(homeAdditionalShelvesProvider.future);
      expect(first.map((s) => s.category.slug), ['dietary-supplement']);
      for (final shelf in first) {
        expect(shelf.products.length, 1);
        expect(shelf.products.single.categorySlug, shelf.category.slug);
        expect(
          shelf.listingLocation,
          '/search?category=${shelf.category.slug}',
        );
      }
      expect(api.calls.length, 2);
      container.read(pricingRevisionProvider.notifier).refresh();
      await container.pump();
      await container.read(homeAdditionalShelvesProvider.future);
      expect(
        api.calls.length,
        4,
        reason: 'quote revision clears retained category preview cache',
      );
    },
  );

  test(
    'promotion rhythm counts rendered shelves in groups of three or five',
    () {
      for (final size in [3, 5]) {
        final rhythm = HomeShelfRhythm(shelvesPerBlock: size);
        final positions = [
          for (var i = 1; i <= 15; i++)
            if (rhythm.addShelf()) i,
        ];
        expect(positions, [for (var i = size; i <= 15; i += size) i]);
      }
    },
  );
  for (final vitaminsPresent in [false, true]) {
    test(
      'absent/empty vitamins selects genuine exact iron fallback: $vitaminsPresent',
      () async {
        final api = CategoryApi(
          (slug, number) => page([
            if (slug != 'vitamins') row('$slug-photo', category: slug),
            row('$slug-unrelated', category: 'unrelated'),
            row('$slug-no-photo', category: slug, photo: false),
          ]),
        );
        final container = ProviderContainer(
          overrides: [
            homeCollectionRepositoryProvider.overrideWithValue(
              HomeCollectionRepository(api),
            ),
            categoriesProvider.overrideWith(
              (ref) => Stream.value([
                for (final slug in [
                  'antibiotic',
                  'dietary-supplement',
                  if (vitaminsPresent) 'vitamins',
                  'iron-supplement',
                  'herbal-and-nutracatical-dietary-suppelments',
                  'nutrition-and-dietary-supplements',
                ])
                  Category(id: slug, slug: slug, name: slug, nameDari: ''),
              ]),
            ),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          homeAdditionalShelvesProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        final shelves = await container.read(
          homeAdditionalShelvesProvider.future,
        );
        expect(shelves.map((s) => s.category.slug), [
          'dietary-supplement',
          'iron-supplement',
          'herbal-and-nutracatical-dietary-suppelments',
          'nutrition-and-dietary-supplements',
        ]);
        expect(
          shelves.every(
            (s) =>
                s.products.length == 1 &&
                s.products.single.categorySlug == s.category.slug,
          ),
          isTrue,
        );
        expect(shelves[1].listingLocation, '/search?category=iron-supplement');
        expect(api.calls.contains(('iron-supplement', 1)), isTrue);
        expect(api.calls.contains(('iron-supplements', 1)), isFalse);
        expect(api.calls.contains(('vitamins', 1)), vitaminsPresent);
        DariStrings.configure('fa');
        addTearDown(() => DariStrings.configure('fa'));
        expect(shelves.map((s) => s.title), [
          'مکمل‌ها',
          'مکمل آهن',
          'مکمل‌های گیاهی',
          'مکمل‌های تغذیه‌ای',
        ]);
      },
    );
  }
  test(
    'nonempty real vitamin category takes priority over iron fallback',
    () async {
      final api = CategoryApi(
        (slug, number) => page([row('$slug-photo', category: slug)]),
      );
      final container = ProviderContainer(
        overrides: [
          homeCollectionRepositoryProvider.overrideWithValue(
            HomeCollectionRepository(api),
          ),
          categoriesProvider.overrideWith(
            (ref) => Stream.value([
              for (final slug in ['vitamins', 'iron-supplement'])
                Category(id: slug, slug: slug, name: slug, nameDari: ''),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        homeAdditionalShelvesProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final shelves = await container.read(
        homeAdditionalShelvesProvider.future,
      );
      expect(shelves.map((s) => s.category.slug), ['vitamins']);
      expect(api.calls, [('vitamins', 1)]);
      DariStrings.configure('fa');
      addTearDown(() => DariStrings.configure('fa'));
      expect(shelves.single.title, 'ویتامین‌ها');
    },
  );
}
