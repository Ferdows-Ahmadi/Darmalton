import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import 'home_components.dart';

class HomeBrands extends StatelessWidget {
  const HomeBrands({required this.manufacturers, super.key});
  final AsyncValue<List<ManufacturerOption>> manufacturers;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeading(DariStrings.t('برندها', 'Brands')),
        const SizedBox(height: 10),
        manufacturers.when(
          loading: () => const SizedBox(
            height: 70,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          ),
          error: (_, _) => const SizedBox.shrink(),
          data: (items) => items.isEmpty
              ? const SizedBox.shrink()
              : SizedBox(
                  height: 65 + MediaQuery.textScalerOf(context).scale(20),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: HomeStyle.inset,
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (_, index) {
                      final brand = items[index];
                      final name = DariStrings.localized(
                        brand.name,
                        brand.nameDari,
                        brand.namePashto,
                      );
                      final initials = brand.name
                          .split(RegExp(r'\s+'))
                          .where((s) => s.isNotEmpty)
                          .take(2)
                          .map((s) => s.characters.first)
                          .join();
                      return SizedBox(
                        width: 90,
                        child: InkWell(
                          onTap: () =>
                              context.push('/search?manufacturer=${brand.id}'),
                          child: Column(
                            children: [
                              Container(
                                height: 48,
                                width: 72,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  border: Border.all(color: HomeStyle.line),
                                  borderRadius: HomeStyle.radius,
                                ),
                                child: brand.logoUrl.isEmpty
                                    ? Text(
                                        initials,
                                        style: const TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w700,
                                          color: HomeStyle.ink,
                                        ),
                                      )
                                    : CachedNetworkImage(
                                        imageUrl: brand.logoUrl,
                                        fit: BoxFit.contain,
                                        errorWidget: (_, _, _) => const Icon(
                                          Icons.local_pharmacy_outlined,
                                          color: HomeStyle.accent,
                                        ),
                                      ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: HomeStyle.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    ),
  );
}

class HomeHealthArticles extends ConsumerWidget {
  const HomeHealthArticles({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeading(DariStrings.t('مقاله‌های سلامت', 'Health articles')),
        const SizedBox(height: 10),
        ref
            .watch(healthArticlesProvider)
            .when(
              loading: () => const SizedBox(
                height: 48,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              ),
              error: (_, _) => HomeLoadMessage(
                onRetry: () => ref.invalidate(healthArticlesProvider),
              ),
              data: (items) => items.isEmpty
                  ? Padding(
                      padding: HomeStyle.inset,
                      child: Text(
                        DariStrings.t(
                          'هنوز مقاله سلامت منتشر نشده است.',
                          'No health articles published yet.',
                        ),
                        style: const TextStyle(
                          fontSize: 12,
                          color: HomeStyle.muted,
                        ),
                      ),
                    )
                  : SizedBox(
                      height: 120 + MediaQuery.textScalerOf(context).scale(70),
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: HomeStyle.inset,
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 10),
                        itemBuilder: (_, i) => SizedBox(
                          width: 220,
                          child: InkWell(
                            onTap: () => context.push(
                              '/health-articles/${items[i].slug}',
                              extra: items[i],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 110,
                                  child: items[i].imageUrl.isEmpty
                                      ? const ColoredBox(
                                          color: Color(0xFFF2F5F7),
                                          child: Icon(
                                            Icons.article_outlined,
                                            color: HomeStyle.accent,
                                          ),
                                        )
                                      : ClipRRect(
                                          borderRadius: HomeStyle.radius,
                                          child: CachedNetworkImage(
                                            imageUrl: items[i].imageUrl,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, _, _) =>
                                                const Icon(
                                                  Icons.article_outlined,
                                                ),
                                          ),
                                        ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  items[i].displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: HomeStyle.ink,
                                  ),
                                ),
                                Text(
                                  items[i].displaySummary,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: HomeStyle.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
      ],
    ),
  );
}
