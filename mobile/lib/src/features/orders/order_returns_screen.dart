import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import '../prescription/private_document.dart';
import 'order_tracking_refresh.dart';
import 'order_confirmation_components.dart';

final orderReturnsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, id) async {
      final owner = await ref.watch(authProvider.future);
      if (owner == null) throw StateError('Authentication required');
      final api = ref.read(apiClientProvider), rows = <Map<String, dynamic>>[];
      for (var page = 1; ; page++) {
        final data = (await api.get<Map<String, dynamic>>(
          '/returns/',
          query: {'order': id, 'page': page},
        )).data!;
        rows.addAll(
          (data['results'] as List).cast<Map<String, dynamic>>().where(
            (r) => r['order_id'] == id,
          ),
        );
        if (data['next'] == null) break;
      }
      return rows;
    }, retry: (_, _) => null);

String _status(String? value) {
  final t = DariStrings.t;
  return switch (value) {
    'REQUESTED' => t('درخواست ثبت شده', 'Requested'),
    'APPROVED' => t('تأییدشده', 'Approved'),
    'PICKUP_SCHEDULED' => t('زمان جمع‌آوری تعیین شده', 'Pickup scheduled'),
    'PICKED_UP' => t('جمع‌آوری شده', 'Picked up'),
    'RECEIVED' => t('دریافت شده', 'Received'),
    'VERIFIED' => t('بررسی شده', 'Verified'),
    'PENDING' || 'REFUND_PENDING' => t('در انتظار بازپرداخت', 'Refund pending'),
    'COMPLETED' || 'REFUNDED' => t('بازپرداخت تکمیل شد', 'Refund completed'),
    'REJECTED' => t('ردشده', 'Declined'),
    'CANCELLED' => t('لغوشده', 'Cancelled'),
    'NOT_STARTED' => t('آغاز نشده', 'Not started'),
    'CLOSED' => t('بسته شده', 'Closed'),
    _ => t('در حال بررسی', 'Under review'),
  };
}

class OrderReturnsScreen extends ConsumerStatefulWidget {
  const OrderReturnsScreen({required this.id, super.key});
  final String id;
  @override
  ConsumerState<OrderReturnsScreen> createState() => _OrderReturnsState();
}

class _OrderReturnsState extends ConsumerState<OrderReturnsScreen> {
  final reason = TextEditingController(), quantities = <String, int>{};
  bool busy = false;
  String? error;
  @override
  void dispose() {
    reason.dispose();
    super.dispose();
  }

