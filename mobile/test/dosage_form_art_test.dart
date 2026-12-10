import 'package:darmalton_pharmacy/src/presentation/v2/dosage_form_art.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'compound and literal dosage forms resolve without assigning a brand',
    () {
      for (final entry in {
        'TABLET, FILM COATED': IllustratedForm.tablet,
        'CAPSULE, DELAYED RELEASE PELLETS': IllustratedForm.capsule,
        'Softgel Capsule': IllustratedForm.softgel,
        'INJECTION, POWDER, FOR SOLUTION': IllustratedForm.injection,
        'Oral solution': IllustratedForm.bottle,
        'AEROSOL, SPRAY': IllustratedForm.spray,
        'Eye drops': IllustratedForm.drops,
        'Ointment': IllustratedForm.tube,
        'POWDER, FOR SUSPENSION': IllustratedForm.powder,
        '': IllustratedForm.unspecified,
        'tea bag': IllustratedForm.unspecified,
      }.entries) {
        expect(illustratedFormOf(entry.key), entry.value);
      }
    },
  );
  testWidgets('form artwork is drawn at both thumbnail and hero sizes', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Row(
          children: [
            SizedBox.square(
              dimension: 44,
              child: PackFormIllustration(form: 'Tablet'),
            ),
            SizedBox.square(
              dimension: 160,
              child: PackFormIllustration(form: 'Injection'),
            ),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byType(PackFormIllustration),
        matching: find.byType(CustomPaint),
      ),
      findsNWidgets(2),
    );
    expect(
      find.descendant(
        of: find.byType(PackFormIllustration),
        matching: find.byType(Icon),
      ),
      findsNothing,
    );
  });
}
