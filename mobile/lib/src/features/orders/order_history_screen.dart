import '../../core/customer_navigation.dart';
import '../../presentation/v2/navigation.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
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
        backgroundColor: V2.of(context).surface,
        bottomNavigationBar: V2Navigation(
          destination: CustomerDestination.orders,
          languageCode: Localizations.localeOf(context).languageCode,
        ),
        appBar: TrackingHeader(
          back: back,
          title: copy.title,
          listRefreshLabel: copy.refresh,
          onListRefresh: history.isLoading ? null : refresh,
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (items != null && items.isNotEmpty) ...[
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final value in HistoryFilter.values)
                              Padding(
                                padding: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                child: ChoiceChip(
                                  key: ValueKey('history-filter-${value.name}'),
                                  showCheckmark: false,
                                  label: Text(
                                    '${copy.filter(value)}${value == HistoryFilter.all ? ' (${copy.count(items.length)})' : ''}',
                                    style: V2.text(
                                      11,
                                      color: value == filter
                                          ? Colors.white
                                          : V2.of(context).ink,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                  selected: value == filter,
                                  selectedColor: V2.action,
                                  backgroundColor: V2.of(context).panel,
                                  side: BorderSide(color: V2.of(context).line),
                                  onSelected: (_) =>
                                      setState(() => filter = value),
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
                    style: V2.text(11, color: V2.of(context).muted),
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
                                  : StitchSymbols.error,
                              color: offline
                                  ? V2.of(context).muted
                                  : V2.of(context).danger,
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
                            color: V2.of(context).ink,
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
              decoration: BoxDecoration(
                color: V2.of(context).surface,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 46, color: color),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: V2.text(
                19,
                color: V2.of(context).ink,
                weight: FontWeight.w700,
              ),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                body,
                textAlign: TextAlign.center,
                style: V2.text(12.5, color: V2.of(context).muted),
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
                        ? StitchSymbols.shoppingBag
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
