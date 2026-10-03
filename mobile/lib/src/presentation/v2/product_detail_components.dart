import 'dart:ui' show ImageFilter;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart' show MedicineImage;
import '../../core/strings.dart';
import 'bidi.dart';
import 'tokens.dart';
import 'motion.dart';

String v2Count(int value) => DariStrings.isEnglish
    ? '$value'
    : '$value'.replaceAllMapped(
        RegExp('[0-9]'),
        (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
      );

class V2ProductGallery extends StatefulWidget {
  const V2ProductGallery({
    required this.medicine,
    required this.family,
    required this.onBack,
    super.key,
  });
  final Medicine medicine, family;
  final VoidCallback onBack;
  @override
  State<V2ProductGallery> createState() => _V2ProductGalleryState();
}

class _V2ProductGalleryState extends State<V2ProductGallery> {
  final pages = PageController();
  int selected = 0;
  List<String> get urls => {
    if (widget.medicine.imageUrl.isNotEmpty) widget.medicine.imageUrl,
    ...widget.medicine.imageUrls,
  }.toList();
  @override
  void didUpdateWidget(covariant V2ProductGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.medicine.id != widget.medicine.id) {
      selected = 0;
      if (pages.hasClients) pages.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  Widget picture(String url) => Semantics(
    image: true,
    label: widget.medicine.displayName,
    child: MedicineImage(
      medicine: Medicine.fromJson({
        ...widget.medicine.toJson(),
        'image_url': url,
      }),
      padding: EdgeInsets.zero,
      compactFallback: true,
      backgroundColor: const Color(0xFFF7F9F8),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final images = urls.isEmpty ? [''] : urls;
    final statusInset = MediaQuery.paddingOf(context).top;
    return Column(
      children: [
        Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                height: constraints.maxWidth / 1.18 + statusInset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F2F1),
                    borderRadius: BorderRadius.zero,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.zero,
                    child: PageView.builder(
                      controller: pages,
                      itemCount: images.length,
                      onPageChanged: (index) =>
                          setState(() => selected = index),
                      itemBuilder: (_, index) => _DetailHeroArtwork(
                        url: images[index],
                        medicine: widget.medicine,
                        statusInset: statusInset,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: statusInset + 12,
              left: 16,
              child: V2DetailBackButton(onPressed: widget.onBack),
            ),
            Positioned(
              top: statusInset + 12,
              right: 16,
              child: _DetailFavoriteButton(medicine: widget.family),
            ),
          ],
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) => Semantics(
                selected: index == selected,
                label: DariStrings.t(
                  'تصویر ${v2Count(index + 1)}',
                  'Image ${index + 1}',
                ),
                button: true,
                child: InkWell(
                  onTap: () => pages.animateToPage(
                    index,
                    duration: V2Motion.of(context, V2Motion.surface),
                    curve: Curves.easeOut,
                  ),
                  child: Container(
                    width: 58,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: index == selected ? V2.action : V2.line,
                      ),
                    ),
                    child: ExcludeSemantics(child: picture(images[index])),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Both layers share one decoded exact-SKU image and enter together.
class _DetailHeroArtwork extends StatefulWidget {
  const _DetailHeroArtwork({
    required this.url,
    required this.medicine,
    required this.statusInset,
  });
  final String url;
  final Medicine medicine;
  final double statusInset;
  @override
  State<_DetailHeroArtwork> createState() => _DetailHeroArtworkState();
}

class _DetailHeroArtworkState extends State<_DetailHeroArtwork> {
  ImageProvider? readyImage;
  String? readyUrl;
  int request = 0;
  bool started = false;
  bool failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      started = true;
      load();
    }
  }

  @override
  void didUpdateWidget(covariant _DetailHeroArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) load();
  }

  Future<void> load() async {
    final generation = ++request;
    final url = widget.url;
    if (url.isEmpty || url.endsWith('/static/medicine-fallback.svg')) {
      readyImage = null;
      readyUrl = url;
      failed = true;
      return;
    }
    final provider = ResizeImage(CachedNetworkImageProvider(url), width: 1000);
    var imageFailed = false;
    await precacheImage(
      provider,
      context,
      onError: (_, _) => imageFailed = true,
    );
    if (!mounted || request != generation) return;
    setState(() {
      failed = imageFailed;
      readyImage = imageFailed ? null : provider;
      readyUrl = url;
    });
  }

  @override
  Widget build(BuildContext context) => ClipRect(
    child: ColoredBox(
      color: const Color(0xFFE8F2F1),
      child: AnimatedSwitcher(
        duration: V2Motion.of(context, V2Motion.surface),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        child: readyImage == null
            ? SizedBox.expand(
                key: ValueKey('empty-$readyUrl'),
                child: failed
                    ? MedicineImage(
                        medicine: Medicine.fromJson({
                          ...widget.medicine.toJson(),
                          'image_url': '',
                        }),
                        compactFallback: true,
                      )
                    : const Center(child: CircularProgressIndicator()),
              )
            : Semantics(
                key: ValueKey('hero-$readyUrl'),
                image: true,
                label: widget.medicine.displayName,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ExcludeSemantics(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: Transform.scale(
                          scale: 1.35,
                          child: Image(
                            key: const Key('detail-ambient-image'),
                            image: readyImage!,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xA8EDF8F7), Color(0x80FFFFFF)],
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        widget.statusInset + 8,
                        16,
                        16,
                      ),
                      child: Image(
                        key: const Key('detail-sharp-image'),
                        image: readyImage!,
                        fit: BoxFit.contain,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );
}

class V2DetailBackButton extends StatelessWidget {
  const V2DetailBackButton({required this.onPressed, super.key});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: IconButton(
      tooltip: DariStrings.t('بازگشت', 'Back'),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
      ),
      icon: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .84),
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.arrow_back_rounded,
          textDirection: TextDirection.ltr,
          color: V2.ink,
          size: 21,
        ),
      ),
    ),
  );
}

class _DetailFavoriteButton extends ConsumerWidget {
  const _DetailFavoriteButton({required this.medicine});
  final Medicine medicine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(favoritesProvider);
    final ids = medicine.variants.map((m) => m.id).toSet()..add(medicine.id);
    final active = saved.value?.any(ids.contains) ?? false;
    return IconButton(
      key: const Key('detail-favorite'),
      tooltip: DariStrings.t(
        active ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
        active ? 'Remove from favorites' : 'Add to favorites',
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: EdgeInsets.zero,
      ),
      onPressed: saved.hasValue
          ? () async {
              try {
                await ref
                    .read(favoritesProvider.notifier)
                    .toggleFamily(medicine);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        DariStrings.t(
                          'ذخیره نشد. دوباره تلاش کنید.',
                          'Could not save. Please retry.',
                        ),
                      ),
                    ),
                  );
                }
              }
            }
          : null,
      icon: AnimatedContainer(
        duration: V2Motion.of(context, V2Motion.surface),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .88),
          shape: BoxShape.circle,
        ),
        child: AnimatedSwitcher(
          duration: V2Motion.of(context, V2Motion.quick),
          child: Icon(
            active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(active),
            color: active ? V2.favorite : V2.ink,
            size: 22,
          ),
        ),
      ),
    );
  }
}

