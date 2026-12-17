import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/customer_navigation.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/pricing_session.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../catalog/exact_medicines.dart';
import '../catalog/promotion_carousel.dart';

typedef _Row = Map<String, dynamic>;

/// Always request the anonymous, published projection, including on staff phones.
Future<List<_Row>> _published(ApiClient api, String path) async {
  final response = await api.get<_Row>(
    '/cms/$path/',
    skipAuthorization: true,
    query: const {'page_size': 60, 'ordering': 'display_order'},
  );
  final rows = response.data?['results'];
  if (rows is! List) return [];
  return rows.whereType<_Row>().where((row) {
    if (row['is_active'] == false ||
        (row['status'] != null && row['status'] != 'PUBLISHED')) {
      return false;
    }
    return true;
  }).toList();
}

// The CMS uses the same localized document shape for informational pages
// and reviewed health articles. Load the published list on each visit.
final publishedPagesProvider = FutureProvider.autoDispose<List<HealthArticle>>(
  (ref) => _documents(ref.watch(apiClientProvider), 'pages'),
);
final publishedArticlesProvider =
    FutureProvider.autoDispose<List<HealthArticle>>(
      (ref) => _documents(ref.watch(apiClientProvider), 'health-articles'),
    );

Future<List<HealthArticle>> _documents(ApiClient api, String path) async {
  final rows = await _published(api, path);
  return [
        for (final row in rows)
          if (row['id'] is String && row['slug'] is String)
            HealthArticle.fromJson(row),
      ]
      .where(
        (item) =>
            item.displayTitle.trim().isNotEmpty &&
            item.displayBody.trim().isNotEmpty,
      )
      .toList();
}

class PublishedLibrary extends ConsumerWidget {
  const PublishedLibrary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pages =
        ref.watch(publishedPagesProvider).asData?.value ??
        const <HealthArticle>[];
    final articles =
        ref.watch(publishedArticlesProvider).asData?.value ??
        const <HealthArticle>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final page in pages)
          if (!const {'about', 'privacy', 'terms'}.contains(page.slug))
            _DocumentCard(page, isArticle: false),
        if (articles.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              DariStrings.t(
                'مقاله‌های سلامت',
                'Health articles',
                pashto: 'روغتیايي مقالې',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final item in articles) _DocumentCard(item, isArticle: true),
        ],
      ],
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard(this.item, {required this.isArticle});
  final HealthArticle item;
  final bool isArticle;
  @override
  Widget build(BuildContext context) {
    final ui = V2.of(context);
    return Card(
      key: ValueKey('cms-document-${item.id}'),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(
          isArticle ? Icons.article_outlined : Icons.info_outline,
          color: ui.action,
        ),
        title: Text(item.displayTitle),
        subtitle: item.displaySummary.isEmpty
            ? null
            : Text(item.displaySummary),
        childrenPadding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (item.imageUrl.isNotEmpty)
            Image.network(
              item.imageUrl,
              semanticLabel: item.semanticLabel,
              fit: BoxFit.contain,
              cacheWidth: 1080,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          const SizedBox(height: 10),
          Text(item.displayBody, style: Theme.of(context).textTheme.bodyLarge),
          if (item.authorSource.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              item.authorSource,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class PublishedNotice {
  PublishedNotice._(this._row);
  final _Row _row;
  String get location => _row['placement'] as String;
  String get id => _row['id'] as String;
  String get level => _row['level']?.toString() ?? 'INFO';
  String? get destination =>
      bannerAppLocation(_row['action_url']?.toString() ?? '');
  String _text(String field) {
    final english = _row[field]?.toString().trim() ?? '';
    final dari = _row['${field}_dari']?.toString().trim() ?? '';
    final pashto = _row['${field}_pashto']?.toString().trim() ?? '';
    return DariStrings.t(
      dari.isEmpty ? english : dari,
      english.isEmpty ? dari : english,
      pashto: pashto.isNotEmpty
          ? pashto
          : dari.isNotEmpty
          ? dari
          : english,
    );
  }

  String get title => _text('title');
  String get body => _text('body');
  String get label => _text('action_label');
}

final publishedNoticesProvider =
    FutureProvider.autoDispose<List<PublishedNotice>>((ref) async {
      final rows = await _published(
        ref.watch(apiClientProvider),
        'announcements',
      );
      return [
        for (final row in rows)
          if (row['id'] is String && row['placement'] is String)
            PublishedNotice._(row),
      ];
    });

/// The CMS supplies only placement and ordering. Availability and price come
/// from the customer catalogue's exact-pack projection, which also omits withdrawals.
final featuredPacksProvider =
    FutureProvider.autoDispose<Map<String, List<Medicine>>>((ref) async {
      ref.watch(pricingRevisionProvider);
      final api = ref.watch(apiClientProvider);
      final rows = await _published(api, 'featured-medicines');
      if (!ref.mounted) return {};
      final ids = <String, List<String>>{};
      for (final row in rows) {
        final location = row['placement'];
        final id = row['medicine_id'];
        if (id is! String ||
            id.isEmpty ||
            location is! String ||
            !const {
              'HOME_FEATURED',
              'HOME_RECOMMENDED',
              'CATALOGUE_FEATURED',
            }.contains(location)) {
          continue;
        }
        (ids[location] ??= []).add(id);
      }
      final records = await fetchExactMedicines(
        api,
        ids.values.expand((e) => e),
      );
      final byId = {for (final medicine in records) medicine.id: medicine};
      return {
        for (final placement in ids.entries)
          placement.key: [for (final id in placement.value.toSet()) ?byId[id]],
      };
    });

List<Medicine> withFeaturedPacks(
  Iterable<Medicine> featured,
  Iterable<Medicine> ordinary,
) {
  final seen = <String>{};
  return [
    for (final item in [...featured, ...ordinary])
      if (seen.add(item.id)) item,
  ];
}

class PublishedNotices extends ConsumerWidget {
  const PublishedNotices({required this.placement, super.key});
  final String placement;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(offlineProvider)) return const SizedBox.shrink();
    final notices = ref.watch(publishedNoticesProvider).asData?.value;
    if (notices == null) return const SizedBox.shrink();
    final ui = V2.of(context);
    return Column(
      children: [
        for (final item in notices)
          if ((item.location == placement || item.location == 'GLOBAL') &&
              (item.title.isNotEmpty || item.body.isNotEmpty))
            Container(
              key: ValueKey('published-${item.id}'),
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ui.tint,
                borderRadius: V2.cardRadius,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    switch (item.level) {
                      'WARNING' || 'CRITICAL' => Icons.warning_amber_rounded,
                      'SUCCESS' => Icons.check_circle_outline,
                      _ => Icons.campaign_outlined,
                    },
                    color: item.level == 'CRITICAL'
                        ? Theme.of(context).colorScheme.error
                        : ui.action,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Directionality(
                      textDirection: DariStrings.isEnglish
                          ? TextDirection.ltr
                          : TextDirection.rtl,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (item.title.isNotEmpty)
                            Text(
                              item.title,
                              style: ui.text(14, weight: FontWeight.w700),
                            ),
                          if (item.body.isNotEmpty)
                            Text(item.body, style: ui.text(13)),
                          if (item.destination != null && item.label.isNotEmpty)
                            TextButton(
                              onPressed: () => openCustomerLocation(
                                context,
                                item.destination!,
                              ),
                              child: Text(item.label),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
