import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../cart/cart_components.dart' show CartColors;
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
    visible = false;
    _sync();
  }

  @override
  void didPopNext() {
    visible = true;
    _sync();
    if (trackingActive(lastLoaded?.status ?? '')) {
      refreshLoop.request();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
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
        backgroundColor: Colors.white,
        appBar: TrackingHeader(back: _back),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: refreshLoop.request,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            copy.title,
                            style: V2.text(
                              22,
                              color: V2.ink,
                              weight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            copy.subtitle,
                            style: V2.text(13, color: V2.muted, height: 1.4),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('tracking-refresh'),
                      tooltip: copy.refresh,
                      onPressed: asyncOrder.isLoading
                          ? null
                          : refreshLoop.request,
                      icon: const Icon(
                        Icons.refresh_rounded,
                        size: 21,
                        color: V2.action,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                        color: V2.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            offline
                                ? Icons.cloud_off_outlined
                                : Icons.error_outline,
                            color: offline ? V2.muted : CartColors.destructive,
                            size: 32,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            copy.loadFailed,
                            textAlign: TextAlign.center,
                            style: V2.text(14),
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
                        style: V2.text(11, color: V2.muted, height: 1.4),
                      ),
                    )
                  else if (asyncOrder.isLoading)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        copy.refreshing,
                        style: V2.text(11, color: V2.muted, height: 1.4),
                      ),
                    ),
                  TrackingNumber(number: order.orderNumber),
                  const SizedBox(height: 8),
                  TrackingStatusBanner(status: order.status),
                  const SizedBox(height: 10),
                  TrackingTimeline(order: order), const SizedBox(height: 8),
                  // No courier assignment/GPS contract exists. Production has no map,
                  // courier identity, invented route, ETA or location subscription.
                  ConfirmationAddress(snapshot: order.deliveryAddress),
                  const SizedBox(height: 8),
                  ConfirmationPayment(order: order), const SizedBox(height: 8),
                  TrackingItems(order: order), const SizedBox(height: 8),
                  const TrackingFooter(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
