import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/stitch_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'retained Home hero and department tiles change language in both directions',
    (tester) async {
      final locale = ValueNotifier(const Locale('fa', 'AF'));
      addTearDown(locale.dispose);
      addTearDown(() => DariStrings.configure('fa'));
      await tester.pumpWidget(
        ValueListenableBuilder<Locale>(
          valueListenable: locale,
          child: const Scaffold(
            body: Column(children: [EditorialHero(), DepartmentPhotos()]),
          ),
          builder: (context, current, home) {
            DariStrings.configure(current.languageCode);
            return MaterialApp(
              locale: current,
              supportedLocales: const [Locale('fa', 'AF'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: home,
            );
          },
        ),
      );
      await tester.pumpAndSettle();
      final preserved = tester.state(find.byType(EditorialHero));
      for (final code in ['fa', 'en', 'fa']) {
        locale.value = code == 'en'
            ? const Locale('en')
            : const Locale('fa', 'AF');
        await tester.pumpAndSettle();
        expect(tester.state(find.byType(EditorialHero)), same(preserved));
        final english = code == 'en';
        expect(
          find.text(english ? 'Daily essentials' : 'منتخب مراقبت روزانه'),
          findsOneWidget,
        );
        expect(
          find.text(
            english
                ? 'Everyday health and personal care'
                : 'مراقبت روزانه با آرامش و اصالت',
          ),
          findsOneWidget,
        );
        expect(find.text(english ? 'Medicines' : 'دواها'), findsOneWidget);
        expect(find.text(english ? 'Vitamins' : 'ویتامین‌ها'), findsOneWidget);
        expect(
          find.text(english ? 'منتخب مراقبت روزانه' : 'Daily essentials'),
          findsNothing,
        );
        expect(find.text(english ? 'دواها' : 'Medicines'), findsNothing);
      }
    },
  );
}
