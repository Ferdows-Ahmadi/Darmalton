import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/product_detail_repository.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/product_system.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/review/completion_detail.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _sku(
  String id, {
  String? price = '150.10',
  String strength = '5mg',
  bool rx = false,
  int stock = 8,
}) => {
  'id': id,
  'brand_name': 'Complete authoritative long product name $id',
  'brand_name_dari': 'نام کامل و اصلی دارو $id',
  'manufacturer': {'name': 'Verified manufacturer'},
  'strength': strength,
  'pack_size': '20 tablets',
  'price': price,
  'available_quantity': stock,
  'prescription_required': rx,
  'image_url': '',
};

Medicine _family({bool rx = false}) => Medicine.fromJson({
  ..._sku('a', rx: rx),
  'family_code': 'verified-family',
  'family_variants': [
    _sku('a', rx: rx),
    _sku('b', price: '225.25', strength: '10mg', rx: rx),
  ],
});

Widget _page(
  Medicine family, {
  String language = 'en',
  String initialId = 'a',
  bool live = true,
  double scale = 1,
  VoidCallback? onBack,
  Future<void> Function(Medicine, int)? onPurchase,
}) {
  DariStrings.configure(language);
  return MaterialApp(
    theme: buildV2Theme(),
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: true,
        padding: const EdgeInsets.only(top: 30, bottom: 20),
      ),
      child: child!,
    ),
    home: CompletionDetail(
      data: ProductDetailData(family, live: live),
      initialId: initialId,
      onBack: onBack ?? () {},
      onRetry: () {},
      onPurchase: onPurchase ?? (_, _) async {},
    ),
  );
}

