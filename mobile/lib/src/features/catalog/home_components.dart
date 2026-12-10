import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart';
import 'home_category_presentation.dart';

abstract final class HomeStyle {
  static const ink = Color(0xFF103D49);
  static const accent = Color(0xFF00ADB5);
  static const line = Color(0xFFE7ECEF);
  static const muted = Color(0xFF7C8A99);
  static const radius = BorderRadius.all(Radius.circular(10));
  static const inset = EdgeInsets.symmetric(horizontal: 14);
}

class HomeSectionHeading extends StatelessWidget {
  const HomeSectionHeading(this.title, {this.onAll, super.key});
  final String title;
  final VoidCallback? onAll;
  @override
  Widget build(BuildContext context) => Padding(
    padding: HomeStyle.inset,
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              height: 1.4,
              fontWeight: FontWeight.w700,
              color: Color(0xFF18242C),
            ),
          ),
        ),
        if (onAll != null)
          TextButton(
            onPressed: onAll,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              minimumSize: const Size(48, 40),
              foregroundColor: HomeStyle.ink,
              textStyle: const TextStyle(
                fontFamily: 'Vazirmatn',
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(DariStrings.seeAll),
                const SizedBox(width: 2),
                const Icon(Icons.arrow_forward_ios, size: 10),
              ],
            ),
          ),
      ],
    ),
  );
}

