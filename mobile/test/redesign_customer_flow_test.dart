import 'package:darmalton_pharmacy/src/core/models.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_components.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_copy.dart';
import 'package:darmalton_pharmacy/src/features/orders/order_tracking_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/order_tracking_fixture.dart';

void main() {
  for (final language in ['en', 'fa']) {
    for (final scale in [1.0, 1.8]) {
      testWidgets(
        '$language order stages respect reading direction at $scale',
        (tester) async {
          final copy = TrackingCopy(language);
          final order = Order.fromJson(trackingFixtureJson(status: 'PENDING'));
          await tester.binding.setSurfaceSize(const Size(360, 680));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              builder: (ctx, child) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  textScaler: TextScaler.linear(scale),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TrackingTimeline(order: order),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final first = tester.getTopLeft(find.text(copy.label('PENDING')));
          final second = tester.getTopLeft(find.text(copy.label('CONFIRMED')));
          expect(first.dy, closeTo(second.dy, .1));
          expect(
            second.dx,
            language == 'en' ? greaterThan(first.dx) : lessThan(first.dx),
          );
          final last = tester.getTopLeft(find.text(copy.label('DELIVERED')));
          expect(
            last.dy,
            scale == 1.0 ? closeTo(first.dy, .1) : greaterThan(first.dy),
          );
          expect(
            find.byTooltip('${copy.label('CONFIRMED')} · ${copy.upcoming}'),
            findsOneWidget,
          );
          for (final stage in trackingStages) {
            expect(find.text(copy.label(stage)), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
