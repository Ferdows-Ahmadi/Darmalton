import 'motion.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/widgets.dart' show PackFormIllustration;
import '../../core/strings.dart';
import 'bidi.dart';
import 'medicine_metadata.dart';
import 'money.dart';
import 'tokens.dart';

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
    if (widget.medicine.detailImage.isNotEmpty) widget.medicine.detailImage,
    ...?widget.medicine.retail?.galleryUrls,
    if (widget.medicine.retail == null) ...widget.medicine.imageUrls,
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

  @override
  Widget build(BuildContext context) {
    final photos = urls;
    final images = photos.isEmpty ? [''] : photos;
    final url = images[selected.clamp(0, images.length - 1)];
    final valid =
        url.isNotEmpty && !url.endsWith('/static/medicine-fallback.svg');
    final samplePhoto =
        widget.medicine.reviewStandardCheckout &&
        widget.medicine.sku == 'REVIEW-SHOWCASE-PARA-500';
    Widget photo(String path, {bool full = false}) {
      final fallback = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 72,
              child: PackFormIllustration(form: widget.medicine.dosageForm),
            ),
            Text(
              DariStrings.t(
                'عکس این بسته در دسترس نیست',
                'Exact pack photo unavailable',
              ),
              style: V2.text(12),
            ),
          ],
        ),
      );
      if (path.isEmpty || path.endsWith('/static/medicine-fallback.svg')) {
        return fallback;
      }
      return CachedNetworkImage(
        imageUrl: path,
        fit: !full && samplePhoto && path == widget.medicine.detailImage
            ? BoxFit.cover
            : BoxFit.contain,
        memCacheWidth: full ? 1600 : 960,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
        errorWidget: (_, _, _) => fallback,
      );
    }

    void zoom(String path) => showDialog<void>(
      context: context,
      builder: (_) => _ProductLightbox(
        title: widget.medicine.displayName,
        photo: photo(path, full: true),
      ),
    );
    void step(int delta) => pages.animateToPage(
      (selected + delta) % images.length,
      duration: V2Motion.of(context, V2Motion.quick),
      curve: Curves.easeOut,
    );
    Widget arrow({required bool next}) => Align(
      alignment: next
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: IconButton(
          tooltip: next
              ? DariStrings.t('تصویر بعدی', 'Next image')
              : DariStrings.t('تصویر قبلی', 'Previous image'),
          onPressed: () => step(next ? 1 : -1),
          icon: Icon(next ? Icons.chevron_right : Icons.chevron_left, size: 19),
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: .9),
            foregroundColor: V2.ink,
          ),
        ),
      ),
    );
    return Padding(
      padding: V2.gutter,
      child: SizedBox(
        height: 240,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: V2.ice,
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  controller: pages,
                  itemCount: images.length,
                  onPageChanged: (i) => setState(() => selected = i),
                  itemBuilder: (_, i) => GestureDetector(
                    onTap:
                        images[i].isNotEmpty &&
                            !images[i].endsWith('/static/medicine-fallback.svg')
                        ? () => zoom(images[i])
                        : null,
                    child: photo(images[i]),
                  ),
                ),
                if (samplePhoto && valid)
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        child: Text(
                          DariStrings.t('تصویر محصول', 'Product image'),
                          style: V2.text(10, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                if (valid)
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: V2.ink,
                      ),
                      tooltip: DariStrings.t('بزرگ‌نمایی عکس', 'Enlarge image'),
                      onPressed: () => zoom(url),
                      icon: const Icon(Icons.zoom_in, size: 20),
                    ),
                  ),
                if (images.length > 1) ...[
                  arrow(next: false),
                  arrow(next: true),
                ],
                if (images.length > 1)
                  Positioned(
                    bottom: 6,
                    left: 8,
                    right: 8,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (int i = 0; i < images.length; i++)
                          InkWell(
                            onTap: () => pages.jumpToPage(i),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                                vertical: 8,
                              ),
                              child: AnimatedContainer(
                                duration: V2Motion.of(context, V2Motion.quick),
                                height: 6,
                                width: i == selected ? 20 : 6,
                                decoration: BoxDecoration(
                                  color: i == selected
                                      ? V2.action
                                      : Colors.white.withValues(alpha: .85),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductLightbox extends StatefulWidget {
  const _ProductLightbox({required this.title, required this.photo});
  final String title;
  final Widget photo;

  @override
  State<_ProductLightbox> createState() => _ProductLightboxState();
}

class _ProductLightboxState extends State<_ProductLightbox> {
  final transform = TransformationController();

  @override
  void dispose() {
    transform.dispose();
    super.dispose();
  }

  void zoom(double factor) {
    final scale = (transform.value.getMaxScaleOnAxis() * factor).clamp(
      1.0,
      5.0,
    );
    transform.value = Matrix4.diagonal3Values(scale, scale, 1);
  }

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    backgroundColor: V2.surface,
    child: SafeArea(
      child: Column(
        children: [
          AppBar(
            automaticallyImplyLeading: false,
            leading: const CloseButton(),
            title: Text(widget.title),
          ),
          Expanded(
            child: InteractiveViewer(
              transformationController: transform,
              maxScale: 5,
              child: SizedBox.expand(child: widget.photo),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: () => zoom(.8),
                tooltip: DariStrings.t('کوچک‌نمایی', 'Zoom out'),
                icon: const Icon(Icons.zoom_out),
              ),
              IconButton(
                onPressed: () => zoom(1.25),
                tooltip: DariStrings.t('بزرگ‌نمایی', 'Zoom in'),
                icon: const Icon(Icons.zoom_in),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class SharePackButton extends StatelessWidget {
  const SharePackButton({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: DariStrings.t('اشتراک‌گذاری بسته', 'Share pack'),
    icon: const Icon(Icons.ios_share_rounded, color: V2.ink),
    onPressed: () async {
      final m = medicine;
      final lang = DariStrings.isEnglish ? 'en' : 'fa';
      final strength =
          m.retail?.label(m.retail!.strength, lang) ??
          (DariStrings.isEnglish ? m.strength : dariMedicineStrength(m));
      final pack =
          m.retail?.label(m.retail!.pack, lang) ??
          detailDisplayMetadata(m.packSize);
      final copy = [
        m.displayName,
        strength,
        pack,
        m.displayManufacturer,
        m.sku,
      ].where(hasDetailMetadata).join(' · ');
      try {
        await const MethodChannel(
          'darmalton/share',
        ).invokeMethod<void>('pack', copy);
      } on PlatformException {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                DariStrings.t(
                  'اشتراک‌گذاری ممکن نشد.',
                  'Sharing is unavailable.',
                ),
              ),
            ),
          );
        }
      }
    },
  );
}

class PackSpecifications extends StatelessWidget {
  const PackSpecifications({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) {
    final m = medicine, r = m.retail;
    final specs = [
      (
        Icons.medication_outlined,
        DariStrings.t('شکل دوا', 'Form'),
        m.displayDosageForm,
      ),
      (
        Icons.science_outlined,
        DariStrings.t('قوت', 'Strength'),
        r?.display(r.strength) ??
            (DariStrings.isEnglish ? m.strength : dariMedicineStrength(m)),
      ),
      (
        Icons.inventory_2_outlined,
        DariStrings.t('اندازهٔ بسته', 'Pack size'),
        r?.display(r.pack) ?? detailDisplayMetadata(m.packSize),
      ),
    ].where((spec) => hasDetailMetadata(spec.$3)).toList();
    return LayoutBuilder(
      builder: (context, box) {
        final columns =
            MediaQuery.textScalerOf(context).scale(12) > 17 ||
                box.maxWidth < 248
            ? 1
            : 3;
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final spec in specs)
              Container(
                width: (box.maxWidth - 6 * (columns - 1)) / columns,
                padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 7, 7),
                decoration: BoxDecoration(
                  color: const Color(0xfffaf7f2),
                  border: Border.all(color: const Color(0xffe7e2d9)),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(spec.$1, size: 17, color: V2.action),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.$2,
                            style: V2.text(10, color: V2.muted, height: 1.2),
                          ),
                          Text(
                            isolateMetadata(spec.$3),
                            style: V2.text(
                              12,
                              weight: FontWeight.w700,
                              height: 1.28,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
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
      icon: const BackButtonIcon(),
    ),
  );
}

class V2DetailFavoriteButton extends ConsumerWidget {
  const V2DetailFavoriteButton({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(favoritesProvider);
    final active = saved.value?.contains(medicine.id) ?? false;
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
                await ref.read(favoritesProvider.notifier).toggleSku(medicine);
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
      icon: AnimatedSwitcher(
        duration: V2Motion.of(context, V2Motion.quick),
        child: Icon(
          active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(active),
          color: active ? V2.favorite : V2.ink,
          size: 21,
        ),
      ),
    );
  }
}

bool hasDetailMetadata(String value) =>
    value.trim().isNotEmpty &&
    !{
      'not recorded',
      'not specified',
      'not listed',
      'unknown',
      'n/a',
      '-',
      'ثبت نشده',
    }.contains(value.trim().toLowerCase());

String detailDisplayMetadata(String raw) =>
    DariStrings.isEnglish ? raw : dariMedicineMetadata(raw);

/// Choices carry exact server values. There is no clinical equivalence inference.
class V2VariantSelector extends StatelessWidget {
  const V2VariantSelector({
    required this.family,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    this.stitchGrid = false,
    super.key,
  });
  final Medicine family, selected;
  final ValueChanged<Medicine> onSelected;
  final bool enabled;
  final bool stitchGrid;

  String _description(Medicine item) {
    final retail = item.retail;
    if (retail != null) {
      final language = DariStrings.isEnglish ? 'en' : 'fa';
      final normalized = retail.label(retail.variantLabel, language);
      if (normalized.isNotEmpty) return isolateMetadata(normalized);
      return [
        retail.label(retail.strength, language),
        retail.label(retail.pack, language),
      ].where(hasDetailMetadata).map(isolateMetadata).join(' · ');
    }
    final pack = detailDisplayMetadata(item.packSize.trim());
    final form = detailDisplayMetadata(item.displayDosageForm.trim());
    return [
      DariStrings.isEnglish ? item.strength.trim() : dariMedicineStrength(item),
      pack,
      if (!pack.toLowerCase().contains(form.toLowerCase())) form,
    ].where(hasDetailMetadata).map(isolateMetadata).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final variants = selected.reviewStandardCheckout
        ? [
            ...family.variants.where((variant) => variant.inStock),
            ...family.variants.where((variant) => !variant.inStock),
          ]
        : family.variants;
    if (variants.length == 1) {
      final label = _description(selected);
      return Text(
        label.isEmpty ? selected.sku : label,
        style: V2.text(14, color: V2.body),
      );
    }

    final descriptions = {
      for (final item in variants) item.id: _description(item),
    };
    final counts = <String, int>{};
    for (final description in descriptions.values) {
      counts[description] = (counts[description] ?? 0) + 1;
    }
    String optionLabel(Medicine item) {
      final text = descriptions[item.id]!;
      if (text.isNotEmpty && counts[text] == 1) return text;
      final sku = isolateMetadata(item.sku.isEmpty ? item.id : item.sku);
      return text.isEmpty ? sku : '$text · $sku';
    }

    if (stitchGrid) {
      final locale = Localizations.localeOf(context).languageCode;
      return LayoutBuilder(
        builder: (context, bounds) {
          final narrow =
              bounds.maxWidth < 300 ||
              MediaQuery.textScalerOf(context).scale(12) > 17;
          final width = narrow ? bounds.maxWidth : (bounds.maxWidth - 8) / 2;
          return Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in variants)
                SizedBox(
                  width: width,
                  child: OutlinedButton(
                    key: ValueKey('variant-${item.id}'),
                    onPressed: enabled && item.inStock && item.id != selected.id
                        ? () => onSelected(item)
                        : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 40),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: BorderSide(
                        color: item.id == selected.id ? V2.action : V2.line,
                      ),
                      backgroundColor: item.id == selected.id
                          ? V2.tint
                          : Colors.white,
                      disabledBackgroundColor: item.id == selected.id
                          ? V2.tint
                          : V2.ice,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            optionLabel(item),
                            style: V2.text(
                              11,
                              color: item.id == selected.id
                                  ? V2.deepTintInk
                                  : V2.ink,
                              weight: item.id == selected.id
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (item.currentPrice case final amount?
                            when item.inStock)
                          Flexible(
                            child: Text(
                              formatV2Afn(amount, locale),
                              textAlign: TextAlign.end,
                              style: V2.text(
                                10,
                                color: V2.action,
                                weight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              DariStrings.t('ناموجود', 'Out of stock'),
                              textAlign: TextAlign.end,
                              style: V2.text(10, color: V2.muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          DariStrings.t('قوت و بسته‌بندی', 'Strength and pack'),
          style: V2.text(13, weight: FontWeight.w600, color: V2.ink),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 2,
          children: [
            for (final item in variants)
              ChoiceChip(
                key: ValueKey('variant-${item.id}'),
                label: Text(optionLabel(item)),
                selectedColor: const Color(0xfff7dfce),
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: item.id == selected.id ? V2.action : V2.line,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(11),
                ),
                selected: item.id == selected.id,
                showCheckmark: false,
                onSelected: enabled
                    ? (choose) {
                        if (choose) onSelected(item);
                      }
                    : null,
              ),
          ],
        ),
      ],
    );
  }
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
  int? section;
  bool originalShown = false;

  @override
  void didUpdateWidget(covariant V2ProductInformation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.medicine.id != widget.medicine.id) {
      section = null;
      originalShown = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final medicine = widget.medicine;
    final retail = medicine.retail;
    final t = DariStrings.t;
    final english = DariStrings.isEnglish;
    final sections = [
      (
        0,
        t('توضیحات محصول', 'Product description'),
        retail?.description,
        medicine.description,
        medicine.descriptionDari,
      ),
      (
        3,
        t('مواد مؤثره و شرکت سازنده', 'Ingredients and manufacturer'),
        null,
        '',
        '',
      ),
      (1, t('نحوه مصرف عمومی', 'Directions on the label'), retail?.use, '', ''),
      (
        4,
        t('هشدارها و موارد منع مصرف', 'Warnings and contraindications'),
        null,
        '',
        '',
      ),
      (5, t('عوارض جانبی احتمالی', 'Possible side effects'), null, '', ''),
      (
        2,
        t('شرایط نگهداری', 'Storage conditions'),
        retail?.storage,
        medicine.storageInstructions,
        '',
      ),
    ];

    Widget sectionBody(
      int id,
      Map<String, String>? translations,
      String fallbackOriginal,
      String fallbackDari,
    ) {
      final original = (translations?['en'] ?? fallbackOriginal).trim();
      final dari = (translations?['fa'] ?? fallbackDari).trim();
      final hasOriginal = !english && dari.isEmpty && original.isNotEmpty;
      final value = english || originalShown ? original : dari;
      final body = value.isNotEmpty
          ? value
          : hasOriginal
          ? 'محتوای دری برای این بخش موجود نیست.'
          : t(
              'معلومات اختصاصی این بسته در کاتالوگ موجود نیست. برچسپ بسته را ببینید.',
              'Pack-specific information is unavailable in the catalogue. See the package label.',
            );
      return Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (id == 3) ...[
              for (final entry in [
                ...(retail?.ingredients ?? const <String>[]),
                medicine.displayGenericName,
                medicine.displayManufacturer,
              ].where((text) => text.trim().isNotEmpty).toSet())
                Text(
                  isolateMetadata(entry),
                  style: V2.text(13, color: V2.body),
                ),
              const SizedBox(height: 8),
              PackSpecifications(medicine: medicine),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isolateMetadata(medicine.sku),
                      style: V2.text(11, color: V2.muted),
                    ),
                  ),
                  SharePackButton(medicine: medicine),
                ],
              ),
            ] else ...[
              Text(
                body,
                textDirection: searchTextDirection(
                  body,
                  Directionality.of(context),
                ),
                style: V2.text(13, color: V2.body, height: 1.5),
              ),
              if (hasOriginal)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const Key('detail-show-original'),
                    onPressed: () =>
                        setState(() => originalShown = !originalShown),
                    child: Text(
                      originalShown ? 'پنهان کردن متن اصلی' : 'نمایش متن اصلی',
                    ),
                  ),
                ),
            ],
          ],
        ),
      );
    }

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: V2.cardRadius,
        side: BorderSide(color: V2.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (id, title, translations, fallbackOriginal, fallbackDari)
              in sections) ...[
            if (id != 0) const Divider(height: 1),
            Semantics(
              expanded: id == section,
              child: InkWell(
                key: ValueKey('detail-info-$id'),
                onTap: () => setState(() {
                  section = id == section ? null : id;
                  originalShown = false;
                }),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 42),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: V2.text(
                            12,
                            color: V2.ink,
                            weight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        id == section ? Icons.expand_less : Icons.expand_more,
                        size: 18,
                        color: V2.muted,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (id == section)
              sectionBody(id, translations, fallbackOriginal, fallbackDari),
          ],
        ],
      ),
    );
  }
}
