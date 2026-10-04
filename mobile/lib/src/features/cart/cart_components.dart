import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_settings.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';

// Cart-only semantic surfaces; identical roles in every locale.
abstract final class CartColors {
  static const aqua = Color(0xFFE8F3F4);
  static const information = Color(0xFFEEF6F7);
  static const prescription = Color(0xFF87551F);
  static const prescriptionSurface = Color(0xFFF9EAD9);
  static const destructive = Color(0xFFA95050);
  static const destructiveSurface = Color(0xFFF8EEEE);
  static const totalSurface = Color(0xFFF0F7F7);
  static const imageSurface = Color(0xFFF3F6F2);
}

String cartCount(int value) => DariStrings.isEnglish
    ? '$value'
    : '$value'.replaceAllMapped(
        RegExp('[0-9]'),
        (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
      );

// Same approved lexical display aliases as Home. Never change SKU data or
// translate clinical instructions. Strength ratios, amounts and packs survive.
const _aliases = {
  'tablet': 'قرص',
  'tablets': 'قرص',
  'capsule': 'کپسول',
  'capsules': 'کپسول',
  'bottle': 'بوتل',
  'bottles': 'بوتل',
  'syrup': 'شربت',
  'syrups': 'شربت',
  'suspension': 'سوسپانسیون',
  'suspensions': 'سوسپانسیون',
  'powder': 'پودر',
  'powders': 'پودر',
  'retail': 'پرچون',
  'pack': 'بسته',
  'packs': 'بسته',
  'sachet': 'ساشه',
  'sachets': 'ساشه',
  'drop': 'قطره',
  'drops': 'قطره',
  'vial': 'ویال',
  'vials': 'ویال',
  'ampoule': 'آمپول',
  'ampoules': 'آمپول',
  'injection': 'آمپول',
  'infusion': 'انفیوژن',
  'mg': 'میلی‌گرام',
  'g': 'گرام',
  'ml': 'میلی‌لیتر',
};
String cartMetadata(String raw) => DariStrings.isEnglish
    ? raw
    : raw
          .replaceAll(
            RegExp(r'retail\s+packs?', caseSensitive: false),
            'بستهٔ پرچون',
          )
          .replaceAll(
            RegExp(r'chewable\s+tablets?', caseSensitive: false),
            'قرص جویدنی',
          )
          .replaceAll(RegExp(r'w/v', caseSensitive: false), 'وزن/حجم')
          .replaceAllMapped(RegExp(r'(\d)(?=[A-Za-z])'), (m) => '${m[1]} ')
          .replaceAllMapped(
            RegExp('[A-Za-z]+'),
            (m) => _aliases[m[0]!.toLowerCase()] ?? m[0]!,
          )
          .replaceAllMapped(
            RegExp('[0-9]'),
            (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
          );

class CartTitle extends ConsumerWidget {
  const CartTitle({required this.busy, required this.onClear, super.key});
  final ValueListenable<bool> busy;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Localizations.localeOf(context);
    final count = ref.watch(
      cartProvider.select((value) => value.value?.items.length ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DariStrings.t(
                  'سبد خرید شما (${cartCount(count)})',
                  'Your cart ($count)',
                ),
                style: V2.text(20, weight: FontWeight.w700, color: V2.ink),
                maxLines: 2,
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: busy,
              builder: (_, working, _) => TextButton.icon(
                key: const ValueKey('cart-clear-all'),
                onPressed: working || count == 0 ? null : onClear,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  foregroundColor: CartColors.destructive,
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: Text(
                  DariStrings.t('پاک کردن همه', 'Clear all'),
                  style: V2.text(
                    11,
                    weight: FontWeight.w600,
                    color: CartColors.destructive,
                  ),
                ),
              ),
            ),
          ],
        ),
        Text(
          DariStrings.t(
            'پیش از نهایی‌سازی سفارش، محصولات خود را بررسی کنید.',
            'Review your items before checkout.',
          ),
          style: V2.text(12, color: V2.muted),
        ),
      ],
    );
  }
}

