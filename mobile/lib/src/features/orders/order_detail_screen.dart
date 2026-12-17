import 'order_reorder_button.dart';
import 'courier_position.dart';
import 'package:url_launcher/url_launcher.dart';
import '../notifications/notification_data.dart';
import '../../core/strings.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import 'order_confirmation_components.dart'
    show ConfirmationAddress, ConfirmationPayment;
import 'order_tracking_components.dart';
import 'order_tracking_copy.dart';
import 'order_tracking_refresh.dart';
import 'order_tracking_state.dart';

class OrderDetailScreen extends ConsumerStatefulWidget {
  const OrderDetailScreen({required this.id, super.key});
  final String id;
  @override
  ConsumerState<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends ConsumerState<OrderDetailScreen>
    with WidgetsBindingObserver, RouteAware {
  Order? lastLoaded;
  late final TrackingRefreshLoop refreshLoop;
  PageRoute<dynamic>? route;
  bool visible = true, foreground = true;
  @override
  void initState() {
    super.initState();
    foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    refreshLoop = TrackingRefreshLoop(() async {
      ref.invalidate(trackingOrderProvider(widget.id));
      await ref.read(trackingOrderProvider(widget.id).future);
    });
    ref.listenManual(trackingOrderProvider(widget.id), (_, next) {
      if (next is AsyncData<Order> && mounted) {
        setState(() => lastLoaded = next.value);
      }
      if (next.hasError) {
        refreshLoop.failed();
      }
      _sync();
    }, fireImmediately: true);
    ref.listenManual(authProvider, (previous, next) {
      if (mounted &&
          (next.isLoading ||
              next.hasError ||
              previous?.value?.id != next.value?.id)) {
        setState(() => lastLoaded = null);
      }
      _sync();
    });
  }

  void _sync() => refreshLoop.update(
    visible: visible,
    foreground: foreground,
    authenticated: ref.read(authProvider).value != null,
    state: lastLoaded?.status ?? '',
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ModalRoute.of(context);
    if (next is PageRoute<dynamic> && route != next) {
      trackingRouteObserver.unsubscribe(this);
      route = next;
      trackingRouteObserver.subscribe(this, next);
      visible = next.isCurrent;
      _sync();
    }
  }

  @override
  void didPushNext() {
    setState(() => visible = false);
    _sync();
  }

  @override
  void didPopNext() {
    setState(() => visible = true);
    _sync();
    if (trackingActive(lastLoaded?.status ?? '')) {
      refreshLoop.request();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setState(() => foreground = state == AppLifecycleState.resumed);
    _sync();
    if (foreground && visible && trackingActive(lastLoaded?.status ?? '')) {
      refreshLoop.request();
    }
  }

  @override
  void dispose() {
    refreshLoop.dispose();
    trackingRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool _updating = false;
  Future<void> _cancel(Order order) async {
    if (_updating) return;
    {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(DariStrings.t('سفارش لغو شود؟', 'Cancel this order?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(DariStrings.t('حفظ سفارش', 'Keep order')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(DariStrings.t('لغو سفارش', 'Cancel order')),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() => _updating = true);
    try {
      final path = '/orders/${order.id}/cancel/';
      await ref.read(apiClientProvider).post<Map<String, dynamic>>(path);
      if (!mounted) return;
      ref.invalidate(trackingOrderProvider(order.id));
      ref.invalidate(ordersProvider);
      ref.invalidate(notificationsProvider);
      ref.invalidate(unreadCountProvider);
    } on ApiException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              DariStrings.t(
                'وضعیت سفارش را تازه کرده، دوباره کوشش کنید.',
                'Refresh the order and try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _updating = false);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/orders');
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = TrackingCopy.of(context);
    final asyncOrder = ref.watch(trackingOrderProvider(widget.id));
    final order = asyncOrder is AsyncData<Order>
        ? asyncOrder.value
        : lastLoaded;
    final offline =
        asyncOrder.error is ApiException &&
        (asyncOrder.error as ApiException).statusCode == null;
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: V2.of(context).surface,
        appBar: TrackingHeader(
          back: _back,
          number: order?.orderNumber,
          refresh: asyncOrder.isLoading ? null : refreshLoop.request,
        ),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: refreshLoop.request,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (order == null) ...[
                  if (asyncOrder.isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 60),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: V2.of(context).surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            offline
                                ? Icons.cloud_off_outlined
                                : StitchSymbols.error,
                            color: offline
                                ? V2.of(context).muted
                                : V2.of(context).danger,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            copy.loadFailed,
                            textAlign: TextAlign.center,
                            style: V2.of(context).text(14),
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: refreshLoop.request,
                            child: Text(copy.retry),
                          ),
                        ],
                      ),
                    ),
                ] else ...[
                  if (asyncOrder.hasError)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        copy.refreshFailed,
                        style: V2.text(
                          11,
                          color: V2.of(context).muted,
                          height: 1.4,
                        ),
                      ),
                    )
                  else if (asyncOrder.isLoading)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        copy.refreshing,
                        style: V2.text(
                          11,
                          color: V2.of(context).muted,
                          height: 1.4,
                        ),
                      ),
                    ),
                  TrackingStatusBanner(
                    status: order.status,
                    number: order.orderNumber,
                  ),
                  const SizedBox(height: 10),

