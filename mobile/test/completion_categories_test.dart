import 'package:darmalton_pharmacy/src/core/api_client.dart';
import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/catalog/home_category_presentation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:darmalton_pharmacy/src/review/completion_categories.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _categories = [
  Category(
    id: 'iron-one',
    name: 'Iron supplement',
    nameDari: 'مکمل آهن',
    slug: 'iron-supplement',
  ),
  Category(
    id: 'iron-two',
    name: 'Iron supplements',
    nameDari: 'مکمل‌های آهن',
    slug: 'iron-supplements',
  ),
  Category(
    id: 'pain-id',
    name: 'Pain Relief',
    nameDari: 'تسکین درد',
    slug: 'pain-relief',
  ),
  Category(
    id: 'long-id',
    name: 'A genuinely long catalogue classification for health products',
    nameDari: 'دسته‌بندی طولانی محصولات صحی با نام کامل و خوانا',
    slug: 'long-name',
  ),
];

Widget _app({
  List<Category> categories = _categories,
  String language = 'en',
  double scale = 1,
  bool loading = false,
  bool reducedMotion = false,
  Object? error,
  ValueChanged<Category>? onOpen,
  VoidCallback? onRetry,
  VoidCallback? onBrowseAll,
}) {
  DariStrings.configure(language);
  return MaterialApp(
    locale: Locale(language),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: buildV2Theme(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        disableAnimations: reducedMotion,
      ),
      child: child!,
    ),
    home: Scaffold(
      body: SafeArea(
        child: CompletionCategories(
          categories: categories,
          loading: loading,
          error: error,
          onOpen: onOpen ?? (_) {},
          onRetry: onRetry ?? () {},
          onBrowseAll: onBrowseAll,
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Medium.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });
  tearDown(() => DariStrings.configure('fa'));

  test('PPI aliases localize missing names without exposing the slug', () {
    const category = Category(
      id: 'ppi-exact-id',
      name: 'Proton pump Inhibitor (PPI)',
      nameDari: '',
      slug: 'proton-pump-inhabitor-ppi',
    );
    DariStrings.configure('en');
    expect(homeCategoryLabel(category), 'Proton pump inhibitors');
    DariStrings.configure('fa');
    expect(homeCategoryLabel(category), 'مهارکننده‌های پمپ پروتون');
    expect(homeCategoryHasLocalizedLabel(category), isTrue);
    expect(category.id, 'ppi-exact-id');
    expect(category.nameDari, isEmpty);
  });

  test('PPI fallback preserves an authoritative supplied Dari name', () {
    const category = Category(
      id: 'ppi-exact-id',
      name: 'Proton pump Inhibitor (PPI)',
      nameDari: 'نام تأییدشدهٔ دسته‌بندی',
      slug: 'proton-pump-inhabitor-ppi',
    );
    DariStrings.configure('fa');
    expect(homeCategoryLabel(category), category.nameDari);
    expect(homeCategoryHasLocalizedLabel(category), isTrue);
  });

  testWidgets('distinct category IDs remain distinct and open unchanged', (
    tester,
  ) async {
    final opened = <Category>[];
    await tester.pumpWidget(_app(onOpen: opened.add));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('completion-category-iron-one')),
    );
    await tester.tap(
      find.byKey(const ValueKey('completion-category-iron-two')),
    );
    expect(opened.map((category) => category.id), ['iron-one', 'iron-two']);
    expect(identical(opened[0], _categories[0]), isTrue);
    expect(identical(opened[1], _categories[1]), isTrue);
    expect(find.text('iron-one'), findsNothing);
    expect(find.text('iron-two'), findsNothing);
  });

  testWidgets(
    'local search matches Arabic variants and clears no-match state',
    (tester) async {
      await tester.pumpWidget(_app(language: 'fa'));
      await tester.pumpAndSettle();
      final search = find.byKey(const Key('completion-categories-search'));
      await tester.enterText(search, 'تسكين');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('completion-category-pain-id')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('completion-category-iron-one')),
        findsNothing,
      );
      await tester.enterText(search, 'no such category');
      await tester.pump();
      expect(
        find.byKey(const Key('completion-categories-no-matches')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('completion-categories-clear')));
      await tester.pump();
      expect(
        find.byKey(const ValueKey('completion-category-iron-one')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('initial loading is separate from empty successful response', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(categories: [], loading: true, reducedMotion: true),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('completion-categories-loading')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('completion-categories-empty')), findsNothing);
    expect(tester.binding.transientCallbackCount, 0);

    var browsed = false;
    await tester.pumpWidget(
      _app(categories: [], onBrowseAll: () => browsed = true),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('completion-categories-loading')),
      findsNothing,
    );
    expect(
      find.byKey(const Key('completion-categories-empty')),
      findsOneWidget,
    );
    await tester.tap(find.text('Browse products'));
    expect(browsed, isTrue);
  });

  testWidgets('request failure is never displayed as empty and can retry', (
    tester,
  ) async {
    var retried = false;
    await tester.pumpWidget(
      _app(
        categories: [],
        error: const ApiException('Private server detail', statusCode: 500),
        onRetry: () => retried = true,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('completion-categories-error')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('completion-categories-empty')), findsNothing);
    expect(find.text('Private server detail'), findsNothing);
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);
  });

  testWidgets('refresh retains category content and search input', (
    tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Iron');
    await tester.pumpWidget(_app(loading: true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Iron',
    );
    expect(
      find.byKey(const Key('completion-categories-refresh')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('completion-category-iron-one')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('completion-categories-loading')),
      findsNothing,
    );
  });

  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.5]) {
      testWidgets('readable category rows at 390dp $language text $scale', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          _app(language: language, scale: scale, onBrowseAll: () {}),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final chevrons = tester.widgetList<Icon>(
          find.byIcon(
            language == 'fa' ? Icons.chevron_left : Icons.chevron_right,
          ),
        );
        expect(chevrons, isNotEmpty);
        expect(
          chevrons.every((icon) => icon.textDirection == TextDirection.ltr),
          isTrue,
        );
        final browse = tester.getRect(
          find.byKey(const Key('completion-categories-browse-all')),
        );
        expect(
          language == 'fa' ? browse.left : browse.right,
          closeTo(language == 'fa' ? 16 : 374, .5),
        );
        final shortcut = find.byKey(
          const ValueKey('completion-category-shortcut-iron-one'),
        );
        expect(tester.getSize(shortcut).width, closeTo(84 * scale, .5));
        expect(tester.getSize(shortcut).height, greaterThanOrEqualTo(44));
        final row = find.byKey(const ValueKey('completion-category-long-id'));
        await tester.ensureVisible(row);
        expect(tester.getSize(row).height, greaterThanOrEqualTo(44));
        expect(tester.takeException(), isNull);
        expect(
          Directionality.of(tester.element(row)),
          language == 'fa' ? TextDirection.rtl : TextDirection.ltr,
        );
      });
    }
  }

  for (final scale in [1.0, 1.5]) {
    testWidgets('six shortcuts swipe without splitting words at text $scale', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const antibacterial = Category(
        id: 'antibacterial-id',
        name: 'Antibacterial',
        nameDari: 'ضد باکتری',
        slug: 'antibacterial',
      );
      const last = Category(
        id: 'vitamins-id',
        name: 'Vitamins',
        nameDari: 'ویتامین‌ها',
        slug: 'vitamins',
      );
      Category? opened;
      await tester.pumpWidget(
        _app(
          scale: scale,
          categories: [antibacterial, ..._categories, last],
          onOpen: (category) => opened = category,
        ),
      );
      await tester.pumpAndSettle();
      final shortcut = find.byKey(
        const ValueKey('completion-category-shortcut-antibacterial-id'),
      );
      final label = tester.widget<Text>(
        find.descendant(of: shortcut, matching: find.text('Antibacterial')),
      );
      final painter = TextPainter(
        text: TextSpan(text: label.data, style: label.style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.linear(scale),
        maxLines: 2,
      )..layout(maxWidth: tester.getSize(shortcut).width);
      expect(painter.computeLineMetrics(), hasLength(1));
      painter.dispose();
      await tester.drag(
        find.byKey(const PageStorageKey('completion-category-shortcuts')),
        const Offset(-320, 0),
      );
      await tester.pumpAndSettle();
      if (scale > 1) {
        await tester.drag(
          find.byKey(const PageStorageKey('completion-category-shortcuts')),
          const Offset(-220, 0),
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.byKey(const ValueKey('completion-category-shortcut-vitamins-id')),
      );
      expect(opened, same(last));
      expect(tester.takeException(), isNull);
    });
  }
}
