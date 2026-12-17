import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import 'order_confirmation_components.dart';
import 'order_confirmation_copy.dart';
import 'order_tracking_components.dart';
import 'order_tracking_refresh.dart';

class OrderReceiptScreen extends ConsumerWidget {
  const OrderReceiptScreen({required this.id, super.key});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ConfirmationCopy.of(context),
        record = ref.watch(trackingOrderProvider(id));
    return Scaffold(
      backgroundColor: V2.of(context).surface,
      appBar: WorkflowHeader(c.title, fallback: '/orders/$id'),
      body: record.when(
        skipLoadingOnReload: false,
        data: (o) => ReceiptBody(order: o),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton.icon(
            onPressed: () => ref.invalidate(trackingOrderProvider(id)),
            icon: const Icon(StitchSymbols.refresh),
            label: Text(
              c.t(
                'دریافت رسید ممکن نشد. تلاش دوباره',
                'Could not load the receipt. Retry',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ReceiptBody extends StatelessWidget {
  const ReceiptBody({required this.order, super.key});
  final Order order;
  Future<void> share(BuildContext context) async {
    final c = ConfirmationCopy.of(context);
    // Omit the address, phone, prescriptions and items from the shared summary.
    final text = [
      'Darmalton',
      order.orderNumber,
      trackingDate(order.placedAt, c.language),
      '${c.total} · ${confirmationAmount(order.grandTotal, order.currencyCode, c.language)}',
    ].join('\n');
    try {
      await const MethodChannel(
        'darmalton/share',
      ).invokeMethod<void>('pack', text);
    } on Exception {
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(c.title),
            content: SelectableText(text),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(MaterialLocalizations.of(ctx).closeButtonLabel),
              ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: text));
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(c.t('کاپی', 'Copy')),
              ),
            ],
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = ConfirmationCopy.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: V2.of(context).panel,
            borderRadius: V2.cardRadius,
            border: Border.all(color: V2.of(context).line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  Image.asset(
                    'assets/stitch/wordmark.webp',
                    color: V2.of(context).dark ? V2.of(context).ink : null,
                    width: 66,
                    height: 32,
                    fit: BoxFit.contain,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        order.orderNumber,
                        textDirection: TextDirection.ltr,
                        style: V2.of(context).text(14, weight: FontWeight.w700),
                      ),
                      Text(
                        trackingDate(order.placedAt, c.language),
                        style: V2.text(11, color: V2.of(context).muted),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(height: 28),
              Text(
                c.items('${order.items.length}'),
                style: V2.of(context).text(13, weight: FontWeight.w700),
              ),
              for (final i in order.items)
                ConfirmationItem(item: i, currency: order.currencyCode),
              const Divider(height: 18),
              ConfirmationSummary(order: order),
              const SizedBox(height: 8),
              ConfirmationAddress(snapshot: order.deliveryAddress),
              ConfirmationPayment(order: order),
              if (order.prescriptionId != null &&
                  order.prescriptionStatusSnapshot.isNotEmpty)
                ConfirmationPrescription(
                  status: order.prescriptionStatusSnapshot,
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          key: const Key('share-receipt'),
          onPressed: () => share(context),
          icon: const Icon(Icons.share_outlined),
          label: Text(c.t('اشتراک‌گذاری خلاصۀ رسید', 'Share receipt summary')),
        ),
        TextButton(
          onPressed: () => context.go('/orders/${order.id}'),
          child: Text(c.track),
        ),
      ],
    );
  }
}
