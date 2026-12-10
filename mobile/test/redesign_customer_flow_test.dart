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
                  child: SingleChildScrollView(
                    child: TrackingTimeline(order: order),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          double previous = -1;
          for (final stage in trackingStages) {
            final label = find.text(copy.label(stage));
            final row = find
                .ancestor(of: label, matching: find.byType(Row))
                .first;
            final marker = find.descendant(
              of: row,
              matching: find.byType(CircleAvatar),
            );
            final labelBounds = tester.getRect(label);
            final markerBounds = tester.getRect(marker);
            expect(labelBounds.top, greaterThan(previous));
            previous = labelBounds.top;
            if (language == 'en') {
              expect(markerBounds.right, lessThan(labelBounds.left));
            } else {
              expect(markerBounds.left, greaterThan(labelBounds.right));
            }
          }
          final semantics = tester.ensureSemantics();
          await tester.ensureVisible(find.text(copy.label('CONFIRMED')));
          expect(
            find.bySemanticsLabel(
              '${copy.label('CONFIRMED')} · ${copy.upcoming}',
            ),
            findsOneWidget,
          );
          semantics.dispose();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
