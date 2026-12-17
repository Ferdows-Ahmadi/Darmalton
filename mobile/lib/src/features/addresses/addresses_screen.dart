import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/providers.dart';
import '../../core/models.dart';
import '../../core/widgets.dart' show MainScaffold, CustomerDestination;
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/motion.dart';
import 'address_components.dart';
import 'address_copy.dart';
import 'address_selector.dart';

class AddressesScreen extends ConsumerStatefulWidget {
  const AddressesScreen({this.selectForCheckout = false, super.key});
  final bool selectForCheckout;
  @override
  ConsumerState<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends ConsumerState<AddressesScreen> {
  final busy = ValueNotifier<String?>(null);
  @override
  void dispose() {
    busy.dispose();
    super.dispose();
  }

  Future<void> _open(Address address) async {
    if (!widget.selectForCheckout) {
      context.push('/addresses/${address.id}/edit');
      return;
    }
    busy.value = address.id;
    try {
      await selectDeliveryAddress(ref, address);
      if (!mounted) return;
      final duration = V2Motion.of(context, const Duration(milliseconds: 180));
      await Future<void>.delayed(duration);
      if (!mounted) return;
      if (context.canPop()) {
        context.pop(address.id);
      } else {
        // Authentication may restore this exact intent without a route below it.
        context.go('/checkout');
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AddressCopy.of(context).failure)),
        );
      }
    } finally {
      if (mounted) busy.value = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = AddressCopy.of(context);
    final addresses = ref.watch(addressesProvider);
    final offline = ref.watch(offlineProvider);
    final intent = widget.selectForCheckout ? 'select' : 'manage';
    final add = SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        key: const Key('address-add'),
        onPressed: offline
            ? null
            : () => context.push('/addresses/new?intent=$intent'),
        style: FilledButton.styleFrom(
          backgroundColor: V2.action,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        icon: const Icon(Icons.add_rounded, size: 24),
        label: Text(
          copy.add,
          style: V2.text(16, color: Colors.white, weight: FontWeight.w600),
        ),
      ),
    );
    return MainScaffold(
      showBottomNavigation: false,
      destination: widget.selectForCheckout
          ? CustomerDestination.cart
          : CustomerDestination.account,
      child: Scaffold(
        appBar: const AddressHeader(),
        backgroundColor: V2.of(context).surface,
        bottomNavigationBar: addresses.value?.isNotEmpty == true
            ? SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: add,
              )
            : null,
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(addressesProvider);
              await ref.read(addressesProvider.future);
            },
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                  sliver: SliverToBoxAdapter(
                    child: Container(
                      decoration: BoxDecoration(
                        color: V2.of(context).tint,
                        borderRadius: V2.cardRadius,
                      ),
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Icon(
                            StitchSymbols.localShipping,
                            color: V2.of(context).action,
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              copy.t(
                                'روش و کرایۀ تحویل پس از انتخاب آدرس در صفحۀ پرداخت مشخص می‌شود.',
                                'Delivery options and fees are shown at checkout for your selected address.',
                              ),
                              style: V2.text(12, color: V2.of(context).ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (offline)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: V2.of(context).ice,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          copy.offline,
                          style: V2.of(context).text(13),
                        ),
                      ),
                    ),
                  ),
                ...addresses.when(
                  loading: () => [
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ],
                  error: (_, _) => [
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              offline
                                  ? Icons.wifi_off_outlined
                                  : StitchSymbols.error,
                              color: offline
                                  ? V2.of(context).muted
                                  : V2.of(context).danger,
                              size: 34,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              copy.failure,
                              style: V2.text(16, color: V2.of(context).ink),
                            ),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () =>
                                  ref.invalidate(addressesProvider),
                              child: Text(copy.retry),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  data: (items) => items.isEmpty
                      ? [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                24,
                                20,
                                32,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircleAvatar(
                                    radius: 30,
                                    backgroundColor: V2.of(context).ice,
                                    child: Icon(
                                      StitchSymbols.locationOn,
                                      color: V2.of(context).action,
                                      size: 30,
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    copy.emptyTitle,
                                    style: V2.text(
                                      20,
                                      color: V2.of(context).ink,
                                      weight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    copy.emptyBody,
                                    textAlign: TextAlign.center,
                                    style: V2.text(
                                      14,
                                      color: V2.of(context).muted,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  add,
                                ],
                              ),
                            ),
                          ),
                        ]
                      : [
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            sliver: SliverList.builder(
                              itemCount: items.length,
                              itemBuilder: (context, index) => Padding(
                                key: ValueKey(items[index].id),
                                padding: const EdgeInsets.only(bottom: 10),
                                child: SavedAddressCard(
                                  address: items[index],
                                  selecting: widget.selectForCheckout,
                                  busy: busy,
                                  onTap: offline && !widget.selectForCheckout
                                      ? null
                                      : () => _open(items[index]),
                                ),
                              ),
                            ),
                          ),
                        ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