void _phoneTest(String description, WidgetTesterCallback callback) {
  testWidgets(description, (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await callback(tester);
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final font = FontLoader('Vazirmatn')
      ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'));
    await font.load();
  });
  tearDown(() => DariStrings.configure('fa'));

  test('immediate subtotal uses exact decimal cents, never a double', () {
    expect(completionItemSubtotal('150.10', 3), '450.30');
    expect(completionItemSubtotal('0.29', 3), '0.87');
    expect(
      completionItemSubtotal('123456789012345678.99', 9),
      '1111111101111111110.91',
    );
    expect(completionItemSubtotal(null, 2), isNull);
    expect(completionItemSubtotal('NaN', 2), isNull);
    expect(completionItemSubtotal('15.000', 2), isNull);
    expect(completionItemSubtotal('15.00', 0), isNull);
  });

  _phoneTest(
    'quantity immediately updates subtotal; exact selection resets it',
    (tester) async {
      await tester.pumpWidget(_page(_family()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('completion-quantity-plus')),
      );
      await tester.tap(find.byKey(const Key('completion-quantity-plus')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('completion-item-subtotal')))
            .data,
        '300.20\u00a0AFN',
      );
      await tester.ensureVisible(find.byKey(const ValueKey('variant-b')));
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('completion-unit-price')))
            .data,
        '225.25\u00a0AFN',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('completion-item-subtotal')))
            .data,
        '225.25\u00a0AFN',
      );
    },
  );

  _phoneTest(
    'purchase callback carries the deliberate exact SKU and quantity',
    (tester) async {
      final received = <(String, int, bool)>[];
      await tester.pumpWidget(
        _page(
          _family(rx: true),
          onPurchase: (medicine, quantity) async {
            received.add((
              medicine.id,
              quantity,
              medicine.prescriptionRequired,
            ));
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(V2PrescriptionBadge), findsOneWidget);
      expect(find.text('Upload prescription for review'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('variant-b')));
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('completion-quantity-plus')),
      );
      await tester.tap(find.byKey(const Key('completion-quantity-plus')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('completion-detail-purchase')));
      await tester.pumpAndSettle();
      expect(received, [('b', 2, true)]);
    },
  );

  _phoneTest(
    'routine same-product refresh preserves selected SKU and quantity',
    (tester) async {
      await tester.pumpWidget(_page(_family()));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('variant-b')));
      await tester.tap(find.byKey(const ValueKey('variant-b')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('completion-quantity-plus')),
      );
      await tester.tap(find.byKey(const Key('completion-quantity-plus')));
      await tester.pumpAndSettle();
      await tester.pumpWidget(_page(_family()));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(find.byKey(const Key('completion-unit-price')))
            .data,
        '225.25\u00a0AFN',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('completion-item-subtotal')))
            .data,
        '450.50\u00a0AFN',
      );
    },
  );

  _phoneTest('stock limit cannot be exceeded by quantity controls', (
    tester,
  ) async {
    final medicine = Medicine.fromJson(_sku('a', stock: 2));
    await tester.pumpWidget(_page(medicine));
    await tester.pumpAndSettle();
    final plus = find.byKey(const Key('completion-quantity-plus'));
    await tester.ensureVisible(plus);
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(plus).onPressed, isNull);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('completion-item-subtotal')))
          .data,
      '300.20\u00a0AFN',
    );
  });

  _phoneTest(
    'an absent exact ID never silently chooses another family member',
    (tester) async {
      await tester.pumpWidget(_page(_family(), initialId: 'missing'));
      await tester.pumpAndSettle();
      expect(find.text('This exact product is unavailable.'), findsOneWidget);
      expect(find.byKey(const Key('completion-detail-purchase')), findsNothing);
    },
  );

  _phoneTest('missing strength never becomes an active Not recorded choice', (
    tester,
  ) async {
    final medicine = Medicine.fromJson(_sku('a', strength: 'Not recorded'));
    await tester.pumpWidget(_page(medicine));
    await tester.pumpAndSettle();
    expect(find.textContaining('Not recorded'), findsNothing);
    expect(find.textContaining('20 tablets'), findsOneWidget);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Strength and pack'), findsNothing);
  });

  _phoneTest('every exact SKU can be selected even with missing pack data', (
    tester,
  ) async {
    final family = Medicine.fromJson({
      ..._sku('a'),
      'family_variants': [
        _sku('a'),
        {
          ..._sku('b', rx: true),
          'strength': '',
          'pack_size': '',
          'sku': 'RX-B',
        },
        {..._sku('c', stock: 0), 'sku': 'SKU-C'},
      ],
    });
    await tester.pumpWidget(_page(family, initialId: 'b'));
    await tester.pumpAndSettle();
    expect(find.textContaining('RX-B'), findsOneWidget);
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const ValueKey('variant-b')))
          .selected,
      true,
    );
    expect(find.text('Upload prescription for review'), findsOneWidget);
    final unavailable = find.byKey(const ValueKey('variant-c'));
    await tester.ensureVisible(unavailable);
    await tester.tap(unavailable);
    await tester.pumpAndSettle();
    expect(find.text('Out of stock'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('completion-detail-purchase')),
          )
          .onPressed,
      isNull,
    );
  });

  _phoneTest(
    'offline data disables purchase and does not claim verified totals',
    (tester) async {
      await tester.pumpWidget(_page(_family(), live: false));
      await tester.pumpAndSettle();
      final purchase = tester.widget<FilledButton>(
        find.byKey(const Key('completion-detail-purchase')),
      );
      expect(purchase.onPressed, isNull);
      expect(find.text('Availability unverified'), findsOneWidget);
      expect(find.text('Refresh required for price'), findsOneWidget);
    },
  );

  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.5]) {
      _phoneTest('$language $scale safe-area, fixed Back and scrolling', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var popped = false;
        await tester.pumpWidget(
          _page(
            _family(rx: true),
            language: language,
            scale: scale,
            onBack: () => popped = true,
          ),
        );
        await tester.pumpAndSettle();
        final back = find.byKey(const Key('completion-detail-back'));
        expect(
          language == 'en'
              ? tester.getTopLeft(back).dx
              : 390 - tester.getTopRight(back).dx,
          10,
        );
        expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(30));
        final arrow = tester.widget<Icon>(
          find.descendant(of: back, matching: find.byType(Icon)),
        );
        expect(arrow.icon!.matchTextDirection, isTrue);
        await tester.drag(find.byType(ListView), const Offset(0, -450));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(back).dy, greaterThanOrEqualTo(30));
        await tester.tap(back);
        expect(popped, true);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
