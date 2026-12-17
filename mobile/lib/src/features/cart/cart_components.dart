import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart' show MedicineImage;
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/guest_session.dart';
import '../../core/strings.dart';
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';

// Cart-only semantic surfaces; identical roles in every locale.
abstract final class CartColors {
  static const aqua = V2.ice;
  static const information = V2.tint;
  static const prescription = V2.action;
  static const prescriptionSurface = V2.tint;
  static const destructive = V2.danger;
  static const destructiveSurface = V2.ice;
  static const totalSurface = V2.surface;
  static const imageSurface = V2.ice;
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
            DariStrings.translate('بستهٔ پرچون'),
          )
          .replaceAll(
            RegExp(r'chewable\s+tablets?', caseSensitive: false),
            DariStrings.translate('قرص جویدنی'),
          )
          .replaceAll(RegExp(r'w/v', caseSensitive: false), 'وزن/حجم')
          .replaceAllMapped(RegExp(r'(\d)(?=[A-Za-z])'), (m) => '${m[1]} ')
          .replaceAllMapped(
            RegExp('[A-Za-z]+'),
            (m) =>
                DariStrings.translate(_aliases[m[0]!.toLowerCase()] ?? m[0]!),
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
    final packs = ref.watch(
      cartProvider.select(
        (v) => v.value?.items.fold<int>(0, (n, i) => n + i.quantity) ?? 0,
      ),
    );
    return Row(
      children: [
        IconButton(
          key: const Key('cart-back'),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () {
            final r = GoRouter.maybeOf(context);
            if (r == null) {
              Navigator.maybePop(context);
            } else if (r.canPop()) {
              r.pop();
            } else {
              r.go('/catalogue');
            }
          },
          icon: const Icon(Icons.arrow_back_rounded, size: 22),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                DariStrings.t(
                  'سبد خرید شما (${cartCount(count)})',
                  'Your cart ($count)',
                  pashto: 'ستاسو ټوکرۍ (${cartCount(count)})',
                ),
                textDirection: V2.readingDirection(context),
                style: V2.text(
                  17,
                  color: V2.of(context).ink,
                  weight: FontWeight.w700,
                  height: 1.2,
                ),
              ),
              Text(
                DariStrings.t(
                  '${cartCount(count)} نوع محصول · ${cartCount(packs)} بسته',
                  '$count ${count == 1 ? "product" : "products"} · $packs ${packs == 1 ? "pack" : "packs"}',
                  pashto: '${cartCount(count)} توکي · ${cartCount(packs)} بستې',
                ),
                textDirection: V2.readingDirection(context),
                style: V2.text(11, color: V2.of(context).muted, height: 1.25),
              ),
            ],
          ),
        ),
        ValueListenableBuilder<bool>(
          valueListenable: busy,
          builder: (_, working, _) => IconButton(
            key: const ValueKey('cart-clear-all'),
            tooltip: DariStrings.t('پاک کردن همه', 'Clear all'),
            onPressed: working || count == 0 ? null : onClear,
            icon: const Icon(Icons.delete_outline_rounded, size: 22),
          ),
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
    this.saved = false,
    this.onFavorite,
    super.key,
  });
  final CartItem item;
  final ValueListenable<bool>? busy;
  final bool enabled, saved;
  final VoidCallback? onFavorite;
  final VoidCallback? onDecrease, onIncrease, onRemove;
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final medicine = item.medicine;
    final form = medicine.displayDosageForm;
    final metadata =
        medicine.retailPackSummary ??
        [
          medicine.strength,
          form,
        ].where((s) => s.trim().isNotEmpty).map(cartMetadata).join(' · ');
    return DecoratedBox(
      key: ValueKey('cart-row-${item.id}'),
      decoration: BoxDecoration(
        color: V2.of(context).panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: V2.of(context).line),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 70,
                height: 76,
                child: MedicineImage(
                  medicine: medicine,
                  compactFallback: true,
                  padding: const EdgeInsets.all(3),
                  backgroundColor: V2.of(context).ice,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Stack(
                    children: [
                      Padding(
                        padding: EdgeInsetsDirectional.only(
                          end: onFavorite == null ? 38 : 73,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              medicine.displayName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: V2.readingDirection(context),
                              style: V2.text(
                                15,
                                weight: FontWeight.w700,
                                color: V2.of(context).ink,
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
                                  textDirection: V2.readingDirection(context),
                                  style: V2.text(
                                    11,
                                    color: V2.of(context).muted,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            if (medicine.retail == null &&
                                medicine.packSize.trim().isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  cartMetadata(medicine.packSize),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: V2.readingDirection(context),
                                  style: V2.text(
                                    11,
                                    color: V2.of(context).muted,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (onFavorite != null)
                        PositionedDirectional(
                          top: 0,
                          end: 36,
                          child: IconButton(
                            key: ValueKey('cart-favorite-${item.id}'),
                            tooltip: saved
                                ? DariStrings.t(
                                    'حذف از علاقه‌مندی‌ها',
                                    'Remove from favorites',
                                  )
                                : DariStrings.t(
                                    'ذخیره در علاقه‌مندی‌ها',
                                    'Save to favorites',
                                  ),
                            onPressed: enabled ? onFavorite : null,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 36,
                              height: 42,
                            ),
                            icon: Icon(
                              saved ? Icons.favorite : Icons.favorite_border,
                              color: saved
                                  ? V2.of(context).action
                                  : V2.of(context).muted,
                              size: 18,
                            ),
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
                              decoration: BoxDecoration(
                                color: V2.of(context).surface,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: V2.of(context).danger,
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
                            color: item.authorization?.approved == true
                                ? V2
                                      .of(context)
                                      .adapt(
                                        const Color(0xffe5f6ed),
                                        V2.of(context).successSurface,
                                      )
                                : V2.of(context).tint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.description_outlined,
                                size: 14,
                                color: item.authorization?.approved == true
                                    ? V2.of(context).success
                                    : V2.of(context).action,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  item.authorization?.approved == true
                                      ? DariStrings.t(
                                          'نسخه تأیید شده',
                                          'Prescription approved',
                                        )
                                      : DariStrings.t(
                                          'نیاز به نسخه',
                                          'Prescription required',
                                        ),
                                  textDirection: V2.readingDirection(context),
                                  style: V2.text(
                                    10,
                                    weight: FontWeight.w600,
                                    color: item.authorization?.approved == true
                                        ? V2.of(context).success
                                        : V2.of(context).action,
                                    height: 1.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (item.authorization case final authorization?)
                    Text(
                      authorization.approved
                          ? DariStrings.t(
                              'حد مجاز: ${cartCount(authorization.limit)} بسته؛ قابل افزودن: ${cartCount(authorization.remaining)}',
                              'Authorized limit: ${authorization.limit} packs · ${authorization.remaining} more can be added',
                              pashto:
                                  'اجازه شوې بستې ${cartCount(authorization.limit)} · ${cartCount(authorization.remaining)} نورې زیاتولی شئ',
                            )
                          : DariStrings.t(
                              'برای این بسته نسخهٔ معتبر لازم است.',
                              'A current prescription is needed for this pack.',
                            ),
                      textDirection: V2.readingDirection(context),
                      style: V2.text(11, color: V2.of(context).muted),
                    ),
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
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: price,
                            ),
                          ),
                          const SizedBox(width: 8),
                          stepper,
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
      color: V2.of(context).ice,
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
                StitchSymbols.remove,
                size: 21,
                color: onDecrease == null
                    ? V2.of(context).muted
                    : V2.of(context).action,
              ),
            ),
          ),
          SizedBox(
            width: 26,
            child: CartNumber(
              value: cartCount(item.quantity),
              milliseconds: 180,
              style: V2.text(
                14,
                weight: FontWeight.w600,
                color: V2.of(context).ink,
              ),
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
                StitchSymbols.add,
                size: 21,
                color: onIncrease == null
                    ? V2.of(context).muted
                    : V2.of(context).action,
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
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CartNumber(
        value: item.lineTotal == null || item.unitPrice == null
            ? DariStrings.t('قیمت موجود نیست', 'Price unavailable')
            : formatV2Afn(item.lineTotal!, (DariStrings.languageCode)),
        style: V2.text(15, weight: FontWeight.w700, color: V2.of(context).ink),
        textAlign: TextAlign.end,
      ),
      if (item.pricing?.isCurrentOffer == true)
        Text(
          DariStrings.t(
            'تخفیف ${cartCount(item.pricing!.discountPercent)}٪',
            '${item.pricing!.discountPercent}% off',
            pashto: '${cartCount(item.pricing!.discountPercent)}٪ تخفیف',
          ),
          style: V2.text(
            10,
            color: V2.of(context).success,
            weight: FontWeight.w600,
          ),
        ),
      if (item.quantity > 1 && item.unitPrice != null)
        CartNumber(
          value: DariStrings.t(
            'هر عدد ${formatV2Afn(item.unitPrice!, (DariStrings.languageCode))}',
            '${formatV2Afn(item.unitPrice!, 'en')} each',
            pashto: 'هر یو ${formatV2Afn(item.unitPrice!, 'ps')}',
          ),
          style: V2.text(10, color: V2.of(context).muted),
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
    final offline = ref.watch(offlineProvider);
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
          value.value?.reviewRequired ?? false,
          draftCart(value.value),
        ),
      ),
    );
    final amount = summary.$4
        ? DariStrings.t('قیمت موجود نیست', 'Price unavailable')
        : formatV2Afn(summary.$1, DariStrings.languageCode);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.$5)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              DariStrings.t(
                'قیمت‌ها تغییر کرده‌اند. مجموع تازه را پیش از تأیید بررسی کنید.',
                'Prices changed. Review the updated total before confirming.',
              ),
              textDirection: V2.readingDirection(context),
              style: V2.text(12, color: V2.of(context).ink),
            ),
          ),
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
                    textDirection: V2.readingDirection(context),
                    style: V2.of(context).text(12),
                  ),
                ),
                TextButton(
                  onPressed: ref.read(cartProvider.notifier).refresh,
                  child: Text(DariStrings.retry),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SummaryLine(
                label: DariStrings.t(
                  'محصولات (${cartCount(summary.$2)})',
                  'Items (${summary.$2})',
                  pashto: 'توکي (${cartCount(summary.$2)})',
                ),
                value: amount,
              ),
              const SizedBox(height: 4),
              _SummaryLine(
                label: DariStrings.t('هزینه ارسال', 'Delivery fee'),
                value: DariStrings.t('در مرحلهٔ پرداخت', 'At checkout'),
              ),
              Divider(height: 18, color: V2.of(context).line),
              _SummaryLine(
                label: DariStrings.t(
                  'مجموع پیش از تحویل',
                  'Total before delivery',
                ),
                value: amount,
                strong: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder<bool>(
          valueListenable: busy,
          builder: (_, working, _) => CartPress(
            key: const ValueKey('cart-checkout'),
            onPressed:
                working ||
                    summary.$2 == 0 ||
                    summary.$3 ||
                    summary.$4 ||
                    summary.$6 ||
                    offline
                ? null
                : () => context.push('/checkout'),
            label: DariStrings.t('ادامه و تکمیل سفارش', 'Proceed to checkout'),
            radius: 24,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: V2.action,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      DariStrings.t(
                        'ادامه و تکمیل سفارش',
                        'Proceed to checkout',
                      ),
                      textAlign: TextAlign.center,
                      style: V2.text(
                        14,
                        weight: FontWeight.w700,
                        color: Colors.white,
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
            color: strong ? V2.of(context).action : V2.of(context).muted,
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
            color: strong ? V2.of(context).action : V2.of(context).muted,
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
                decoration: BoxDecoration(
                  color: V2.of(context).tint,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shopping_cart_outlined,
                  size: 32,
                  color: V2.of(context).action,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                DariStrings.t('سبد خرید شما خالی است', 'Your cart is empty'),
                textAlign: TextAlign.center,
                style: V2.text(
                  19,
                  weight: FontWeight.w700,
                  color: V2.of(context).ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                DariStrings.t(
                  'محصول مورد نیازتان را پیدا کنید و به سبد بیفزایید.',
                  'Find the products you need and add them to your cart.',
                ),
                textAlign: TextAlign.center,
                textDirection: V2.readingDirection(context),
                style: V2.text(13, color: V2.of(context).muted),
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
