import 'package:darmalton_pharmacy/src/core/customer_demo.dart';
import 'package:flutter/material.dart';
import 'package:darmalton_pharmacy/src/features/prescription/prescription_picker.dart';
import 'package:flutter_test/flutter_test.dart';

import 'prescription_camera_test.dart'
    show FakePicker, FakePrescriptionRepository, harness;

void main() {
  testWidgets('prescription inputs match the configured environment', (
    tester,
  ) async {
    final picker = FakePicker()
      ..result = const PrescriptionDocument(
        path: 'selected.pdf',
        name: 'selected.pdf',
        size: 8,
        temporary: false,
        isImage: false,
      );
    await tester.pumpWidget(harness(picker, FakePrescriptionRepository()));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField, skipOffstage: false);
    if (customerDemo) {
      expect(fields, findsNothing);
      for (final source in ['camera', 'gallery', 'file']) {
        expect(
          find.byKey(Key('prescription-direct-$source'), skipOffstage: false),
          findsNothing,
        );
      }
      await tester.tap(find.byKey(const Key('prescription-source-button')));
      await tester.pumpAndSettle();
      expect(find.text('نمونهٔ تأیید آزمایشی'), findsOneWidget);
      expect(find.text('نمونهٔ رد آزمایشی'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    } else {
      expect(fields, findsNothing);
      final choose = find.byKey(const Key('prescription-direct-file'));
      await Scrollable.ensureVisible(tester.element(choose), alignment: .4);
      await tester.pumpAndSettle();
      await tester.tap(choose);
      await tester.pumpAndSettle();
      expect(fields, findsNWidgets(3));
      expect(find.text('selected.pdf'), findsOneWidget);

      expect(
        find.byKey(
          const Key('prescription-direct-camera'),
          skipOffstage: false,
        ),
        findsNothing,
      );
    }
  });
}
