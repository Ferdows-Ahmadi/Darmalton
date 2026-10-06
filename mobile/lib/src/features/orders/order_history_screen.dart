import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import '../cart/cart_components.dart' show CartColors;
import 'order_tracking_components.dart' show TrackingHeader;
import 'order_tracking_state.dart';
import 'order_history_components.dart';
import 'order_history_copy.dart';
import 'order_history_provider.dart';

class OrderHistoryScreen extends ConsumerStatefulWidget {
  const OrderHistoryScreen({super.key});
  @override
  ConsumerState<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends ConsumerState<OrderHistoryScreen> {
  HistoryFilter filter = HistoryFilter.all;
  String? loadedOwner;
  List<Order>? loaded;
  void back() => context.canPop() ? context.pop() : context.go('/profile');
  Future<void> refresh() async {
    try {
      ref.invalidate(orderHistoryProvider);
      await ref.read(orderHistoryProvider.future);
    } catch (_) {
      /* Inline retry state. */
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final owner = auth.isLoading || auth.hasError ? null : auth.value?.id;
    if (owner != loadedOwner) {
      loaded = null;
      loadedOwner = owner;
    }
    final history = ref.watch(orderHistoryProvider);
    // A refresh can retain only this owner's last complete response in memory.
    if (!history.isLoading && !history.hasError && owner != null) {
      loaded = history.value;
    }
    final items = loaded;
    final copy = HistoryCopy.of(context);
    final error = history.error;
    final offline = error is ApiException && error.statusCode == null;
    return PopScope(
      canPop: context.canPop(),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: TrackingHeader(back: back),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            copy.title,
                            style: V2.text(
                              23,
                              color: V2.ink,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: copy.refresh,
                          onPressed: history.isLoading ? null : refresh,
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: V2.action,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                    Text(copy.subtitle, style: V2.text(12.5, color: V2.muted)),
                    if (items != null && items.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: V2.surface,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Row(
                          children: [
                            for (final value in HistoryFilter.values)
                              Expanded(
                                child: Semantics(
                                  selected: value == filter,
                                  button: true,
                                  child: InkWell(
                                    key: ValueKey(
                                      'history-filter-${value.name}',
                                    ),
                                    borderRadius: BorderRadius.circular(7),
                                    onTap: () => setState(() => filter = value),
                                    child: AnimatedContainer(
                                      duration: V2Motion.of(
                                        context,
                                        const Duration(milliseconds: 200),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 8,
                                        horizontal: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: value == filter
                                            ? CartColors.aqua
                                            : V2.surface,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: Text(
                                        '${copy.filter(value)}${value == HistoryFilter.active ? ' (${copy.count(historyFilter(items, value).length)})' : ''}',
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        style: V2.text(
                                          10.5,
                                          color: value == filter
                                              ? V2.action
                                              : V2.muted,
                                          weight: value == filter
                                              ? FontWeight.w700
                                              : FontWeight.w400,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (history.isLoading && items != null)
                const LinearProgressIndicator(minHeight: 2),
              if (error != null && items != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 5,
                  ),
                  child: Text(
                    copy.refreshFailed,
                    style: V2.text(11, color: V2.muted),
                  ),
                ),
              Expanded(
                child: items == null
                    ? history.isLoading
                          ? const Center(child: CircularProgressIndicator())
                          : message(
                              copy,
                              offline ? copy.offline : copy.failed,
                              '',
                              icon: offline
                                  ? Icons.cloud_off_outlined
                                  : Icons.error_outline,
                              color: offline
                                  ? V2.muted
                                  : CartColors.destructive,
                              action: copy.retry,
                              onAction: refresh,
                            )
                    : items.isEmpty
                    ? message(
                        copy,
                        copy.empty,
                        copy.emptyBody,
                        action: copy.shopping,
                        onAction: () => context.go('/catalogue'),
                      )
                    : AnimatedSwitcher(
                        duration: V2Motion.of(
                          context,
                          const Duration(milliseconds: 200),
                        ),
                        child: list(items, copy, owner!),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget list(List<Order> orders, HistoryCopy copy, String owner) {
    final selected = historyFilter(orders, filter);
    final groups = filter == HistoryFilter.all
        ? [
            (
              copy.active,
              selected.where((o) => trackingActive(o.status)).toList(),
            ),
            (
              copy.past,
              selected.where((o) => !trackingActive(o.status)).toList(),
            ),
          ]
        : [
            (
              filter == HistoryFilter.active
                  ? copy.active
                  : copy.filter(filter),
              selected,
            ),
          ];
    final rows = <Object>[];
    for (final (heading, items) in groups) {
      if (items.isNotEmpty) {
        rows.add('$heading (${copy.count(items.length)})');
        rows.addAll(items);
      }
    }
    return RefreshIndicator(
      key: ValueKey('$owner-${filter.name}'),
      onRefresh: refresh,
      child: rows.isEmpty
          ? LayoutBuilder(
              builder: (_, constraints) => SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: constraints.maxHeight,
                  child: message(copy, copy.filterEmpty, copy.filterEmptyBody),
                ),
              ),
            )
          : ListView.builder(
              key: PageStorageKey('$owner-${filter.name}'),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
              itemCount: rows.length,
              itemBuilder: (_, index) {
                final row = rows[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: row is String
                      ? Text(
                          row,
                          style: V2.text(
                            14,
                            color: V2.ink,
                            weight: FontWeight.w700,
                          ),
                        )
                      : HistoryCard(
                          key: ValueKey((row as Order).id),
                          order: row,
                          open: () async {
                            await context.push('/orders/${row.id}');
                            if (mounted) await refresh();
                          },
                        ),
                );
              },
            ),
    );
  }

  Widget message(
    HistoryCopy copy,
    String title,
    String body, {
    IconData icon = Icons.inventory_2_outlined,
    Color color = V2.action,
    String? action,
    VoidCallback? onAction,
  }) => Center(
    child: SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: V2.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 46, color: color),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: V2.text(19, color: V2.ink, weight: FontWeight.w700),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                body,
                textAlign: TextAlign.center,
                style: V2.text(12.5, color: V2.muted),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onAction,
                  icon: Icon(
                    action == copy.shopping
                        ? Icons.shopping_bag_outlined
                        : Icons.refresh_rounded,
                    size: 20,
                  ),
                  label: Text(action),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