  Future<void> submit(Order order) async {
    if (busy ||
        reason.text.trim().isEmpty ||
        !quantities.values.any((n) => n > 0)) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/returns/',
            data: {
              'order_id': order.id,
              'reason': reason.text.trim(),
              'items': [
                for (final item in quantities.entries)
                  if (item.value > 0)
                    {'order_item_id': item.key, 'quantity': item.value},
              ],
            },
          );
      if (!mounted) return;
      quantities.clear();
      reason.clear();
      ref.invalidate(orderReturnsProvider(widget.id));
    } catch (_) {
      if (mounted) {
        setState(
          () => error = DariStrings.t(
            'درخواست ثبت نشد. تعداد قابل برگشت و وضعیت سفارش را بررسی کنید.',
            'Could not submit the request. Check the returnable quantity and order status.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = DariStrings.t,
        order = ref.watch(trackingOrderProvider(widget.id)),
        requests = ref.watch(orderReturnsProvider(widget.id));
    Widget content() {
      if (order.hasError || requests.hasError) {
        return Center(
          child: OutlinedButton(
            onPressed: () {
              ref.invalidate(trackingOrderProvider(widget.id));
              ref.invalidate(orderReturnsProvider(widget.id));
            },
            child: Text(t('تلاش دوباره', 'Retry')),
          ),
        );
      }
      if (order.isLoading || requests.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      final o = order.requireValue, rows = requests.requireValue;
      final firstPhoto = o.items
          .where((item) => item.pack?.thumbnail.isNotEmpty == true)
          .firstOrNull;
      final owner = ref.watch(authProvider).asData?.value?.id;
      final used = <String, int>{};
      for (final r in rows.where(
        (r) => r['status'] != 'CANCELLED' && r['status'] != 'REJECTED',
      )) {
        for (final line in (r['items'] as List).cast<Map<String, dynamic>>()) {
          final id = line['order_item_id'] as String;
          used[id] = (used[id] ?? 0) + (line['quantity_requested'] as int);
        }
      }
      final remaining = {
        for (final i in o.items) i.id: i.quantity - (used[i.id] ?? 0),
      };
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            o.orderNumber,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.end,
            style: V2.of(context).text(16, weight: FontWeight.bold),
          ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: ConfirmationPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r['return_number'] as String,
                      textDirection: TextDirection.ltr,
                      style: V2.of(context).text(14, weight: FontWeight.bold),
                    ),
                    Text(_status(r['status'] as String?)),
                    Text(
                      '${t("بازپرداخت", "Refund")} · ${_status(r["refund_status"] as String?)}',
                    ),
                    if (r['refund_status'] == 'COMPLETED')
                      Text(
                        confirmationAmount(
                          r['approved_refund_amount'] as String,
                          o.currencyCode,
                          Localizations.localeOf(context).languageCode,
                        ),
                      ),
                    if (r['reason'] case final String reason
                        when reason.isNotEmpty)
                      Text(
                        reason,
                        style: V2.text(12, color: V2.of(context).muted),
                      ),
                  ],
                ),
              ),
            ),
          if ((o.status == 'CANCELLED' || rows.isNotEmpty) &&
              (firstPhoto != null ||
                  (owner != null && o.prescriptionId != null)))
            _OrderMedia(
              item: firstPhoto,
              owner: owner,
              prescriptionId: o.prescriptionId,
            ),
          if (o.status == 'DELIVERED' &&
              remaining.values.any((n) => n > 0)) ...[
            const SizedBox(height: 10),
            Text(
              t('درخواست برگشت کالا', 'Request a return'),
              style: V2.of(context).text(17, weight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            ConfirmationPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final i in o.items.where((i) => remaining[i.id]! > 0))
                    Row(
                      children: [
                        Expanded(child: Text(i.displayName)),
                        IconButton(
                          tooltip: t('کم کردن', 'Decrease'),
                          onPressed: busy || (quantities[i.id] ?? 0) == 0
                              ? null
                              : () => setState(
                                  () => quantities[i.id] =
                                      (quantities[i.id] ?? 0) - 1,
                                ),
                          icon: const Icon(StitchSymbols.remove, size: 18),
                        ),
                        Text('${quantities[i.id] ?? 0}'),
                        IconButton(
                          tooltip: t('افزودن', 'Increase'),
                          onPressed:
                              busy ||
                                  (quantities[i.id] ?? 0) >= remaining[i.id]!
                              ? null
                              : () => setState(
                                  () => quantities[i.id] =
                                      (quantities[i.id] ?? 0) + 1,
                                ),
                          icon: const Icon(StitchSymbols.add, size: 18),
                        ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reason,
                    enabled: !busy,
                    maxLength: 240,
                    maxLines: 2,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: t('دلیل درخواست', 'Reason for return'),
                    ),
                  ),
                  if (error != null)
                    Text(
                      error!,
                      style: V2.text(12, color: V2.of(context).danger),
                    ),
                  FilledButton(
                    onPressed:
                        busy ||
                            reason.text.trim().isEmpty ||
                            !quantities.values.any((n) => n > 0)
                        ? null
                        : () => submit(o),
                    child: Text(t('ارسال برای بررسی', 'Submit for review')),
                  ),
                ],
              ),
            ),
          ] else if (rows.isEmpty)
            Text(
              t(
                'برای این سفارش درخواست برگشت ثبت نشده است.',
                'There are no return requests for this order.',
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: WorkflowHeader(
        t('برگشت و بازپرداخت', 'Returns & refunds'),
        fallback: '/orders/${widget.id}',
      ),
      body: SafeArea(child: content()),
    );
  }
}

class _OrderMedia extends ConsumerWidget {
  const _OrderMedia({this.item, this.owner, this.prescriptionId});

  final OrderItem? item;
  final String? owner, prescriptionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = DariStrings.t;
    final product = item;
    final account = owner;
    final prescription = prescriptionId;

    Widget image(OrderItem orderItem) => CachedNetworkImage(
      imageUrl: orderItem.pack!.thumbnail,
      fit: BoxFit.contain,
      fadeInDuration: Duration.zero,
      errorWidget: (_, _, _) => const Icon(Icons.image_not_supported_outlined),
    );

    void openImage(OrderItem orderItem) => showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: WorkflowHeader(orderItem.displayName),
          body: Center(child: InteractiveViewer(child: image(orderItem))),
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: ConfirmationPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t(
                      'تصویر محصول و پیوست نسخه',
                      'Product image and prescription',
                    ),
                    style: V2.text(
                      14,
                      color: V2.of(context).ink,
                      weight: FontWeight.w700,
                    ),
                  ),
                ),
                if (product != null)
                  TextButton(
                    onPressed: () => openImage(product),
                    child: Text(t('بزرگ‌نمایی', 'Enlarge')),
                  ),
              ],
            ),
            if (product != null)
              Material(
                color: V2.of(context).ice,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => openImage(product),
                  child: AspectRatio(aspectRatio: 4 / 3, child: image(product)),
                ),
              ),
            if (account != null && prescription != null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  icon: const Icon(StitchSymbols.attachFile, size: 16),
                  label: Text(t('پیوست نسخه', 'Prescription attachment')),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PrivateDocumentView(
                        owner: account,
                        load: () => ref
                            .read(apiClientProvider)
                            .privateDocument(
                              '/prescriptions/$prescription/file/',
                            ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
