import '../../presentation/v2/care_layout.dart';
import '../../core/widgets.dart' show MedicineImage;
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../core/design_system.dart' show DarmaltonColors;
import '../../core/models.dart';
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../addresses/address_components.dart' show addressIcon;
import '../addresses/address_copy.dart';
import '../cart/cart_components.dart' show CartColors, cartMetadata, cartCount;
import 'checkout_copy.dart';
import 'checkout_readiness.dart';

class CheckoutPanel extends StatelessWidget {
  const CheckoutPanel({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: careSurface(),
    child: child,
  );
}

class CheckoutAction extends StatelessWidget {
  const CheckoutAction({
    required this.label,
    required this.onPressed,
    super.key,
  });
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      padding: const EdgeInsetsDirectional.only(start: 8),
      minimumSize: const Size(48, 44),
      foregroundColor: V2.action,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: V2.text(12, color: V2.action)),
        const SizedBox(width: 3),
        Icon(
          Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_left_rounded
              : Icons.chevron_right_rounded,
          textDirection: TextDirection.ltr,
          size: 20,
        ),
      ],
    ),
  );
}

class CheckoutAddress extends StatelessWidget {
  const CheckoutAddress({
    required this.address,
    required this.onChange,
    required this.authenticated,
    super.key,
  });
  final Address? address;
  final VoidCallback? onChange;
  final bool authenticated;
  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context);
    final aliases = AddressCopy.of(context);
    final record = address;
    return CheckoutPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            margin: const EdgeInsets.only(top: 4),
            decoration: const BoxDecoration(
              color: DarmaltonColors.mint,
              shape: BoxShape.circle,
            ),
            child: Icon(
              addressIcon(record?.label ?? ''),
              color: V2.action,
              size: 25,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        copy.address,
                        style: V2.text(
                          14,
                          weight: FontWeight.w700,
                          color: V2.ink,
                        ),
                      ),
                    ),
                    CheckoutAction(
                      key: const Key('checkout-change-address'),
                      label: !authenticated
                          ? copy.signIn
                          : record == null
                          ? copy.addAddress
                          : copy.change,
                      onPressed: onChange,
                    ),
                  ],
                ),
                AnimatedSwitcher(
                  duration: V2Motion.of(
                    context,
                    const Duration(milliseconds: 180),
                  ),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: AlignmentDirectional.topStart,
                    children: [...previous, ?current],
                  ),
                  child: record == null
                      ? Text(
                          authenticated ? copy.missingAddress : copy.identity,
                          key: ValueKey(authenticated),
                          style: V2.text(12, color: V2.muted),
                        )
                      : Column(
                          key: ValueKey(record.id),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              aliases.label(record.label),
                              style: V2.text(
                                12,
                                color: V2.ink,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              record.streetAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(12, color: V2.muted),
                            ),
                            Text(
                              [
                                record.city,
                                record.province == record.city
                                    ? ''
                                    : record.province,
                                aliases.country(record.countryCode),
                              ].where((value) => value.isNotEmpty).join(', '),
                              style: V2.text(12, color: V2.muted),
                            ),
                            if (record.isDefault)
                              Container(
                                key: const Key('checkout-default'),
                                margin: const EdgeInsets.only(top: 4),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: DarmaltonColors.mintStrong,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  aliases.defaultLabel,
                                  style: V2.text(
                                    11,
                                    color: V2.success,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CheckoutItem extends StatelessWidget {
  const CheckoutItem({required this.item, super.key});
  final CartItem item;
  @override
  Widget build(BuildContext context) {
    final medicine = item.medicine;
    final copy = CheckoutCopy.of(context);
    final metadata =
        medicine.retailPackSummary ??
        [
          medicine.strength,
          medicine.displayDosageForm,
          medicine.packSize,
        ].where((s) => s.trim().isNotEmpty).map(cartMetadata).join(' · ');
    return Padding(
      key: ValueKey('checkout-item-${item.id}'),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 54,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: CartColors.imageSurface,
              borderRadius: BorderRadius.circular(8),
            ),
            child: MedicineImage(
              medicine: medicine,
              compactFallback: true,
              padding: EdgeInsets.zero,
              backgroundColor: CartColors.imageSurface,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medicine.displayName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: V2.text(13, color: V2.ink, height: 1.3),
                ),
                if (metadata.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      metadata,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(11, color: V2.muted, height: 1.3),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${cartCount(item.quantity)} × ${item.unitPrice == null ? '—' : formatV2Afn(item.unitPrice!, copy.language)}',
                textDirection: TextDirection.ltr,
                style: V2.text(11, color: V2.muted),
              ),
              const SizedBox(height: 2),
              Text(
                item.lineTotal == null
                    ? '—'
                    : formatV2Afn(item.lineTotal!, copy.language),
                style: V2.text(13, weight: FontWeight.w600, color: V2.ink),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class CheckoutPrescription extends StatelessWidget {
  const CheckoutPrescription({
    required this.valid,
    required this.loading,
    required this.failed,
    required this.onPressed,
    super.key,
  });
  final bool valid, loading, failed;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context);
    final color = valid ? V2.success : CartColors.prescription;
    return Material(
      color: valid
          ? DarmaltonColors.mintStrong
          : CartColors.prescriptionSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        key: const Key('checkout-prescription'),
        onTap: onPressed,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                valid ? Icons.task_alt_rounded : Icons.description_outlined,
                color: color,
                size: 25,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      valid ? copy.rxReady : copy.rxTitle,
                      style: V2.text(13, color: color, weight: FontWeight.w600),
                    ),
                    Text(
                      loading
                          ? copy.rxChecking
                          : failed
                          ? copy.rxUnavailable
                          : valid
                          ? copy.rxReadyBody
                          : copy.rxBody,
                      style: V2.text(12, color: color),
                    ),
                  ],
                ),
              ),
              if (loading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: color,
                  ),
                )
              else
                Icon(
                  Directionality.of(context) == TextDirection.rtl
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  color: color,
                  textDirection: TextDirection.ltr,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class CheckoutProgress extends StatelessWidget {
  const CheckoutProgress({super.key});
  @override
  Widget build(BuildContext context) {
    final t = CheckoutCopy.of(context).t;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 10,
      runSpacing: 4,
      children: [
        for (final step in [
          (StitchSymbols.checkCircle, t('سبد خرید', 'Cart'), V2.success),
          (
            Icons.looks_two_rounded,
            t('آدرس و پرداخت', 'Address & payment'),
            V2.action,
          ),
          (Icons.looks_3_outlined, t('تأیید نهایی', 'Confirm'), V2.muted),
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(step.$1, color: step.$3, size: 16),
              const SizedBox(width: 4),
              Text(step.$2, style: V2.text(11, color: step.$3)),
            ],
          ),
      ],
    );
  }
}

class CheckoutMethods extends StatelessWidget {
  const CheckoutMethods({
    required this.quote,
    required this.payment,
    required this.delivery,
    required this.busy,
    required this.onPayment,
    required this.onDelivery,
    super.key,
  });
  final CheckoutQuote? quote;
  final String payment, delivery;
  final bool busy;
  final ValueChanged<String> onPayment, onDelivery;
  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context), t = copy.t;
    Widget choice(
      String key,
      IconData icon,
      String title,
      String sub,
      bool selected,
      bool available,
      VoidCallback select,
    ) => Semantics(
      selected: selected,
      enabled: available,
      button: true,
      child: InkWell(
        key: ValueKey('checkout-method-$key'),
        onTap: available && !busy ? select : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: available ? V2.tint : V2.ice,
                radius: 16,
                child: Icon(
                  icon,
                  size: 16,
                  color: available ? V2.action : V2.muted,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: V2.text(
                        13,
                        weight: FontWeight.w700,
                        color: available ? V2.ink : V2.muted,
                      ),
                    ),
                    Text(sub, style: V2.text(11, color: V2.muted)),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: selected ? V2.action : V2.line,
              ),
            ],
          ),
        ),
      ),
    );
    final unavailable = t('فعلاً در دسترس نیست', 'Currently unavailable');
    final deliveries = {
      if (delivery == 'EXPRESS' ||
          quote?.deliveries.contains('EXPRESS') == true)
        'EXPRESS',
      'STANDARD',
      ...?quote?.deliveries,
      delivery,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          t('روش و زمان تحویل', 'Delivery method and timing'),
          style: V2.text(13, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            for (final (index, option) in deliveries.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  selected: delivery == option,
                  button: true,
                  child: OutlinedButton(
                    key: ValueKey('checkout-method-${option.toLowerCase()}'),
                    onPressed: busy ? null : () => onDelivery(option),
                    style: OutlinedButton.styleFrom(
                      alignment: AlignmentDirectional.centerStart,
                      minimumSize: const Size(0, 55),
                      backgroundColor: delivery == option
                          ? V2.tint
                          : Colors.white,
                      foregroundColor: delivery == option
                          ? V2.deepTintInk
                          : V2.ink,
                      side: BorderSide(
                        color: delivery == option
                            ? V2.action.withValues(alpha: .55)
                            : V2.line,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      textStyle: V2.text(12, weight: FontWeight.w700),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          option == 'EXPRESS'
                              ? t('ارسال فوری', 'Express delivery')
                              : t('تحویل عادی', 'Standard delivery'),
                        ),
                        if (quote?.delivery == option)
                          Text(
                            formatV2Afn(quote!.fee, copy.language),
                            style: V2.text(10, color: V2.muted),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 9),
        Text(
          copy.payment,
          style: V2.text(13, weight: FontWeight.w700, color: V2.ink),
        ),
        const SizedBox(height: 5),
        CheckoutPanel(
          child: Column(
            children: [
              choice(
                'cash',
                StitchSymbols.payments,
                copy.cod,
                copy.codBody,
                payment == 'CASH_ON_DELIVERY',
                true,
                () => onPayment('CASH_ON_DELIVERY'),
              ),
              const Divider(height: 1),
              choice(
                'bank',
                Icons.account_balance_outlined,
                t('انتقال بانکی', 'Bank transfer'),
                quote?.payments.contains('BANK_TRANSFER') == true
                    ? t(
                        'معلومات بانکی در رسید نمایش داده می‌شود',
                        'Transfer details appear on your receipt',
                      )
                    : unavailable,
                payment == 'BANK_TRANSFER',
                quote?.payments.contains('BANK_TRANSFER') == true,
                () => onPayment('BANK_TRANSFER'),
              ),
              const Divider(height: 1),
              choice(
                'card',
                Icons.credit_card,
                t('پرداخت آنلاین با کارت', 'Online card payment'),
                unavailable,
                false,
                false,
                () {},
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class CheckoutSummary extends StatelessWidget {
  const CheckoutSummary({required this.cart, this.quote, super.key});
  final CheckoutQuote? quote;
  final Cart cart;
  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context);
    final q = quote;
    String amount(String? value) =>
        value == null ? '—' : formatV2Afn(value, copy.language);
    return CheckoutPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            copy.summary,
            style: V2.text(16, color: V2.ink, weight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(
            copy.counts(
              q?.productCount ?? cart.items.length,
              q?.packCount ?? cart.items.fold<int>(0, (n, v) => n + v.quantity),
              cartCount(q?.productCount ?? cart.items.length),
              cartCount(
                q?.packCount ??
                    cart.items.fold<int>(0, (n, v) => n + v.quantity),
              ),
            ),
            style: V2.text(12, color: V2.muted),
          ),
          _Amount(label: copy.products, value: amount(q?.gross)),
          _Amount(label: copy.discount, value: amount(q?.discount)),
          _Amount(label: copy.fee, value: amount(q?.fee)),
          const Divider(height: 16, color: V2.line),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: CartColors.totalSurface,
              borderRadius: BorderRadius.circular(6),
            ),
            child: AnimatedSwitcher(
              duration: V2Motion.of(context, const Duration(milliseconds: 200)),
              child: _Amount(
                key: ValueKey(q?.version),
                label: copy.currentTotal,
                value: amount(q?.total),
                strong: true,
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (q == null)
            Text(
              copy.quotePending,
              style: V2.text(10, color: V2.muted, height: 1.4),
            ),
        ],
      ),
    );
  }
}

class _Amount extends StatelessWidget {
  const _Amount({
    required this.label,
    required this.value,
    this.strong = false,
    super.key,
  });
  final String label, value;
  final bool strong;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: V2.text(
              strong ? 16 : 13,
              color: strong ? V2.ink : V2.muted,
              weight: strong ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          value,
          style: V2.text(
            strong ? 17 : 13,
            color: V2.ink,
            weight: strong ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ],
    ),
  );
}

class CheckoutMessage extends StatelessWidget {
  const CheckoutMessage({
    required this.message,
    this.error = false,
    this.action,
    super.key,
  });
  final String message;
  final bool error;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: error ? CartColors.destructiveSurface : CartColors.information,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(
          error ? StitchSymbols.error : Icons.info_outline,
          color: error ? CartColors.destructive : V2.muted,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: V2.text(12, color: error ? CartColors.destructive : V2.body),
          ),
        ),
        ?action,
      ],
    ),
  );
}