class CartLineCard extends StatelessWidget {
  const CartLineCard({
    required this.item,
    this.busy,
    this.enabled = true,
    this.onDecrease,
    this.onIncrease,
    this.onRemove,
    super.key,
  });
  final CartItem item;
  final ValueListenable<bool>? busy;
  final bool enabled;
  final VoidCallback? onDecrease, onIncrease, onRemove;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final medicine = item.medicine;
    final form = DariStrings.isEnglish || medicine.dosageFormDari.isEmpty
        ? medicine.dosageForm
        : medicine.dosageFormDari;
    final metadata = [
      medicine.strength,
      form,
    ].where((s) => s.trim().isNotEmpty).map(cartMetadata).join(' · ');
    return DecoratedBox(
      key: ValueKey('cart-row-${item.id}'),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: V2.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _CartImage(medicine: medicine),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 42),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medicine.displayName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(
                                15,
                                weight: FontWeight.w700,
                                color: V2.ink,
                                height: 1.25,
                              ),
                            ),
                            if (metadata.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  metadata,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(
                                    11,
                                    color: V2.muted,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            if (medicine.packSize.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  cartMetadata(medicine.packSize),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(
                                    11,
                                    color: V2.muted,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      PositionedDirectional(
                        top: 0,
                        end: 0,
                        child: _GuardedAction(
                          busy: busy,
                          enabled: enabled,
                          builder: (active) => CartPress(
                            key: ValueKey('remove-${item.id}'),
                            onPressed: active ? onRemove : null,
                            label: DariStrings.t('حذف', 'Remove'),
                            radius: 99,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                color: CartColors.destructiveSurface,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: CartColors.destructive,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (medicine.prescriptionRequired)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: CartColors.prescriptionSurface,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.description_outlined,
                                size: 14,
                                color: CartColors.prescription,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  DariStrings.t(
                                    'نیاز به نسخه',
                                    'Prescription required',
                                  ),
                                  style: V2.text(
                                    10,
                                    weight: FontWeight.w600,
                                    color: CartColors.prescription,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 7),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final stepper = _GuardedAction(
                        busy: busy,
                        enabled: enabled,
                        builder: (active) => _Quantity(
                          item: item,
                          onDecrease: active ? onDecrease : null,
                          onIncrease: active ? onIncrease : null,
                        ),
                      );
                      final price = _LinePrice(item: item);
                      if (constraints.maxWidth < 210 ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.3) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: price,
                            ),
                            const SizedBox(height: 6),
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: stepper,
                            ),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          stepper,
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: price,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartImage extends ConsumerWidget {
  const _CartImage({required this.medicine});
  final Medicine medicine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cache = ref.watch(
      appSettingsProvider.select(
        (value) => value.value?.cacheThumbnails ?? true,
      ),
    );
    final url = medicine.imageUrl;
    Widget fallback() => Center(
      child: Text(
        DariStrings.t('تصویر موجود نیست', 'Image unavailable'),
        textAlign: TextAlign.center,
        style: V2.text(9, color: V2.muted),
      ),
    );
    final missing =
        url.isEmpty || url.endsWith('/static/medicine-fallback.svg');
    return Semantics(
      image: true,
      label: medicine.displayName,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: SizedBox(
          width: 76,
          height: 88,
          child: ColoredBox(
            color: CartColors.imageSurface,
            child: Padding(
              padding: const EdgeInsets.all(3),
              child: missing
                  ? fallback()
                  : cache
                  ? CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.contain,
                      memCacheWidth: 300,
                      maxWidthDiskCache: 600,
                      fadeInDuration: Duration.zero,
                      placeholder: (_, _) => const SizedBox.shrink(),
                      errorWidget: (_, _, _) => fallback(),
                    )
                  : Image.network(
                      url,
                      fit: BoxFit.contain,
                      cacheWidth: 300,
                      errorBuilder: (_, _, _) => fallback(),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GuardedAction extends StatelessWidget {
  const _GuardedAction({
    required this.busy,
    required this.enabled,
    required this.builder,
  });
  final ValueListenable<bool>? busy;
  final bool enabled;
  final Widget Function(bool) builder;
  @override
  Widget build(BuildContext context) => busy == null
      ? builder(enabled)
      : ValueListenableBuilder<bool>(
          valueListenable: busy!,
          builder: (_, value, _) => builder(enabled && !value),
        );
}

class _Quantity extends StatelessWidget {
  const _Quantity({required this.item, this.onDecrease, this.onIncrease});
  final CartItem item;
  final VoidCallback? onDecrease, onIncrease;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: CartColors.aqua,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CartPress(
            key: ValueKey('minus-${item.id}'),
            onPressed: onDecrease,
            label: DariStrings.t('کاهش تعداد', 'Decrease quantity'),
            radius: 99,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.remove,
                size: 21,
                color: onDecrease == null ? V2.muted : V2.action,
              ),
            ),
          ),
          SizedBox(
            width: 26,
            child: CartNumber(
              value: cartCount(item.quantity),
              milliseconds: 180,
              style: V2.text(14, weight: FontWeight.w600, color: V2.ink),
              textAlign: TextAlign.center,
            ),
          ),
          CartPress(
            key: ValueKey('plus-${item.id}'),
            onPressed: onIncrease,
            label: DariStrings.t('افزایش تعداد', 'Increase quantity'),
            radius: 99,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.add,
                size: 21,
                color: onIncrease == null ? V2.muted : V2.action,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _LinePrice extends StatelessWidget {
  const _LinePrice({required this.item});
  final CartItem item;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      CartNumber(
        value: item.lineTotal == null || item.unitPrice == null
            ? DariStrings.t('قیمت موجود نیست', 'Price unavailable')
            : formatV2Afn(
                item.lineTotal!,
                (DariStrings.isEnglish ? 'en' : 'fa'),
              ),
        style: V2.text(15, weight: FontWeight.w700, color: V2.ink),
        textAlign: TextAlign.end,
      ),
      if (item.quantity > 1 && item.unitPrice != null)
        CartNumber(
          value: DariStrings.t(
            'هر عدد ${formatV2Afn(item.unitPrice!, (DariStrings.isEnglish ? 'en' : 'fa'))}',
            '${formatV2Afn(item.unitPrice!, 'en')} each',
          ),
          style: V2.text(10, color: V2.muted),
          textAlign: TextAlign.end,
        ),
    ],
  );
}

class CartFooter extends ConsumerWidget {
  const CartFooter({required this.busy, super.key});
  final ValueListenable<bool> busy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Localizations.localeOf(context);
    final summary = ref.watch(
      cartProvider.select(
        (value) => (
          value.value?.subtotal ?? '0.00',
          value.value?.items.length ?? 0,
          value.hasError,
          value.value?.items.any(
                (item) => item.lineTotal == null || item.unitPrice == null,
              ) ??
              true,
        ),
      ),
    );
    final amount = summary.$4
        ? DariStrings.t('قیمت موجود نیست', 'Price unavailable')
        : formatV2Afn(summary.$1, DariStrings.isEnglish ? 'en' : 'fa');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.$3 || summary.$4)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    DariStrings.t(
                      'سبد نیاز به بازخوانی دارد.',
                      'Your cart needs refreshing.',
                    ),
                    style: V2.text(12),
                  ),
                ),
                TextButton(
                  onPressed: ref.read(cartProvider.notifier).refresh,
                  child: Text(DariStrings.retry),
                ),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: CartColors.information,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.local_shipping_outlined,
                size: 27,
                color: V2.action,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      DariStrings.t(
                        'هزینه ارسال هنگام پرداخت محاسبه می‌شود',
                        'Delivery calculated at checkout',
                      ),
                      style: V2.text(
                        12,
                        weight: FontWeight.w600,
                        color: V2.ink,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DariStrings.t(
                        'بر اساس موقعیت شما و مجموع سفارش',
                        'Based on your location and order total.',
                      ),
                      style: V2.text(10.5, color: V2.muted, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: V2.line),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                DariStrings.t('خلاصه سفارش', 'Order summary'),
                style: V2.text(18, weight: FontWeight.w700, color: V2.ink),
              ),
              const SizedBox(height: 8),
              _SummaryLine(
                label: DariStrings.t(
                  'محصولات (${cartCount(summary.$2)})',
                  'Items (${summary.$2})',
                ),
                value: amount,
              ),
              const SizedBox(height: 7),
              _SummaryLine(
                label: DariStrings.t('هزینه ارسال', 'Delivery fee'),
                value: '—',
              ),
              const Divider(height: 22, color: V2.line),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: CartColors.totalSurface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: _SummaryLine(
                  label: DariStrings.t('مجموع', 'Total'),
                  value: amount,
                  strong: true,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ValueListenableBuilder<bool>(
          valueListenable: busy,
          builder: (_, working, _) => CartPress(
            key: const ValueKey('cart-checkout'),
            onPressed: working || summary.$2 == 0 || summary.$3 || summary.$4
                ? null
                : () => context.push('/checkout'),
            label: DariStrings.t('ادامه به پرداخت', 'Proceed to checkout'),
            radius: 18,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: V2.action,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                textDirection: TextDirection.ltr,
                children: [
                  Flexible(
                    child: Text(
                      DariStrings.t('ادامه به پرداخت', 'Proceed to checkout'),
                      textAlign: TextAlign.center,
                      style: V2.text(
                        14,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    textDirection: TextDirection.ltr,
                    color: Colors.white,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({
    required this.label,
    required this.value,
    this.strong = false,
  });
  final String label, value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          label,
          style: V2.text(
            strong ? 17 : 13,
            weight: strong ? FontWeight.w700 : FontWeight.w400,
            color: strong ? V2.action : V2.muted,
          ),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: CartNumber(
          value: value,
          style: V2.text(
            strong ? 19 : 13,
            weight: strong ? FontWeight.w700 : FontWeight.w400,
            color: strong ? V2.action : V2.muted,
          ),
          textAlign: TextAlign.end,
        ),
      ),
    ],
  );
}

class CartNumber extends StatelessWidget {
  const CartNumber({
    required this.value,
    required this.style,
    this.milliseconds = 220,
    this.textAlign = TextAlign.start,
    super.key,
  });
  final String value;
  final TextStyle style;
  final int milliseconds;
  final TextAlign textAlign;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: V2Motion.of(context, Duration(milliseconds: milliseconds)),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (current, previous) => Stack(
      alignment: textAlign == TextAlign.center
          ? Alignment.center
          : AlignmentDirectional.centerEnd,
      children: [...previous, ?current],
    ),
    child: Text(
      value,
      key: ValueKey(value),
      style: style,
      textAlign: textAlign,
    ),
  );
}

class CartPress extends StatefulWidget {
  const CartPress({
    required this.child,
    required this.onPressed,
    required this.label,
    this.radius = 12,
    super.key,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final String label;
  final double radius;
  @override
  State<CartPress> createState() => _CartPressState();
}

class _CartPressState extends State<CartPress> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onPressed != null,
    label: widget.label,
    child: Tooltip(
      message: widget.label,
      child: AnimatedScale(
        scale: pressed ? .98 : 1,
        duration: V2Motion.of(context, const Duration(milliseconds: 120)),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(widget.radius),
            onTap: widget.onPressed,
            onHighlightChanged: (value) => setState(() => pressed = value),
            child: widget.child,
          ),
        ),
      ),
    ),
  );
}

class CartEmptyState extends StatelessWidget {
  const CartEmptyState({required this.onDiscover, super.key});
  final VoidCallback onDiscover;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: CartColors.information,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.shopping_cart_outlined,
                  size: 32,
                  color: V2.action,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                DariStrings.t('سبد خرید شما خالی است', 'Your cart is empty'),
                textAlign: TextAlign.center,
                style: V2.text(19, weight: FontWeight.w700, color: V2.ink),
              ),
              const SizedBox(height: 6),
              Text(
                DariStrings.t(
                  'محصول مورد نیازتان را پیدا کنید و به سبد بیفزایید.',
                  'Find the products you need and add them to your cart.',
                ),
                textAlign: TextAlign.center,
                style: V2.text(13, color: V2.muted),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: onDiscover,
                child: Text(DariStrings.t('مشاهده محصولات', 'Browse products')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
