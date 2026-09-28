import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import 'product_system.dart';
import 'tokens.dart';
import 'money.dart';

class V2ProductCard extends ConsumerStatefulWidget {
  const V2ProductCard({required this.medicine, this.live = true, super.key});
  final Medicine medicine;
  final bool live;
  @override
  ConsumerState<V2ProductCard> createState() => _V2ProductCardState();
}

class _V2ProductCardState extends ConsumerState<V2ProductCard> {
  bool busy = false, added = false;
  Future<void> add() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ref.read(cartProvider.notifier).add(widget.medicine);
      if (!mounted) return;
      setState(() => added = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          showCloseIcon: true,
          content: Text(
            DariStrings.t('محصول به سبد اضافه شد.', 'Product added to cart.'),
          ),
          action: SnackBarAction(
            label: DariStrings.t('مشاهده سبد', 'View cart'),
            onPressed: () => context.push('/cart'),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              DariStrings.t(
                'افزودن ممکن نشد. موجودی را بررسی و دوباره تلاش کنید.',
                'Could not add this item. Check availability and try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.medicine;
    final live = widget.live && !ref.watch(offlineProvider);
    final canAdd =
        live &&
        m.variants.length == 1 &&
        !m.prescriptionRequired &&
        m.inStock &&
        m.price != null;
    final large = MediaQuery.textScalerOf(context).scale(14) > 18;
    return LayoutBuilder(
      builder: (context, box) {
        final ownPriceRow =
            large || _priceNeedsRow(context, m, live, box.maxWidth - 20);
        return Material(
          color: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: V2.cardRadius,
            side: BorderSide(color: V2.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/medicines/${m.id}'),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 1.5,
                    child: Stack(
                      children: [
                        Positioned.fill(child: V2ProductImage(medicine: m)),
                        PositionedDirectional(
                          end: 0,
                          top: 0,
                          child: V2FavoriteButton(medicine: m),
                        ),
                      ],
                    ),
                  ),
                  if (m.variants.any((v) => v.prescriptionRequired)) ...[
                    const SizedBox(height: 4),
                    const V2PrescriptionBadge(),
                  ],
                  const SizedBox(height: 5),
                  Text(
                    m.displayName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: V2.text(
                      14,
                      weight: FontWeight.w600,
                      color: V2.ink,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    familyMetadata(m),
                    textAlign: TextAlign.start,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: V2.text(12, color: V2.muted),
                  ),
                  const SizedBox(height: 2),
                  if (ownPriceRow) ...[
                    Text(
                      m.variants.length > 1
                          ? DariStrings.t('انتخاب گزینه', 'Choose variant')
                          : live && m.price != null
                          ? formatV2Afn(
                              m.price!,
                              Localizations.localeOf(context).languageCode,
                            )
                          : DariStrings.t(
                              'قیمت زنده ناموجود',
                              'Price unavailable',
                            ),
                      style: V2.text(
                        large ? 16 : 15,
                        weight: FontWeight.w700,
                        color: V2.ink,
                        height: large ? 1.5 : 1.3,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(child: _stock(m, live)),
                        _action(m, canAdd),
                      ],
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                m.variants.length > 1
                                    ? DariStrings.t(
                                        'انتخاب گزینه',
                                        'Choose variant',
                                      )
                                    : live && m.price != null
                                    ? formatV2Afn(
                                        m.price!,
                                        Localizations.localeOf(
                                          context,
                                        ).languageCode,
                                      )
                                    : DariStrings.t(
                                        'قیمت زنده ناموجود',
                                        'Price unavailable',
                                      ),
                                style: V2.text(
                                  15,
                                  weight: FontWeight.w700,
                                  color: V2.ink,
                                  height: 1.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              _stock(m, live),
                            ],
                          ),
                        ),
                        _action(m, canAdd),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _stock(Medicine m, bool live) => Text(
    !live
        ? DariStrings.t('برای موجودی وصل شوید', 'Connect for availability')
        : m.variants.any((v) => v.inStock)
        ? DariStrings.t('موجود در انبار', 'In stock')
        : DariStrings.unavailable,
    style: V2.text(12, color: live && m.inStock ? V2.success : V2.muted),
  );

  Widget _action(Medicine m, bool canAdd) => IconButton(
    key: ValueKey('home-add-${m.id}'),
    tooltip: canAdd
        ? DariStrings.t('افزودن به سبد', 'Add to cart')
        : DariStrings.t('مشاهده محصول', 'View product'),
    style: IconButton.styleFrom(
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.all(8),
      backgroundColor: Colors.transparent,
      foregroundColor: V2.action,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    onPressed: busy
        ? null
        : canAdd
        ? add
        : () => context.push('/medicines/${m.id}'),
    icon: Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: canAdd ? const Color(0xFFE1F2F2) : V2.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: Icon(
                added
                    ? Icons.check_rounded
                    : canAdd
                    ? Icons.add_shopping_cart_outlined
                    : Icons.arrow_forward,
                key: ValueKey(added),
                size: 18,
              ),
            ),
    ),
  );
}

bool _priceNeedsRow(BuildContext context, Medicine m, bool live, double inner) {
  if (m.variants.length > 1) return true;
  if (!live || m.price == null) return false;
  final painter = TextPainter(
    text: TextSpan(
      text: formatV2Afn(m.price!, Localizations.localeOf(context).languageCode),
      style: DefaultTextStyle.of(
        context,
      ).style.merge(V2.text(15, weight: FontWeight.w700, height: 1.3)),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final needsRow = painter.width > inner - 48;
  painter.dispose();
  return needsRow;
}

// Measure real localized copy with the OS scaler; long prices/offline labels
// must grow the card rather than clipping or reducing the user's font size.
double v2ProductHeight(
  BuildContext context,
  double width,
  List<Medicine> items, {
  bool live = true,
}) {
  final scaler = MediaQuery.textScalerOf(context);
  final large = scaler.scale(14) > 18;
  final inner = width - 20;
  double measure(String text, TextStyle style, double available, {int? lines}) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: lines,
    )..layout(maxWidth: available);
    final result = painter.height;
    painter.dispose();
    return result;
  }

  double height = 0;
  for (final m in items) {
    final name = measure(
      m.displayName,
      V2.text(14, weight: FontWeight.w600, height: 1.4),
      inner,
      lines: 2,
    );
    final metadata = measure(familyMetadata(m), V2.text(12), inner, lines: 1);
    final ownPriceRow = large || _priceNeedsRow(context, m, live, inner);
    final price = measure(
      m.variants.length > 1
          ? DariStrings.t('انتخاب گزینه', 'Choose variant')
          : live && m.price != null
          ? formatV2Afn(m.price!, Localizations.localeOf(context).languageCode)
          : DariStrings.t('قیمت زنده ناموجود', 'Price unavailable'),
      V2.text(
        large ? 16 : 15,
        weight: FontWeight.w700,
        height: large ? 1.5 : 1.3,
      ),
      ownPriceRow ? inner : inner - 48,
    );
    final stock = measure(
      !live
          ? DariStrings.t('برای موجودی وصل شوید', 'Connect for availability')
          : m.variants.any((v) => v.inStock)
          ? DariStrings.t('موجود در انبار', 'In stock')
          : DariStrings.unavailable,
      V2.text(12),
      inner - 48,
    );
    height = math.max(
      height,
      // Allow native font ascent/line rounding and Material touch-target
      // expansion beyond paragraph metrics (observed on Android at 320dp).
      28 +
          inner / 1.5 +
          (m.variants.any((v) => v.prescriptionRequired)
              ? 12 +
                    measure(
                      '▤ ${DariStrings.t('نیاز به نسخه', 'Prescription required')}',
                      V2.text(11, height: 1.3),
                      inner - 12,
                    )
              : 0) +
          5 +
          name +
          2 +
          metadata +
          2 +
          (ownPriceRow
              ? price + math.max(stock, 48)
              : math.max(price + 2 + stock, 48)),
    );
  }
  return height;
}

class V2ProductRail extends ConsumerWidget {
  const V2ProductRail({required this.items, this.live = true, super.key});
  final List<Medicine> items;
  final bool live;
  @override
  Widget build(BuildContext context, WidgetRef ref) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final width = scale > 1.2
          ? (c.maxWidth - 40) / 1.35
          : (c.maxWidth - 42) / 2;
      return SizedBox(
        height: v2ProductHeight(
          context,
          width,
          items,
          live: live && !ref.watch(offlineProvider),
        ),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: V2.gutter,
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => SizedBox(
            width: width,
            child: V2ProductCard(medicine: items[i], live: live),
          ),
        ),
      );
    },
  );
}
