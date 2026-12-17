import 'dart:async';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../presentation/v2/tokens.dart';
import 'order_confirmation_copy.dart';
import 'order_confirmation_components.dart';

// The success route is ephemeral. A URL without its successful response receipt
// goes to the existing owner-scoped order detail rather than replaying success.
Order? createdOrderForConfirmation(Object? receipt, String id) =>
    receipt is Order && receipt.id == id ? receipt : null;

class OrderConfirmationScreen extends ConsumerStatefulWidget {
  const OrderConfirmationScreen({required this.order, super.key});
  final Order order;
  @override
  ConsumerState<OrderConfirmationScreen> createState() =>
      _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState
    extends ConsumerState<OrderConfirmationScreen> {
  bool copied = false;
  Timer? copyTimer;
  @override
  void dispose() {
    copyTimer?.cancel();
    super.dispose();
  }

  void _back() => context.go('/orders');
  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.order.orderNumber));
    if (!mounted) return;
    copyTimer?.cancel();
    setState(() => copied = true);
    copyTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final copy = ConfirmationCopy.of(context);
    final order = widget.order;
    Widget detail(String label, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: V2.text(12, color: V2.of(context).muted)),
          ),
          const SizedBox(width: 8),
          Flexible(flex: 2, child: value),
        ],
      ),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(
                  key: const Key('confirmation-back'),
                  onPressed: _back,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: V2.of(context).line),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: V2.of(context).success.withValues(alpha: .22),
                      ),
                    ),
                    child: CircleAvatar(
                      radius: 30,
                      backgroundColor: V2.of(context).tint,
                      child: Icon(
                        Icons.check_circle,
                        color: V2.of(context).success,
                        size: 36,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Text(
                copy.t('سفارش شما ثبت شد', 'Your order has been placed'),
                textAlign: TextAlign.center,
                style: V2.text(
                  23,
                  weight: FontWeight.w700,
                  color: V2.of(context).ink,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                copy.t(
                  'معلومات سفارش شما در زیر ثبت شده است.',
                  'Your order details are below.',
                ),
                textAlign: TextAlign.center,
                style: V2.text(13, color: V2.of(context).muted),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: V2.of(context).panel,
                  border: Border.all(color: V2.of(context).line),
                  borderRadius: V2.cardRadius,
                ),
                child: Column(
                  children: [
                    detail(
                      copy.number,
                      InkWell(
                        key: const Key('confirmation-copy'),
                        onTap: _copy,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            order.orderNumber,
                            key: const Key('confirmation-order-number'),
                            textDirection: TextDirection.ltr,
                            style: V2.text(
                              14,
                              weight: FontWeight.bold,
                              color: V2.of(context).ink,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Divider(color: V2.of(context).line, height: 14),
                    detail(
                      copy.address,
                      Text(
                        [
                              order.deliveryAddress['street_address'],
                              order.deliveryAddress['city'],
                            ]
                            .whereType<String>()
                            .where((v) => v.trim().isNotEmpty)
                            .join(' · '),
                        textAlign: TextAlign.end,
                      ),
                    ),
                    detail(
                      copy.payment,
                      Text(
                        order.paymentMethod == 'CASH_ON_DELIVERY'
                            ? copy.cod
                            : order.paymentMethod == 'BANK_TRANSFER'
                            ? copy.t('انتقال بانکی', 'Bank transfer')
                            : copy.unavailablePayment,
                        textAlign: TextAlign.end,
                      ),
                    ),
                    if (order.transferInstructions.isNotEmpty)
                      SelectableText(order.transferInstructions),
                    Divider(color: V2.of(context).line, height: 14),
                    detail(
                      copy.total,
                      Text(
                        confirmationAmount(
                          order.grandTotal,
                          order.currencyCode,
                          copy.language,
                        ),
                        style: V2.text(
                          17,
                          color: V2.of(context).action,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.icon(
                key: const Key('confirmation-track'),
                onPressed: () => context.go('/orders/${order.id}'),
                icon: const Icon(StitchSymbols.localShipping),
                label: Text(copy.track),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('confirmation-receipt'),
                      onPressed: () =>
                          context.push('/orders/${order.id}/receipt'),
                      child: Text(
                        copy.t('مشاهده رسید', 'View receipt'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      key: const Key('confirmation-shop'),
                      onPressed: () => context.go('/catalogue'),
                      child: Text(copy.shop, textAlign: TextAlign.center),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