class HomeCollectionBanner extends StatelessWidget {
  const HomeCollectionBanner({required this.medicine, super.key});
  final Medicine? medicine;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final height = constraints.maxWidth * .51 + (scale - 1) * 100;
        return Material(
          borderRadius: HomeStyle.radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('home-collection-banner'),
            onTap: () => context.push('/search'),
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Color(0xFFF4DDC0),
                    Color(0xFFFFF6E8),
                    Color(0xFFF9E8D4),
                  ],
                  begin: Alignment.bottomLeft,
                  end: Alignment.topRight,
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 53,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        12,
                        10,
                        0,
                        10,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DariStrings.t(
                              'دوا و مکمل،\nانتخاب آسان‌تر',
                              'Medicine & care,\neasier to find',
                            ),
                            style: const TextStyle(
                              fontSize: 20,
                              height: 1.35,
                              fontWeight: FontWeight.w700,
                              color: HomeStyle.ink,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            DariStrings.t(
                              'محصولات درملتون\nدر یک‌جا',
                              'Explore the\nDarmalton catalogue',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              height: 1.45,
                              color: HomeStyle.ink,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _CampaignCta(
                            DariStrings.t('مشاهده محصولات', 'Browse products'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 47,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 12, 2, 0),
                      child: SizedBox(
                        height: height,
                        child: medicine == null
                            ? const Icon(
                                Icons.local_pharmacy_outlined,
                                size: 64,
                                color: HomeStyle.accent,
                              )
                            : ClipRect(
                                child: ColorFiltered(
                                  colorFilter: const ColorFilter.mode(
                                    Color(0xFFFFEED7),
                                    BlendMode.multiply,
                                  ),
                                  child: MedicineImage(
                                    medicine: medicine!,
                                    backgroundColor: Colors.transparent,
                                    compactFallback: true,
                                    padding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CampaignCta extends StatelessWidget {
  const _CampaignCta(this.label, {this.secondary = false});
  final String label;
  final bool secondary;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: secondary ? Colors.white : HomeStyle.ink,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10,
                height: 1.4,
                fontWeight: FontWeight.w700,
                color: secondary ? const Color(0xFFD63860) : Colors.white,
              ),
            ),
          ),
          if (secondary) ...[
            const SizedBox(width: 8),
            const Icon(
              Icons.arrow_forward_ios,
              size: 11,
              color: Color(0xFFD63860),
            ),
          ],
        ],
      ),
    ),
  );
}

class HomeCategoryStrip extends StatelessWidget {
  const HomeCategoryStrip({required this.categories, super.key});
  final List<Category> categories;
  static const backgrounds = [
    Color(0xFFF1EDFF),
    Color(0xFFE2F7FF),
    Color(0xFFDEF8EB),
    Color(0xFFFFF0DF),
    Color(0xFFFFE9F0),
  ];
  static const inks = [
    Color(0xFF7960B5),
    Color(0xFF159BC8),
    Color(0xFF329B6C),
    Color(0xFFF19C48),
    Color(0xFFD8648E),
  ];
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
      return SizedBox(
        height: 52 + 34 * scale,
        child: ListView.separated(
          key: const Key('home-category-rail'),
          padding: HomeStyle.inset,
          scrollDirection: Axis.horizontal,
          itemCount: categories.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, index) {
            final category = categories[index];
            return SizedBox(
              width: (constraints.maxWidth - 60) / 5,
              child: InkWell(
                borderRadius: HomeStyle.radius,
                onTap: () => context.push(
                  Uri(
                    path: '/search',
                    queryParameters: {'category': category.slug},
                  ).toString(),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: backgrounds[index % 5],
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: category.imageUrl.isEmpty
                          ? Icon(
                              homeCategoryIcon(category.slug),
                              color: inks[index % 5],
                              size: 25,
                            )
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: CachedNetworkImage(
                                imageUrl: category.imageUrl,
                                fit: BoxFit.cover,
                                fadeInDuration: Duration.zero,
                                errorWidget: (_, _, _) => Icon(
                                  homeCategoryIcon(category.slug),
                                  color: inks[index % 5],
                                ),
                              ),
                            ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      homeCategoryLabel(category),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        height: 1.3,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF172B37),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );
}

class HomePrescriptionBanner extends StatelessWidget {
  const HomePrescriptionBanner({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        return Material(
          borderRadius: HomeStyle.radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('home-prescription-banner'),
            onTap: () => openCustomerLocation(context, '/prescription'),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxWidth * .37 + (scale - 1) * 100,
              ),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFFFFAFC1),
                            Color(0xFFFFDAE3),
                            Color(0xFFFFC3D2),
                          ],
                        ),
                      ),
                    ),
                  ),
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    bottom: 0,
                    width: constraints.maxWidth * .40,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => LinearGradient(
                        colors: const [
                          Colors.transparent,
                          Colors.black,
                          Colors.black,
                        ],
                        stops: const [0, .22, 1],
                        begin: Directionality.of(context) == TextDirection.rtl
                            ? Alignment.centerLeft
                            : Alignment.centerRight,
                        end: Directionality.of(context) == TextDirection.rtl
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                      ).createShader(rect),
                      child: Image.asset(
                        'assets/home/prescription-support.webp',
                        fit: BoxFit.cover,
                        alignment: const Alignment(.25, 0),
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      heightFactor: 1,
                      child: FractionallySizedBox(
                        widthFactor: .64,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DariStrings.t(
                                'ارسال نسخه',
                                'Prescription service',
                              ),
                              style: const TextStyle(
                                fontSize: 10,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFAE3153),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              DariStrings.t(
                                'نسخهٔ خود را بفرستید',
                                'Send your prescription',
                              ),
                              style: const TextStyle(
                                fontSize: 17,
                                height: 1.3,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF381825),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              DariStrings.t(
                                'برای بررسی توسط فارمسست',
                                'For pharmacist review',
                              ),
                              style: const TextStyle(
                                fontSize: 10,
                                height: 1.4,
                                color: Color(0xFF65404D),
                              ),
                            ),
                            const SizedBox(height: 8),
                            _CampaignCta(
                              DariStrings.t('ارسال نسخه', 'Send prescription'),
                              secondary: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class HomeLoadMessage extends StatelessWidget {
  const HomeLoadMessage({this.onRetry, this.empty = false, super.key});
  final VoidCallback? onRetry;
  final bool empty;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      child: Column(
        children: [
          Icon(
            empty ? Icons.inventory_2_outlined : Icons.cloud_off_outlined,
            color: HomeStyle.accent,
            size: 24,
          ),
          const SizedBox(height: 8),
          Text(
            empty
                ? DariStrings.t(
                    'هنوز محصولی برای نمایش نیست.',
                    'No products to show yet.',
                  )
                : DariStrings.t(
                    'دریافت معلومات ممکن نشد. دوباره تلاش کنید.',
                    'Unable to load this section. Please try again.',
                  ),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: HomeStyle.muted),
          ),
          if (onRetry != null)
            TextButton(onPressed: onRetry, child: Text(DariStrings.retry)),
        ],
      ),
    );
  }
}
