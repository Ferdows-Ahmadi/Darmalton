import 'package:flutter/foundation.dart';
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
    if (widget.medicine.detailImage.isNotEmpty) widget.medicine.detailImage,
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
    final images = urls.isEmpty ? [''] : urls;
    final statusInset = MediaQuery.paddingOf(context).top;
    return Column(
      children: [
        Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) => SizedBox(
                height:
                    (images.first.isEmpty
                        ? 151.0
                        : (constraints.maxWidth * .70).clamp(205.0, 342.0)) +
                    statusInset,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEBF1FF),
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
            PositionedDirectional(
              top: statusInset + 12,
              start: 16,
              child: V2DetailBackButton(onPressed: widget.onBack),
            ),
            PositionedDirectional(
              top: statusInset + 12,
              end: 16,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  V2DetailFavoriteButton(medicine: widget.medicine),
                  if (!kIsWeb &&
                      defaultTargetPlatform == TargetPlatform.android)
                    SharePackButton(medicine: widget.medicine),
                ],
              ),
            ),
          ],
        ),
        if (images.length > 1) ...[
          SizedBox(
            height: 44,
            child: Center(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var index = 0; index < images.length; index++)
                      Semantics(
                        selected: index == selected,
                        button: true,
                        label: DariStrings.t(
                          'تصویر ${v2Count(index + 1)}',
                          'Image ${index + 1}',
                        ),
                        child: InkWell(
                          onTap: () {
                            final duration = V2Motion.of(
                              context,
                              V2Motion.quick,
                            );
                            if (duration == Duration.zero) {
                              pages.jumpToPage(index);
                            } else {
                              pages.animateToPage(
                                index,
                                duration: duration,
                                curve: Curves.easeOut,
                              );
                            }
                          },
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: Center(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: index == selected
                                      ? V2.action
                                      : const Color(0xffa7b6d0),
                                ),
                                child: const SizedBox.square(dimension: 8),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Drawn geometry keeps the product platform sharp at every density.
class _MedicineDisplayPlatform extends CustomPainter {
  const _MedicineDisplayPlatform();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = Path()
      ..moveTo(0, h * .30)
      ..lineTo(0, h * .57)
      ..cubicTo(0, h * 1.1, w, h * 1.1, w, h * .57)
      ..lineTo(w, h * .30)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xffb5c8ee), Color(0xffedf3ff), Color(0xffc3d1ed)],
        ).createShader(Offset.zero & size),
    );
    final top = Rect.fromLTWH(0, 0, w, h * .68);
    canvas.drawOval(
      top,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xffedf3ff)],
        ).createShader(top),
    );
    canvas.drawOval(
      top.deflate(.5),
      Paint()
        ..color = const Color(0xfffafcff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_MedicineDisplayPlatform oldDelegate) => false;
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
    final provider = ResizeImage(CachedNetworkImageProvider(url), width: 960);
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
      color: const Color(0xFFEBF1FF),
      child: AnimatedSwitcher(
        duration: V2Motion.of(context, V2Motion.surface),
        switchInCurve: Curves.easeInOut,
        switchOutCurve: Curves.easeInOut,
        child: readyImage == null
            ? SizedBox.expand(
                key: ValueKey('empty-$readyUrl'),
                child: failed
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox.square(
                              dimension: 80,
                              child: PackFormIllustration(
                                form: widget.medicine.dosageForm,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              DariStrings.t(
                                'عکس این بسته در دسترس نیست',
                                'Exact pack photo unavailable',
                              ),
                              style: V2.text(13, color: V2.body),
                            ),
                          ],
                        ),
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
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xffd9e7ff),
                            Color(0xffedf3ff),
                            Color(0xffd6e4ff),
                          ],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      start: 24,
                      end: 24,
                      bottom: 9,
                      child: const SizedBox(
                        height: 38,
                        child: CustomPaint(
                          key: Key('detail-display-platform'),
                          painter: _MedicineDisplayPlatform(),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        30,
                        widget.statusInset + 34,
                        30,
                        27,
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
                  color: const Color(0xfff5f8ff),
                  border: Border.all(color: const Color(0xffe7edf8)),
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
      icon: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .84),
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.arrow_back_rounded, color: V2.ink, size: 21),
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
    super.key,
  });
  final Medicine family, selected;
  final ValueChanged<Medicine> onSelected;
  final bool enabled;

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
    final variants = family.variants;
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
                selectedColor: const Color(0xffe4eeff),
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
  int section = 0;
  bool originalShown = false;
  @override
  void didUpdateWidget(covariant V2ProductInformation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.medicine.id != widget.medicine.id) {
      originalShown = false;
      section = 0;
    }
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
    bool available(Map<String, String>? values) =>
        values == null ||
        ['en', 'fa'].any((lang) => values[lang]?.trim().isNotEmpty == true);
    final sections = [
      0,
      if (available(medicine.retail?.use)) 1,
      if (available(medicine.retail?.storage)) 2,
    ];
    final field = switch (section) {
      0 => medicine.retail?.description,
      1 => medicine.retail?.use,
      _ => medicine.retail?.storage,
    };
    final original = field == null
        ? switch (section) {
            0 => medicine.description,
            2 => medicine.storageInstructions,
            _ => '',
          }
        : field['en'] ?? '';
    final translated = field == null && section == 0
        ? medicine.descriptionDari
        : field?['fa'] ?? '';
    final missingTranslation =
        !DariStrings.isEnglish &&
        original.trim().isNotEmpty &&
        translated.trim().isEmpty;
    final content = DariStrings.isEnglish || originalShown
        ? original
        : translated;
    final body = missingTranslation && !originalShown
        ? 'محتوای دری برای این بخش موجود نیست.'
        : content.trim().isNotEmpty
        ? content
        : switch (section) {
            0 => DariStrings.t(
              'توضیحات تأییدشده برای این بسته موجود نیست.',
              'A verified description is unavailable for this pack.',
            ),
            1 => DariStrings.t(
              'روش مصرف و هشدارهای اختصاصی این محصول در کاتالوگ ثبت نشده است. مطابق نسخه یا راهنمای بسته مصرف کنید و برای مشوره با داکتر یا فارمسست تماس بگیرید.',
              'Product-specific directions and warnings are not supplied by this catalogue. Follow your prescription or package guidance and consult a doctor or pharmacist.',
            ),
            _ => DariStrings.t(
              'شرایط نگهداری برای این بسته ثبت نشده است. برچسپ بسته را ببینید.',
              'Storage information has not been supplied for this pack. Check its label.',
            ),
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final i in sections) ...[
          Material(
            color: Colors.white,
            child: InkWell(
              key: ValueKey('detail-info-$i'),
              onTap: () => setState(() {
                section = i == section ? -1 : i;
                originalShown = false;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Row(
                  children: [
                    Icon(icons[i], size: 17, color: V2.action),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        labels[i],
                        style: V2.text(
                          14,
                          color: V2.ink,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Icon(
                      i == section ? Icons.expand_less : Icons.expand_more,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: V2Motion.of(context, V2Motion.quick),
            alignment: Alignment.topCenter,
            child: i == section
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          body,
                          textDirection: searchTextDirection(
                            body,
                            Directionality.of(context),
                          ),
                          style: V2.text(13, color: V2.body, height: 1.5),
                        ),
                      ),
                      if (missingTranslation && original.trim().isNotEmpty)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton(
                            key: const Key('detail-show-original'),
                            onPressed: () =>
                                setState(() => originalShown = !originalShown),
                            child: Text(
                              originalShown
                                  ? 'پنهان کردن متن اصلی'
                                  : 'نمایش متن اصلی',
                            ),
                          ),
                        ),
                    ],
                  )
                : const SizedBox.shrink(),
          ),
          const Divider(height: 1, color: V2.line),
        ],
        const SizedBox(height: 18),
        Text(
          DariStrings.t('معلومات محصول', 'Product information'),
          style: V2.text(14, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 8),
        if (medicine.retail != null)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              DariStrings.t('مشخصات اصلی روی برچسپ', 'Original label details'),
              style: V2.text(13),
            ),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: SelectableText(
                  [
                    ...?medicine.retail?.ingredients,
                    medicine.genericName,
                    medicine.strength,
                    medicine.dosageForm,
                    medicine.packSize,
                  ].where((s) => s.trim().isNotEmpty).toSet().join('\n'),
                  textDirection: TextDirection.ltr,
                ),
              ),
            ],
          ),
        for (final pair in [
          (
            DariStrings.t('نام جنریک', 'Generic name'),
            medicine.displayGenericName,
          ),
          (
            DariStrings.t('تولیدکننده', 'Manufacturer'),
            medicine.displayManufacturer,
          ),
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