String detailDisplayMetadata(String raw) {
  if (DariStrings.isEnglish) return raw;
  const aliases = {
    'tablet': 'قرص',
    'tablets': 'قرص',
    'capsule': 'کپسول',
    'capsules': 'کپسول',
    'bottle': 'بوتل',
    'bottles': 'بوتل',
    'syrup': 'شربت',
    'suspension': 'سوسپانسیون',
    'powder': 'پودر',
    'pack': 'بسته',
    'packs': 'بسته',
    'sachet': 'ساشه',
    'sachets': 'ساشه',
    'drop': 'قطره',
    'drops': 'قطره',
    'vial': 'ویال',
    'vials': 'ویال',
    'injection': 'آمپول',
    'ampoule': 'آمپول',
    'ampoules': 'آمپول',
    'mg': 'میلی‌گرام',
    'ml': 'میلی‌لیتر',
    'g': 'گرام',
  };
  return raw
      .replaceAllMapped(RegExp(r'(\d)(?=[A-Za-z])'), (m) => '${m[1]} ')
      .replaceAllMapped(
        RegExp(r'[A-Za-z]+'),
        (m) => aliases[m[0]!.toLowerCase()] ?? m[0]!,
      )
      .replaceAllMapped(
        RegExp(r'[0-9]'),
        (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
      );
}

/// Choices carry exact server values. There is no clinical equivalence inference.
class V2VariantSelector extends StatelessWidget {
  const V2VariantSelector({
    required this.family,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    super.key,
  });
  final Medicine family, selected;
  final ValueChanged<Medicine> onSelected;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final strengths = family.variants.map((m) => m.strength).toSet().toList();
    final packs = family.variants
        .where((m) => m.strength == selected.strength)
        .toList();
    Widget heading(String text, IconData icon) => Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: V2.text(
              13,
              weight: FontWeight.w600,
              color: V2.ink,
              height: 1.25,
            ),
          ),
        ),
        Icon(icon, size: 20, color: V2.action),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(
          DariStrings.t('قدرت / دوز', 'Strength / dosage'),
          Icons.medication_outlined,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, box) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final strength in strengths)
                SizedBox(
                  width: strengths.length == 2
                      ? (box.maxWidth - 8) / 2
                      : box.maxWidth,
                  child: _DetailChoice(
                    key: ValueKey('strength-$strength'),
                    label: strength.isEmpty
                        ? DariStrings.t('ثبت نشده', 'Not specified')
                        : detailDisplayMetadata(strength),
                    selected: selected.strength == strength,
                    onTap: enabled
                        ? () => onSelected(
                            family.variants.firstWhere(
                              (m) => m.strength == strength,
                            ),
                          )
                        : null,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        heading(
          DariStrings.t('شکل / بسته‌بندی', 'Form / pack'),
          Icons.inventory_2_outlined,
        ),
        const SizedBox(height: 8),
        for (final item in packs)
          Padding(
            padding: const EdgeInsets.only(bottom: 0),
            child: _DetailChoice(
              key: ValueKey('variant-${item.id}'),
              label: [
                item.displayDosageForm,
                detailDisplayMetadata(item.packSize),
                if (packs
                        .where(
                          (m) =>
                              m.dosageForm == item.dosageForm &&
                              m.packSize == item.packSize,
                        )
                        .length >
                    1)
                  item.sku,
              ].where((s) => s.isNotEmpty).map(isolateMetadata).join(' · '),
              selected: selected.id == item.id,
              onTap: enabled ? () => onSelected(item) : null,
            ),
          ),
      ],
    );
  }
}

