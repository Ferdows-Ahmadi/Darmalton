import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';

/// These are public department keys from Django's Medicine.ShopperCategory.
const stitchDepartments = <(String, String, String, String)>[
  ('medicines', 'cat-medicines', 'دواها', 'Medicines'),
  ('vitamins-supplements', 'cat-vitamins', 'ویتامین‌ها', 'Vitamins'),
  ('skin-care', 'cat-skin', 'مراقبت پوست', 'Skin care'),
  ('baby-care', 'cat-baby', 'مراقبت طفل', 'Baby care'),
  ('medical-devices', 'cat-equipment', 'تجهیزات طبی', 'Devices'),
  ('personal-care', 'cat-hygiene', 'مراقبت شخصی', 'Personal care'),
];

class DepartmentPhotos extends StatelessWidget {
  const DepartmentPhotos({this.onSelected, this.selected, super.key});
  final String? selected;
  final ValueChanged<String>? onSelected;
  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    final rows = [
      if (onSelected != null) ('', 'cat-medicines', 'همه', 'All'),
      ...stitchDepartments,
      if (onSelected == null)
        ('first-aid', 'cat-first-aid', 'کمک اولیه', 'First aid'),
      if (onSelected == null)
        ('oral-care', 'cat-oral', 'بهداشت دهان', 'Oral care'),
    ];
    final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
    final home = onSelected == null;
    final compact = home && scale <= 1.1;
    void open((String, String, String, String) department) {
      if (onSelected case final select?) {
        select(department.$1);
      } else if (department.$1 == 'first-aid' || department.$1 == 'oral-care') {
        context.push(
          Uri(
            path: '/search',
            queryParameters: {
              'query': DariStrings.tForLanguage(
                locale,
                department.$3,
                department.$4,
              ),
            },
          ).toString(),
        );
      } else {
        context.push('/search?shopper_category=${department.$1}');
      }
    }

