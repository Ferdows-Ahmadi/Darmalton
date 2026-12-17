import 'package:darmalton_pharmacy/src/core/strings.dart';
import 'package:darmalton_pharmacy/src/features/home/healthcare_home.dart';
import 'package:darmalton_pharmacy/src/features/home/home_composition.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final restored in ['en', 'fa']) {
    testWidgets(
      'retained Home adopts the asynchronously restored $restored language',
      (tester) async {
        final initial = restored == 'en' ? 'fa' : 'en';
        final locale = ValueNotifier(initial);
        addTearDown(locale.dispose);
        addTearDown(() => DariStrings.configure('fa'));
        await tester.pumpWidget(
          ValueListenableBuilder<String>(
            valueListenable: locale,
            child: const Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    HealthcareHero(),
                    HomeDiscoverySearch(),
                    HealthcareServices(),
                    SeasonalHealthcare(),
                  ],
                ),
              ),
            ),
            builder: (_, value, home) {
              DariStrings.configure(value);
              return MaterialApp(
                locale: Locale(value),
                supportedLocales: const [Locale('fa'), Locale('en')],
                localizationsDelegates: GlobalMaterialLocalizations.delegates,
                home: home,
              );
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            initial == 'en' ? 'YOUR DIGITAL PHARMACY' : 'دواخانهٔ آنلاین شما',
          ),
          findsOneWidget,
        );
        locale.value = restored;
        await tester.pumpAndSettle();
        for (final pair in [
          ('YOUR DIGITAL PHARMACY', 'دواخانهٔ آنلاین شما'),
          ('Upload prescription', 'ارسال نسخه'),
          ('Track order', 'پیگیری سفارش'),
          ('Seasonal care', 'مراقبت فصلی'),
          ('Search medicines and health products', 'جستجوی دوا و محصولات صحی'),
        ]) {
          expect(
            find.text(restored == 'en' ? pair.$1 : pair.$2),
            findsOneWidget,
          );
          expect(find.text(restored == 'en' ? pair.$2 : pair.$1), findsNothing);
        }
      },
    );
  }
}