class _DetailChoice extends StatelessWidget {
  const _DetailChoice({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: V2Motion.of(context, V2Motion.surface),
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFFEAF7F7) : Colors.white,
            border: Border.all(
              color: selected ? V2.brand : V2.line,
              width: selected ? 1.2 : 1,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: V2.text(
                    14,
                    weight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? V2.action : V2.muted,
                  ),
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                const Icon(Icons.check_circle, color: V2.action, size: 20),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class V2QuantitySelector extends StatelessWidget {
  const V2QuantitySelector({
    required this.quantity,
    required this.maximum,
    required this.onChanged,
    super.key,
  });
  final int quantity, maximum;
  final ValueChanged<int>? onChanged;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: V2.surface,
      borderRadius: BorderRadius.circular(28),
      border: Border.all(color: V2.line),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('quantity-minus'),
          tooltip: DariStrings.t('کاهش تعداد', 'Decrease quantity'),
          onPressed: quantity > 1 && onChanged != null
              ? () => onChanged!(quantity - 1)
              : null,
          icon: const Icon(Icons.remove, size: 19),
        ),
        AnimatedSwitcher(
          duration: V2Motion.of(context, V2Motion.quick),
          child: Text(
            v2Count(quantity),
            key: ValueKey(quantity),
            style: V2.text(16, weight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: const Key('quantity-plus'),
          tooltip: DariStrings.t('افزایش تعداد', 'Increase quantity'),
          onPressed: quantity < maximum && onChanged != null
              ? () => onChanged!(quantity + 1)
              : null,
          icon: const Icon(Icons.add, size: 19),
        ),
      ],
    ),
  );
}

class V2ProductInformation extends StatefulWidget {
  const V2ProductInformation({required this.medicine, super.key});
  final Medicine medicine;
  @override
  State<V2ProductInformation> createState() => _V2ProductInformationState();
}

class _V2ProductInformationState extends State<V2ProductInformation> {
  int section = 0;
  bool originalShown = false;
  @override
  void didUpdateWidget(covariant V2ProductInformation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.medicine.id != widget.medicine.id) originalShown = false;
  }

