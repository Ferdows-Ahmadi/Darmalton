import '../../presentation/v2/care_layout.dart';
import '../../core/widgets.dart' show MedicineImage;
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../presentation/v2/money.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../addresses/address_components.dart' show addressIcon;
import '../addresses/address_copy.dart';
import '../cart/cart_components.dart' show cartMetadata, cartCount;
import 'checkout_copy.dart';
import 'checkout_readiness.dart';

class CheckoutPanel extends StatelessWidget {
  const CheckoutPanel({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: careSurface(context),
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
      foregroundColor: V2.of(context).action,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: V2.text(12, color: V2.of(context).action)),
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
            width: 36,
            height: 36,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(
              color: V2.of(context).tint,
              shape: BoxShape.circle,
            ),
            child: Icon(
              addressIcon(record?.label ?? ''),
              color: V2.of(context).action,
              size: 18,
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
                          color: V2.of(context).ink,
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
                          style: V2.text(12, color: V2.of(context).muted),
                        )
                      : Column(
                          key: ValueKey(record.id),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              aliases.label(record.label),
                              style: V2.text(
                                12,
                                color: V2.of(context).ink,
                                weight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              record.streetAddress,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(12, color: V2.of(context).muted),
                            ),
                            Text(
                              [
                                record.city,
                                record.province == record.city
                                    ? ''
                                    : record.province,
                                aliases.country(record.countryCode),
                              ].where((value) => value.isNotEmpty).join(', '),
                              style: V2.text(12, color: V2.of(context).muted),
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
                                  color: V2.of(context).tint,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  aliases.defaultLabel,
                                  style: V2.text(
                                    11,
                                    color: V2.of(context).success,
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
              color: V2.of(context).ice,
              borderRadius: BorderRadius.circular(8),
            ),
            child: MedicineImage(
              medicine: medicine,
              compactFallback: true,
              padding: EdgeInsets.zero,
              backgroundColor: V2.of(context).ice,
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
                  textDirection: V2.readingDirection(context),
                  style: V2.text(13, color: V2.of(context).ink, height: 1.3),
                ),
                if (metadata.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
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
                style: V2.text(11, color: V2.of(context).muted),
              ),
              const SizedBox(height: 2),
              Text(
                item.lineTotal == null
                    ? '—'
                    : formatV2Afn(item.lineTotal!, copy.language),
                textDirection: V2.readingDirection(context),
                style: V2.text(
                  13,
                  weight: FontWeight.w600,
                  color: V2.of(context).ink,
                ),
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
    final color = valid ? V2.of(context).success : V2.of(context).action;
    return Material(
      color: valid ? V2.of(context).tint : V2.of(context).tint,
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
    final palette = V2.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final steps = [
      (t('سبد خرید', 'Cart'), palette.success, palette.successSurface),
      (t('آدرس و پرداخت', 'Address & payment'), palette.ink, V2.action),
      (t('تأیید نهایی', 'Confirm'), palette.muted, palette.ice),
    ];
    final labels = [
      for (final (i, step) in steps.indexed)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              backgroundColor: step.$3,
              radius: 10,
              child: i == 0
                  ? Icon(StitchSymbols.check, size: 12, color: palette.success)
                  : Text(
                      formatV2Count(i + 1, locale),
                      style: V2.text(
                        10,
                        color: i == 1 ? Colors.white : palette.muted,
                        weight: FontWeight.w700,
                      ),
                    ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                step.$1,
                style: V2.text(
                  11,
                  color: step.$2,
                  weight: i == 1 ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        // Keep the connectors only if the actual localized labels fit. Font
        // metrics differ between platforms, particularly under large text.
        var minimum = labels.length * 24.0 + 40;
        for (final (i, step) in steps.indexed) {
          final measure = TextPainter(
            text: TextSpan(
              text: step.$1,
              style: DefaultTextStyle.of(context).style.merge(
                V2.text(11, weight: i == 1 ? FontWeight.w700 : FontWeight.w600),
              ),
            ),
            textDirection: Directionality.of(context),
            textScaler: scaler,
            locale: Localizations.localeOf(context),
          )..layout();
          minimum += measure.width.ceilToDouble();
          measure.dispose();
        }
        if (box.maxWidth < minimum || scaler.scale(11) > 12) {
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 6,
            children: labels,
          );
        }
        return Row(
          children: [
            for (final (i, label) in labels.indexed) ...[
              if (i > 0)
                Expanded(
                  child: Divider(
                    indent: 6,
                    endIndent: 6,
                    color: i == 1 ? palette.tint : palette.line,
                  ),
                ),
              label,
            ],
          ],
        );
      },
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
                backgroundColor: available
                    ? V2.of(context).tint
                    : V2.of(context).ice,
                radius: 16,
                child: Icon(
                  icon,
                  size: 16,
                  color: available
                      ? V2.of(context).action
                      : V2.of(context).muted,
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
                        color: available
                            ? V2.of(context).ink
                            : V2.of(context).muted,
                      ),
                    ),
                    Text(sub, style: V2.text(11, color: V2.of(context).muted)),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 18,
                color: selected ? V2.of(context).action : V2.of(context).line,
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
          style: V2.text(
            13,
            weight: FontWeight.w700,
            color: V2.of(context).ink,
          ),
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
                          ? V2.of(context).tint
                          : V2.of(context).panel,
                      foregroundColor: delivery == option
                          ? V2.of(context).deepTintInk
                          : V2.of(context).ink,
                      side: BorderSide(
                        color: delivery == option
                            ? V2.of(context).action.withValues(alpha: .55)
                            : V2.of(context).line,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      textStyle: V2
                          .of(context)
                          .text(12, weight: FontWeight.w700),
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
                            style: V2.text(10, color: V2.of(context).muted),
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
          style: V2.text(
            13,
            weight: FontWeight.w700,
            color: V2.of(context).ink,
          ),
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
              for (final method in const {
                'HESABPAY': 'HesabPay',
                'LASPAY': 'LasPay',
                'AFPAY': 'AfPay',
                'AURUMPAY': 'AurumPay',
                'ATOMA_PAY': 'ATOMA Pay',
                'EAND_MONEY': 'e& money / M-Hawala',
                'MY_MONEY': 'AWCC My Money',
                'M_PAISA': 'Roshan M-Paisa',
                'AIB': 'AIB',
              }.entries) ...[
                choice(
                  method.key.toLowerCase(),
                  Icons.account_balance_wallet_outlined,
                  method.value,
                  quote?.payments.contains(method.key) == true
                      ? DariStrings.t(
                          'پرداخت امن',
                          'Secure hosted checkout',
                          pashto: 'خوندي تادیه',
                        )
                      : unavailable,
                  payment == method.key,
                  quote?.payments.contains(method.key) == true,
                  () => onPayment(method.key),
                ),
                const Divider(height: 1),
              ],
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
            style: V2.text(
              16,
              color: V2.of(context).ink,
              weight: FontWeight.w700,
            ),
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
            style: V2.text(12, color: V2.of(context).muted),
          ),
          _Amount(label: copy.products, value: amount(q?.gross)),
          _Amount(label: copy.discount, value: amount(q?.discount)),
          _Amount(label: copy.fee, value: amount(q?.fee)),
          Divider(height: 16, color: V2.of(context).line),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: V2.of(context).surface,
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
              style: V2.text(10, color: V2.of(context).muted, height: 1.4),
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
              color: strong ? V2.of(context).ink : V2.of(context).muted,
              weight: strong ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          value,
          style: V2.text(
            strong ? 17 : 13,
            color: V2.of(context).ink,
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
      color: error ? V2.of(context).ice : V2.of(context).tint,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Icon(
          error ? StitchSymbols.error : Icons.info_outline,
          color: error ? V2.of(context).danger : V2.of(context).muted,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            textDirection: V2.readingDirection(context),
            style: V2.text(
              12,
              color: error ? V2.of(context).danger : V2.of(context).body,
            ),
          ),
        ),
        ?action,
      ],
    ),
  );
}
