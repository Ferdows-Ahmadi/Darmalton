import '../../core/product_photos.dart';
import '../../core/app_settings.dart';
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
import 'stitch_symbols.dart';
import 'product_card.dart' show pashtoPackMetadata;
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
        widget.medicine.isReviewShowcase &&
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
              style: V2.of(context).text(12),
            ),
          ],
        ),
      );
      if (path.isEmpty || path.endsWith('/static/medicine-fallback.svg')) {
        return fallback;
      }
      final fit = !full && samplePhoto && path == widget.medicine.detailImage
          ? BoxFit.cover
          : BoxFit.contain;
      return Consumer(
        builder: (context, ref, _) {
          final save = ref.watch(
            appSettingsProvider.select(
              (settings) => settings.value?.cacheThumbnails ?? true,
            ),
          );
          if (!save) {
            return Image.network(
              path,
              fit: fit,
              cacheWidth: full ? 1600 : 960,
              errorBuilder: (_, _, _) => fallback,
            );
          }
          return CachedNetworkImage(
            imageUrl: path,
            cacheManager: ProductPhotos.shared,
            fit: fit,
            memCacheWidth: full ? 1600 : 960,
            fadeInDuration: Duration.zero,
            fadeOutDuration: Duration.zero,
            placeholder: (_, _) =>
                const Center(child: CircularProgressIndicator()),
            errorWidget: (_, _, _) => fallback,
          );
        },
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
          icon: CircleAvatar(
            radius: 16,
            backgroundColor: V2.of(context).panel.withValues(alpha: .9),
            foregroundColor: V2.of(context).ink,
            child: Icon(
              next ? Icons.chevron_right : Icons.chevron_left,
              size: 18,
            ),
          ),
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            padding: EdgeInsets.zero,
          ),
        ),
      ),
    );
    return Padding(
      padding: V2.gutter,
      child: SizedBox(
        height: 264,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: ColoredBox(
            color: V2.of(context).ice,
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
                        color: V2.of(context).panel.withValues(alpha: .9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        child: Text(
                          DariStrings.t('تصویر محصول', 'Product image'),
                          style: V2
                              .of(context)
                              .text(10, weight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                if (valid)
                  PositionedDirectional(
                    top: 2,
                    end: 2,
                    child: IconButton(
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                        padding: EdgeInsets.zero,
                      ),
                      tooltip: DariStrings.t('بزرگ‌نمایی عکس', 'Enlarge image'),
                      onPressed: () => zoom(url),
                      icon: CircleAvatar(
                        radius: 16,
                        backgroundColor: V2
                            .of(context)
                            .panel
                            .withValues(alpha: .9),
                        foregroundColor: V2.of(context).ink,
                        child: const Icon(Icons.zoom_in, size: 17),
                      ),
                    ),
                  ),
                if (images.length > 1) ...[
                  arrow(next: false),
                  arrow(next: true),
                ],
                if (images.length > 1)
                  Positioned(
                    bottom: 2,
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
                                      : V2
                                            .of(context)
                                            .panel
                                            .withValues(alpha: .85),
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
    backgroundColor: V2.of(context).surface,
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
    icon: Icon(Icons.ios_share_rounded, color: V2.of(context).ink),
    onPressed: () async {
      final m = medicine;
      final lang = DariStrings.languageCode;
      final strength =
          m.retail?.label(m.retail!.strength, lang) ?? localizedPackStrength(m);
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
        r?.display(r.strength) ?? localizedPackStrength(m),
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
                  color: V2.of(context).surface,
                  border: Border.all(color: V2.of(context).line),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Row(
                  children: [
                    Icon(spec.$1, size: 17, color: V2.of(context).action),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spec.$2,
                            style: V2.text(
                              10,
                              color: V2.of(context).muted,
                              height: 1.2,
                            ),
                          ),
                          Text(
                            isolateMetadata(spec.$3),
                            style: V2
                                .of(context)
                                .text(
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
      icon: CircleAvatar(
        radius: 18,
        backgroundColor: V2.of(context).ice,
        foregroundColor: V2.of(context).ink,
        child: const Icon(StitchSymbols.chevronLeft, size: 20),
      ),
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
        child: CircleAvatar(
          key: ValueKey(active),
          radius: 18,
          backgroundColor: V2.of(context).ice,
          foregroundColor: active
              ? V2.of(context).favorite
              : V2.of(context).muted,
          child: Icon(
            active ? Icons.favorite_rounded : StitchSymbols.favorite,
            size: 20,
          ),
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

String detailDisplayMetadata(String raw) => DariStrings.isEnglish
    ? raw
    : DariStrings.isPashto
    ? pashtoPackMetadata(raw)
    : dariMedicineMetadata(raw);

String localizedPackStrength(Medicine item) => DariStrings.isEnglish
    ? item.strength.trim()
    : DariStrings.isPashto
    ? pashtoPackMetadata(item.strength)
    : dariMedicineStrength(item);

/// Choices carry exact server values. There is no clinical equivalence inference.
class V2VariantSelector extends StatelessWidget {
  const V2VariantSelector({
    required this.family,
    required this.selected,
    required this.onSelected,
    this.enabled = true,
    this.stitchGrid = false,
    this.live = true,
    super.key,
  });
  final Medicine family, selected;
  final ValueChanged<Medicine> onSelected;
  final bool enabled;
  final bool stitchGrid;
  final bool live;

  String _description(Medicine item) {
    final retail = item.retail;
    if (retail != null) {
      final language = DariStrings.languageCode;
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
      localizedPackStrength(item),
      pack,
      if (!pack.toLowerCase().contains(form.toLowerCase())) form,
    ].where(hasDetailMetadata).map(isolateMetadata).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final variants = selected.isReviewShowcase
        ? [
            ...family.variants.where((variant) => variant.inStock),
            ...family.variants.where((variant) => !variant.inStock),
          ]
        : family.variants;
    if (variants.length == 1) {
      final label = _description(selected);
      return Text(
        label.isEmpty ? selected.sku : label,
        textDirection: V2.readingDirection(context),
        style: V2.text(14, color: V2.of(context).body),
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
                    onPressed:
                        enabled &&
                            (!live || item.inStock) &&
                            item.id != selected.id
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
                        color: item.id == selected.id
                            ? V2.of(context).action
                            : V2.of(context).line,
                      ),
                      backgroundColor: item.id == selected.id
                          ? V2.of(context).tint
                          : V2.of(context).panel,
                      disabledBackgroundColor: item.id == selected.id
                          ? V2.of(context).tint
                          : V2.of(context).ice,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            optionLabel(item),
                            textDirection: V2.readingDirection(context),
                            style: V2.text(
                              11,
                              color: item.id == selected.id
                                  ? V2.of(context).deepTintInk
                                  : V2.of(context).ink,
                              weight: item.id == selected.id
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        if (!live)
                          const SizedBox.shrink()
                        else if (item.currentPrice case final amount?
                            when item.inStock)
                          Flexible(
                            child: Text(
                              formatV2Afn(amount, locale),
                              textAlign: TextAlign.end,
                              textDirection: V2.readingDirection(context),
                              style: V2.text(
                                10,
                                color: V2.of(context).action,
                                weight: FontWeight.w700,
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: Text(
                              item.pharmacyInStock
                                  ? DariStrings.pharmacyStock
                                  : DariStrings.t('ناموجود', 'Out of stock'),
                              textAlign: TextAlign.end,
                              textDirection: V2.readingDirection(context),
                              style: V2.text(10, color: V2.of(context).muted),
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
          textDirection: V2.readingDirection(context),
          style: V2.text(
            13,
            weight: FontWeight.w600,
            color: V2.of(context).ink,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 2,
          children: [
            for (final item in variants)
              ChoiceChip(
                key: ValueKey('variant-${item.id}'),
                label: Text(
                  optionLabel(item),
                  textDirection: V2.readingDirection(context),
                ),
                selectedColor: V2.of(context).tint,
                backgroundColor: V2.of(context).panel,
                side: BorderSide(
                  color: item.id == selected.id
                      ? V2.of(context).action
                      : V2.of(context).line,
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
  Widget build(BuildContext context) {
    Widget step(IconData icon, bool enabled) => CircleAvatar(
      radius: 18,
      backgroundColor: V2.of(context).ice,
      foregroundColor: enabled ? V2.of(context).ink : V2.of(context).muted,
      child: Icon(icon, size: 16),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('quantity-minus'),
          tooltip: DariStrings.t('کاهش تعداد', 'Decrease quantity'),
          onPressed: quantity > 1 && onChanged != null
              ? () => onChanged!(quantity - 1)
              : null,
          icon: step(StitchSymbols.remove, quantity > 1 && onChanged != null),
        ),
        AnimatedSwitcher(
          duration: V2Motion.of(context, V2Motion.quick),
          child: Text(
            v2Count(quantity),
            key: ValueKey(quantity),
            textDirection: V2.readingDirection(context),
            style: V2.of(context).text(14, weight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: const Key('quantity-plus'),
          tooltip: DariStrings.t('افزایش تعداد', 'Increase quantity'),
          onPressed: quantity < maximum && onChanged != null
              ? () => onChanged!(quantity + 1)
              : null,
          icon: step(
            StitchSymbols.add,
            quantity < maximum && onChanged != null,
          ),
        ),
      ],
    );
  }
}

class V2ProductInformation extends StatelessWidget {
  const V2ProductInformation({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) {
    final r = medicine.retail;
    final t = DariStrings.t;
    final lang = DariStrings.languageCode;
    final originals = <String>{};
    String pick(
      Map<String, String>? translations, [
      String original = '',
      String dari = '',
    ]) {
      final local = (translations?[lang] ?? (lang == 'fa' ? dari : '')).trim();
      final content = local.isNotEmpty
          ? local
          : (translations?['en'] ?? original).trim();
      if (lang != 'en' && local.isEmpty && content.isNotEmpty) {
        originals.add(content);
      }
      return content;
    }

    final seen = <String>{
      medicine.displayName.trim(),
      medicine.displayGenericName.trim(),
      medicine.displayManufacturer.trim(),
    };
    final fields = [
      (
        t('توضیحات محصول', 'Product description'),
        pick(r?.description, medicine.description, medicine.descriptionDari),
      ),
      (
        t('مواد مؤثره', 'Ingredients', pashto: 'فعال مواد'),
        (r?.ingredients ?? const <String>[]).join('، '),
      ),
      (t('نحوه مصرف عمومی', 'Directions on the label'), pick(r?.use)),
      (
        t('شرایط نگهداری', 'Storage conditions'),
        pick(r?.storage, medicine.storageInstructions),
      ),
    ].where((e) => e.$2.isNotEmpty && seen.add(e.$2)).toList();
    final p = V2.of(context);
    return Material(
      color: p.panel,
      shape: RoundedRectangleBorder(
        borderRadius: V2.cardRadius,
        side: BorderSide(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('detail-info-${medicine.id}'),
        shape: const Border(),
        collapsedShape: const Border(),
        iconColor: p.ink,
        collapsedIconColor: p.muted,
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        title: Text(
          t('معلومات بیشتر', 'Product information', pashto: 'د محصول معلومات'),
          textDirection: V2.readingDirection(context),
          style: p.text(14, color: p.ink, weight: FontWeight.w600),
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        children: [
          for (final f in fields) ...[
            Text(
              originals.contains(f.$2)
                  ? '${f.$1} · ${t("متن اصلی", "Original text", pashto: "اصلي متن")}'
                  : f.$1,
              textDirection: V2.readingDirection(context),
              style: p.text(12, color: p.muted, weight: FontWeight.w600),
            ),
            Text(
              f.$2,
              textDirection: searchTextDirection(
                f.$2,
                lang == 'en' ? TextDirection.ltr : TextDirection.rtl,
              ),
              style: p.text(14),
            ),
            const SizedBox(height: 10),
          ],
          PackSpecifications(medicine: medicine),
          Row(
            children: [
              Expanded(
                child: Text(
                  isolateMetadata(medicine.sku),
                  textDirection: V2.readingDirection(context),
                  style: p.text(12, color: p.muted),
                ),
              ),
              SharePackButton(medicine: medicine),
            ],
          ),
        ],
      ),
    );
  }
}