    return SizedBox(
      height: compact
          ? 79
          : home
          ? 60 + 32 * scale
          : 56 + 30 * scale,
      child: Padding(
        padding: home ? V2.gutter : EdgeInsets.zero,
        child: ListView.separated(
          padding: home ? EdgeInsets.zero : V2.gutter,
          scrollDirection: Axis.horizontal,
          itemCount: rows.length,
          separatorBuilder: (_, _) => SizedBox(width: home ? 12 : 6),
          itemBuilder: (_, i) {
            final d = rows[i];
            final label = DariStrings.tForLanguage(locale, d.$3, d.$4);
            final style = V2.text(
              home ? 10 : 11,
              color: V2.ink,
              weight: FontWeight.w600,
              height: compact ? 1.5 : 1.25,
            );
            var width = 64 * scale.clamp(1.0, 1.6);
            if (compact) {
              final painter = TextPainter(
                text: TextSpan(text: label, style: style),
                textScaler: MediaQuery.textScalerOf(context),
                textDirection: Directionality.of(context),
                maxLines: 1,
              )..layout();
              width = painter.width.ceilToDouble().clamp(56, 150).toDouble();
              painter.dispose();
            }
            return Semantics(
              selected: selected == d.$1,
              button: true,
              child: InkWell(
                key: ValueKey('department-${d.$1}'),
                onTap: () => open(d),
                borderRadius: V2.cardRadius,
                child: SizedBox(
                  width: width,
                  child: Column(
                    children: [
                      Container(
                        width: home ? 56 : 52,
                        height: home ? 56 : 52,
                        padding: home
                            ? const EdgeInsets.all(6)
                            : EdgeInsets.zero,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: V2.ice,
                          border: Border.all(
                            color: selected == d.$1 ? V2.action : V2.line,
                            width: selected == d.$1 ? 2 : 1,
                          ),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/stitch/${d.$2}.webp',
                            fit: home ? BoxFit.contain : BoxFit.cover,
                            cacheWidth: 160,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        maxLines: compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: style,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class EditorialHero extends StatefulWidget {
  const EditorialHero({super.key});
  @override
  State<EditorialHero> createState() => _EditorialHeroState();
}

class _EditorialHeroState extends State<EditorialHero> {
  // Neutralize the color cast in each pale backdrop while retaining the
  // shading and color differences within the photograph.
  static const _photoWhiteBalance = {
    'home-family': ColorFilter.matrix([
      0.94, 0, 0, 0, 0, // Red
      0, 1, 0, 0, 0, // Green
      0, 0, 1.055, 0, 0, // Blue
      0, 0, 0, 1, 0, // Alpha
    ]),
  };

  final pages = PageController();
  int index = 0;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).languageCode;
    String t(String dari, String english) =>
        DariStrings.tForLanguage(locale, dari, english);
    final slides = [
      (
        'home-care-board',
        t('منتخب مراقبت روزانه', 'Daily essentials'),
        t(
          'مراقبت روزانه با آرامش و اصالت',
          'Everyday health and personal care',
        ),
        t(
          'سفارش آسان با بررسی فارمسست',
          'Shop for medicines and care products',
        ),
        t('خرید کنید', 'Shop now'),
        '/search',
      ),
      (
        'home-prescription',
        t('خدمات نسخه داکتر', 'Prescription service'),
        t('ارسال تصویر نسخه برای بررسی', 'Send a prescription for review'),
        t(
          'بررسی نسخه توسط فارمسست',
          'Your prescription is reviewed by a pharmacist',
        ),
        t('ارسال نسخه', 'Upload'),
        '/prescription',
      ),
      (
        'home-family',
        t('مراقبت خانواده', 'Family care'),
        t('مکمل‌ها و مراقبت روزانه', 'Supplements and daily care'),
        t('بسته‌های موجود را ببینید', 'Explore available packs'),
        t('مشاهده', 'Browse'),
        '/collections/daily-supplements',
      ),
    ];
    final scale = MediaQuery.textScalerOf(context).scale(15) / 15;
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    return Padding(
      padding: V2.gutter,
      child: SizedBox(
        key: const Key('stitch-hero-stage'),
        height: 176 + 185 * (scale - 1).clamp(0.0, 3.0),
        child: ClipRRect(
          borderRadius: V2.cardRadius,
          child: Stack(
            children: [
              PageView.builder(
                key: const Key('editorial-hero'),
                controller: pages,
                itemCount: slides.length,
                onPageChanged: (i) => setState(() => index = i),
                itemBuilder: (context, i) {
                  final s = slides[i];
                  final whiteBalance = _photoWhiteBalance[s.$1];
                  final photo = Image.asset(
                    'assets/stitch/${s.$1}.webp',
                    alignment: Alignment.center,
                    fit: BoxFit.cover,
                    cacheWidth: 960,
                    excludeFromSemantics: true,
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: SizedBox.expand(
                          // Keep the open side of the photograph behind the copy.
                          child: Transform.flip(
                            flipX: isLtr,
                            child: whiteBalance == null
                                ? photo
                                : ColorFiltered(
                                    colorFilter: whiteBalance,
                                    child: photo,
                                  ),
                          ),
                        ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor:
                              MediaQuery.sizeOf(context).width < 350 ||
                                  scale > 1.4
                              ? .80
                              : i == 0
                              ? .60
                              : .75,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: i == 1
                                        ? V2.tint
                                        : Colors.white.withValues(alpha: .95),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    child: Text(
                                      s.$2,
                                      style: V2.text(
                                        10,
                                        color: switch (i) {
                                          1 => V2.deepTintInk,
                                          2 => V2.ink,
                                          _ => V2.action,
                                        },
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.$3,
                                  maxLines: scale <= 1.1 ? 2 : 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(
                                    i == 0 ? 17 : 16,
                                    color: V2.ink,
                                    weight: FontWeight.bold,
                                    height: 1.375,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Expanded(
                                  child: Align(
                                    alignment: AlignmentDirectional.topStart,
                                    child: Text(
                                      s.$4,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: V2.text(
                                        11,
                                        color: V2.muted,
                                        height: 1.375,
                                      ),
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  iconAlignment: IconAlignment.end,
                                  onPressed: () => context.push(s.$6),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(64, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                    ),
                                    visualDensity: VisualDensity.standard,
                                    backgroundColor: i == 1
                                        ? V2.action
                                        : V2.ink,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    StitchSymbols.arrowForward,
                                    size: 14,
                                  ),
                                  label: Text(
                                    s.$5,
                                    style: V2.text(
                                      11,
                                      color: Colors.white,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 3; i++)
                        Container(
                          width: index == i ? 16 : 6,
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(
                            color: index == i
                                ? V2.ink
                                : V2.ink.withValues(alpha: .30),
                            borderRadius: BorderRadius.circular(5),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
