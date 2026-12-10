import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import '../../presentation/v2/top_bar.dart';
import 'search_results_screen.dart';

class CuratedCollectionScreen extends StatelessWidget {
  const CuratedCollectionScreen({super.key, required this.slug});
  final String slug;

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final copy = switch (slug) {
      'daily-supplements' => (
        DariStrings.t('مکمل‌های روزانه', 'Daily supplements'),
        DariStrings.t(
          'ویتامین‌ها و مکمل‌های غذایی را بر اساس نوع و اندازهٔ بسته ببینید.',
          'Browse vitamins and dietary supplements by form and pack size.',
        ),
      ),
      'iron-supplements' => (
        DariStrings.t('مکمل‌های آهن', 'Iron supplements'),
        DariStrings.t(
          'انواع مکمل آهن را ببینید و مقدار آهن و اندازهٔ بسته را مقایسه کنید.',
          'Explore iron supplements and compare strengths and pack sizes.',
        ),
      ),
      'everyday-care' => (
        DariStrings.t('مراقبت روزانه', 'Everyday care'),
        DariStrings.t(
          'محصولات مراقبت شخصی و محصولات بدون نسخه برای خانه و خانواده.',
          'Personal care and non-prescription essentials for the household.',
        ),
      ),
      _ => null,
    };
    if (copy == null) {
      return Scaffold(
        appBar: const V2CustomerTopBar(back: true),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                DariStrings.t('این مجموعه پیدا نشد.', 'Collection not found.'),
              ),
              TextButton(
                onPressed: () => context.go('/catalogue'),
                child: Text(DariStrings.t('دیدن دسته‌ها', 'Browse categories')),
              ),
            ],
          ),
        ),
      );
    }
    return SearchResultsScreen(
      key: ValueKey(slug),
      collection: slug,
      collectionTitle: copy.$1,
      collectionDescription: copy.$2,
    );
  }
}
