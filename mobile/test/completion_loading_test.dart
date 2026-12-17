import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/review/completion_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in ['en', 'fa']) {
    testWidgets(
      'pending copy and static reduced-motion placeholders $language',
      (tester) async {
        DariStrings.configure(language);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                disableAnimations: true,
                textScaler: TextScaler.linear(1.5),
              ),
              child: const Scaffold(body: CompletionLoading(detail: true)),
            ),
          ),
        );
        expect(tester.binding.transientCallbackCount, 0);
        expect(
          find.text(
            language == 'en' ? 'Still loading…' : 'هنوز در حال بارگذاری…',
          ),
          findsNothing,
        );
        await tester.pump(const Duration(seconds: 4));
        expect(
          find.text(
            language == 'en' ? 'Still loading…' : 'هنوز در حال بارگذاری…',
          ),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
