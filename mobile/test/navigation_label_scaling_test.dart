import 'package:darmalton_pharmacy/src/core/customer_navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/navigation.dart';
import 'package:darmalton_pharmacy/src/presentation/v2/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

String _label(CustomerDestination item, String language) =>
    language == 'en' && item == CustomerDestination.prescriptions
    ? 'Prescription'
    : item.label(language);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Medium.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')))
        .load();
  });

  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'root labels keep one line, full semantics and routes $language/$scale',
        (tester) async {
          tester.view.physicalSize = const Size(1080, 2424);
          tester.view.devicePixelRatio = 2.625;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final semantics = tester.ensureSemantics();
          try {
            final router = GoRouter(
              initialLocation: CustomerDestination.home.route,
              routes: [
                for (final destination in CustomerDestination.primary)
                  GoRoute(
                    path: destination.route,
                    builder: (_, _) => Scaffold(
                      body: Text('BODY ${destination.name}'),
                      bottomNavigationBar: V2Navigation(
                        destination: destination,
                        languageCode: language,
                      ),
                    ),
                  ),
              ],
            );
            addTearDown(router.dispose);
            await tester.pumpWidget(
              MaterialApp.router(
                routerConfig: router,
                locale: Locale(language),
                supportedLocales: const [Locale('en'), Locale('fa')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                theme: buildV2Theme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    padding: const EdgeInsets.only(bottom: 24),
                    viewPadding: const EdgeInsets.only(bottom: 24),
                  ),
                  child: child!,
                ),
              ),
            );
            await tester.pumpAndSettle();

            for (final destination in CustomerDestination.primary) {
              final target = find.byKey(ValueKey('nav-${destination.name}'));
              await tester.tap(target);
              await tester.pumpAndSettle();
              expect(find.text('BODY ${destination.name}'), findsOneWidget);
              for (final item in CustomerDestination.primary) {
                final itemFinder = find.byKey(ValueKey('nav-${item.name}'));
                final label = _label(item, language);
                final labelFinder = find.descendant(
                  of: itemFinder,
                  matching: find.text(label),
                );
                final text = tester.widget<Text>(labelFinder);
                final paragraph = tester.renderObject<RenderParagraph>(
                  find.descendant(
                    of: labelFinder,
                    matching: find.byType(RichText),
                  ),
                );
                expect(text.style!.fontSize, 10);
                expect(
                  paragraph.textScaler.scale(10),
                  closeTo(10 * scale, .001),
                );
                final painter = TextPainter(
                  text: paragraph.text,
                  textDirection: paragraph.textDirection,
                  textScaler: paragraph.textScaler,
                  maxLines: paragraph.maxLines,
                  ellipsis: paragraph.overflow == TextOverflow.ellipsis
                      ? '\u2026'
                      : null,
                )..layout(maxWidth: paragraph.size.width);
                expect(painter.computeLineMetrics(), hasLength(1));
                expect(paragraph.size.height, closeTo(painter.height, .001));
                painter.dispose();
                expect(
                  tester.getSemantics(itemFinder).getSemanticsData().label,
                  label,
                );
                final bounds = tester.getRect(itemFinder);
                expect(bounds.width, greaterThanOrEqualTo(44));
                expect(bounds.height, greaterThanOrEqualTo(44));
                final viewportHeight = 2424 / 2.625;
                expect(bounds.bottom, lessThanOrEqualTo(viewportHeight - 24));
                final labelBounds = tester.getRect(labelFinder);
                expect(labelBounds.left, greaterThanOrEqualTo(bounds.left));
                expect(labelBounds.right, lessThanOrEqualTo(bounds.right));
              }
              expect(tester.takeException(), isNull);
            }
          } finally {
            semantics.dispose();
          }
        },
      );
    }
  }
}