  @override
  Widget build(BuildContext context) {
    final medicine = widget.medicine;
    final labels = [
      DariStrings.t('توضیحات', 'Description'),
      DariStrings.t('روش مصرف', 'Use'),
      DariStrings.t('نگهداری', 'Storage'),
    ];
    final icons = [
      Icons.description_outlined,
      Icons.medication_outlined,
      Icons.shield_outlined,
    ];
    final original = section == 0
        ? medicine.description
        : medicine.storageInstructions;
    // The API exposes description_dari, but no localized storage field.
    final missingTranslation =
        !DariStrings.isEnglish &&
        (section == 2 ||
            (section == 0 && medicine.descriptionDari.trim().isEmpty));
    final body = missingTranslation && !originalShown
        ? 'محتوای دری برای این بخش موجود نیست.'
        : switch (section) {
            0 =>
              (DariStrings.isEnglish || originalShown
                          ? medicine.description
                          : medicine.descriptionDari)
                      .isNotEmpty
                  ? (DariStrings.isEnglish || originalShown
                        ? medicine.description
                        : medicine.descriptionDari)
                  : DariStrings.t(
                      'توضیحات این محصول در کاتالوگ ثبت نشده است.',
                      'This catalogue does not supply a product description.',
                    ),
            1 => DariStrings.t(
              'روش مصرف و هشدارهای اختصاصی این محصول در کاتالوگ ثبت نشده است. مطابق نسخه یا راهنمای بسته مصرف کنید و برای مشوره با داکتر یا فارمسست تماس بگیرید.',
              'Product-specific directions and warnings are not supplied by this catalogue. Follow your prescription or package guidance and consult a doctor or pharmacist.',
            ),
            _ =>
              medicine.storageInstructions.isNotEmpty
                  ? medicine.storageInstructions
                  : DariStrings.t(
                      'شرایط نگهداری در کاتالوگ ثبت نشده است.',
                      'Storage instructions are not supplied by this catalogue.',
                    ),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: V2.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Semantics(
                    selected: section == i,
                    button: true,
                    child: InkWell(
                      key: ValueKey('detail-info-$i'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() {
                        section = i;
                        originalShown = false;
                      }),
                      child: AnimatedContainer(
                        duration: V2Motion.of(context, V2Motion.surface),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 3,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: section == i
                              ? Colors.white
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: section == i ? V2.line : Colors.transparent,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              icons[i],
                              size: 19,
                              color: section == i ? V2.action : V2.muted,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              labels[i],
                              textAlign: TextAlign.center,
                              style: V2.text(
                                11,
                                weight: FontWeight.w600,
                                color: section == i ? V2.action : V2.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: V2Motion.of(context, V2Motion.surface),
          child: Align(
            key: ValueKey('$section-${medicine.id}-$originalShown'),
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              body,
              textDirection: searchTextDirection(
                body,
                Directionality.of(context),
              ),
              style: V2.text(13, color: V2.muted, height: 1.6),
            ),
          ),
        ),
        if (missingTranslation && original.trim().isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const Key('detail-show-original'),
              onPressed: () => setState(() => originalShown = !originalShown),
              child: Text(
                originalShown ? 'پنهان کردن متن اصلی' : 'نمایش متن اصلی',
              ),
            ),
          ),
        const SizedBox(height: 18),
        Text(
          DariStrings.t('معلومات محصول', 'Product information'),
          style: V2.text(14, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 8),
        for (final pair in [
          (DariStrings.t('نام جنریک', 'Generic name'), medicine.genericName),
          (DariStrings.t('تولیدکننده', 'Manufacturer'), medicine.manufacturer),
          (DariStrings.t('کود محصول', 'SKU'), medicine.sku),
        ])
          if (pair.$2.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Wrap(
                spacing: 12,
                children: [
                  Text(pair.$1, style: V2.text(12, color: V2.muted)),
                  Text(isolateMetadata(pair.$2), style: V2.text(13)),
                ],
              ),
            ),
      ],
    );
  }
}