                  if (order.status != 'CANCELLED' &&
                      order.status != 'REJECTED') ...[
                    DeliveryStageArt(
                      destination: order.deliveryAddress['city'] ?? '',
                    ),
                    const SizedBox(height: 12),
                  ],
                  TrackingTimeline(order: order),
                  const SizedBox(height: 9),
                  Text(
                    copy.t('جزئیات تحویل', 'Delivery details'),
                    style: V2.text(
                      18,
                      color: V2.of(context).ink,
                      weight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (visible &&
                      foreground &&
                      order.status == 'OUT_FOR_DELIVERY')
                    CourierPosition(key: ValueKey(order.id), orderId: order.id),
                  ConfirmationAddress(snapshot: order.deliveryAddress),
                  const SizedBox(height: 8),
                  ConfirmationPayment(order: order),
                  const SizedBox(height: 8),
                  if (order.paymentMethod == 'HESABPAY' &&
                      order.paymentStatus == 'PENDING' &&
                      order.status == 'PENDING')
                    FilledButton(
                      onPressed: _updating
                          ? null
                          : () async {
                              setState(() => _updating = true);
                              try {
                                final result = await ref
                                    .read(apiClientProvider)
                                    .post<Map<String, dynamic>>(
                                      '/payments/${order.id}/checkout/',
                                    );
                                final uri = Uri.parse(
                                  result.data!['url'] as String,
                                );
                                if (!mounted) return;
                                if (uri.scheme != 'https' ||
                                    !await launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    )) {
                                  throw const FormatException();
                                }
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        copy.t(
                                          'وضعیت پرداخت را بررسی کنید',
                                          'Check your payment status.',
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              } finally {
                                if (mounted) setState(() => _updating = false);
                              }
                            },
                      child: Text(
                        copy.t('پرداخت با حساب‌پی', 'Pay with HesabPay'),
                      ),
                    ),
                  TrackingItems(order: order),
                  const SizedBox(height: 8),
                  const TrackingFooter(),
                  if (order.status == 'PENDING')
                    OutlinedButton(
                      key: const Key('order-cancel'),
                      onPressed: _updating ? null : () => _cancel(order),
                      child: Text(DariStrings.t('لغو سفارش', 'Cancel order')),
                    ),
                  if (!trackingActive(order.status))
                    OrderReorderButton(order: order),
                  if (order.status == 'DELIVERED')
                    OutlinedButton.icon(
                      onPressed: () =>
                          context.push('/orders/${order.id}/returns'),
                      icon: const Icon(Icons.assignment_return_outlined),
                      label: Text(
                        DariStrings.t('برگشت و بازپرداخت', 'Returns & refunds'),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        context.push('/orders/${order.id}/receipt'),
                    icon: const Icon(Icons.receipt_outlined),
                    label: Text(DariStrings.t('مشاهده رسید', 'View receipt')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
