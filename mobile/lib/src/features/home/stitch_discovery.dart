import 'package:flutter/material.dart';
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
    ];
    final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
    return SizedBox(
      height: 56 + 30 * scale,
      child: ListView.separated(
        padding: V2.gutter,
        scrollDirection: Axis.horizontal,
        itemCount: rows.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final d = rows[i];
          return Semantics(
            selected: selected == d.$1,
            button: true,
            child: InkWell(
              key: ValueKey('department-${d.$1}'),
              onTap: () => onSelected != null
                  ? onSelected!(d.$1)
                  : context.push('/search?shopper_category=${d.$1}'),
              borderRadius: V2.cardRadius,
              child: SizedBox(
                width: 64 * scale.clamp(1.0, 1.6),
                child: Column(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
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
                          fit: BoxFit.cover,
                          cacheWidth: 160,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DariStrings.tForLanguage(locale, d.$3, d.$4),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: V2.text(
                        11,
                        color: V2.ink,
                        weight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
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
        'home-care',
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
    return Padding(
      padding: V2.gutter,
      child: SizedBox(
        height: 176 + 120 * (scale - 1).clamp(0.0, 3.0),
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
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: SizedBox.expand(
                          child: Image.asset(
                            'assets/stitch/${s.$1}.webp',
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.cover,
                            cacheWidth: 960,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                      if (i == 0 &&
                          Directionality.of(context) == TextDirection.ltr)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: .64,
                            heightFactor: 1,
                            child: ColoredBox(
                              color: V2.surface.withValues(alpha: .84),
                            ),
                          ),
                        ),
                      if (i != 0)
                        ColoredBox(color: V2.surface.withValues(alpha: .72)),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor:
                              MediaQuery.sizeOf(context).width < 350 ||
                                  scale > 1.4
                              ? .80
                              : .64,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .94),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 1,
                                    ),
                                    child: Text(
                                      s.$2,
                                      style: V2.text(
                                        10,
                                        color: V2.action,
                                        weight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  s.$3,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(
                                    17,
                                    color: V2.ink,
                                    weight: FontWeight.bold,
                                    height: 1.26,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Flexible(
                                  child: Text(
                                    s.$4,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: V2.text(
                                      11,
                                      color: V2.body,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FilledButton.icon(
                                  onPressed: () => context.push(s.$6),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(64, 32),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    backgroundColor: i == 0
                                        ? V2.ink
                                        : V2.action,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    Icons.arrow_forward,
                                    size: 14,
                                  ),
                                  label: Text(
                                    s.$5,
                                    style: V2.text(
                                      11,
                                      color: Colors.white,
                                      weight: FontWeight.w700,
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
                bottom: 5,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 3; i++)
                        Container(
                          width: index == i ? 14 : 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          decoration: BoxDecoration(
                            color: index == i
                                ? V2.action
                                : V2.muted.withValues(alpha: .45),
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
