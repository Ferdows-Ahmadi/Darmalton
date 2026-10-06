import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api_client.dart';
import '../../core/auth_gate.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import '../addresses/address_components.dart' show AddressHeader;
import '../addresses/address_selector.dart';
import '../cart/cart_components.dart' show cartCount;
import 'checkout_components.dart';
import 'checkout_copy.dart';
import 'checkout_readiness.dart';

String? resolveCheckoutAddressId({
  required List<Address> addresses,
  required String? currentId,
  required String? persistedId,
  required bool selectionInitialized,
  required bool persistedSelectionLoaded,
}) {
  if (addresses.isEmpty) return null;
  final currentIsValid = addresses.any((item) => item.id == currentId);
  if (selectionInitialized && currentIsValid) return currentId;
  if (!persistedSelectionLoaded) return currentIsValid ? currentId : null;
  final persistedIsValid = addresses.any((item) => item.id == persistedId);
  if (persistedIsValid) return persistedId;
  return addresses.where((item) => item.isDefault).firstOrNull?.id ??
      addresses.first.id;
}

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});
  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  String? _selected;
  bool _selectionInitialized = false, _busy = false;
  String? _error;

  Future<void> _refresh() async {
    ref.invalidate(addressesProvider);
    ref.invalidate(checkoutRxProvider);
    await ref.read(cartProvider.notifier).refresh();
  }

  Future<void> _changeAddress() async {
    if (ref.read(authProvider).value == null) {
      context.push(authenticationLocation('login', '/checkout'));
      return;
    }
    final selected = await showAddressSelector(context, ref);
    if (!mounted) return;
    if (selected != null) {
      setState(() {
        _selected = selected;
        _selectionInitialized = true;
        _error = null;
      });
    }
  }

  Future<void> _editCart() async {
    await context.push('/cart');
    if (mounted) await _refresh();
  }

  Future<void> _prescription() async {
    await context.push('/prescription');
    if (mounted) await _refresh();
  }

  String _issue(CheckoutCopy copy, CheckoutCartIssue issue) => switch (issue) {
    CheckoutCartIssue.empty => copy.empty,
    CheckoutCartIssue.stock => copy.stock,
    CheckoutCartIssue.price => copy.price,
  };

  Future<void> _confirmAndPlaceOrder() async {
    if (_busy || _selected == null) return;
    final copy = CheckoutCopy.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(copy.place),
        content: Text(copy.confirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(copy.cancel),
          ),
          FilledButton(
            key: const Key('checkout-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(copy.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    final addressId = _selected;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final user = await ref.read(authProvider.future);
      if (user == null) throw ApiException(copy.identity);
      final api = ref.read(apiClientProvider);
      // Re-read the owner-scoped exact address and latest cart before submission.
      // Server transaction remains the final authority for FEFO/prices/stock/Rx.
      final address = await api.get<Map<String, dynamic>>(
        '/addresses/$addressId/',
      );
      if (address.data?['id'] != addressId) {
        throw ApiException(copy.missingAddress);
      }
      await ref.read(cartProvider.notifier).refresh();
      final current = ref.read(cartProvider);
      if (current.hasError || !current.hasValue) {
        throw ApiException(copy.loadFailure);
      }
      final issue = checkoutCartIssue(current.requireValue);
      if (issue != null) throw ApiException(_issue(copy, issue));
      if (!await verifyCheckoutPrescriptions(api, current.requireValue)) {
        throw ApiException(copy.rxBody);
      }
      final response = await api.post<Map<String, dynamic>>(
        '/orders/',
        data: {'address_id': addressId},
      );
      final order = Order.fromJson(response.data!);
      ref.invalidate(ordersProvider);
      ref.invalidate(cartProvider);
      if (mounted) context.go('/orders/${order.id}/confirmation', extra: order);
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await ref.read(authProvider.notifier).sessionExpired();
      }
      if (mounted) {
        setState(
          () => _error = error.statusCode == 401
              ? copy.identity
              : copy.language == 'en'
              ? error.message
              : copy.failure,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _error = copy.failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final copy = CheckoutCopy.of(context);
    final auth = ref.watch(authProvider);
    final addresses = ref.watch(addressesProvider);
    final persisted = ref.watch(selectedAddressIdProvider);
    final cart = ref.watch(cartProvider);
    final offline = ref.watch(offlineProvider);
    final records = addresses.value ?? const <Address>[];
    if (addresses.hasValue) {
      _selected = resolveCheckoutAddressId(
        addresses: records,
        currentId: _selected,
        persistedId: persisted.value,
        selectionInitialized: _selectionInitialized,
        persistedSelectionLoaded: persisted.hasValue,
      );
      if (_selected != null) _selectionInitialized = true;
      if (records.isEmpty) _selectionInitialized = false;
    }
    final selected = records.where((a) => a.id == _selected).firstOrNull;
    final value = cart.value;
    final hasRx =
        value?.items.any((line) => line.medicine.prescriptionRequired) == true;
    final rx = hasRx
        ? ref.watch(checkoutRxProvider(value!))
        : const AsyncData(true);
    final issue = value == null ? null : checkoutCartIssue(value);
    final ready =
        auth.value != null &&
        selected != null &&
        cart.hasValue &&
        !cart.hasError &&
        !cart.isLoading &&
        !addresses.hasError &&
        !addresses.isLoading &&
        rx.value == true &&
        !rx.hasError &&
        !rx.isLoading &&
        issue == null &&
        !offline &&
        !_busy;
    final border = const BorderSide(color: V2.line);
    Widget section(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      sliver: SliverToBoxAdapter(child: child),
    );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: const AddressHeader(),
        body: SafeArea(
          top: false,
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          copy.title,
                          style: V2.text(
                            26,
                            color: V2.ink,
                            weight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          copy.subtitle,
                          style: V2.text(14, color: V2.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                section(
                  CheckoutAddress(
                    address: selected,
                    authenticated: auth.value != null,
                    onChange: _busy ? null : _changeAddress,
                  ),
                ),
                if (auth.isLoading || addresses.isLoading || cart.isLoading)
                  section(const LinearProgressIndicator(minHeight: 2)),
                if (addresses.hasError || cart.hasError || auth.hasError)
                  section(
                    CheckoutMessage(
                      message: copy.loadFailure,
                      error: !offline,
                      action: CheckoutAction(
                        label: copy.retry,
                        onPressed: _busy ? null : _refresh,
                      ),
                    ),
                  ),
                if (value != null) ...[
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                        decoration: BoxDecoration(
                          border: Border(
                            top: border,
                            left: border,
                            right: border,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(12),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                copy.items(cartCount(value.items.length)),
                                style: V2.text(
                                  16,
                                  color: V2.ink,
                                  weight: FontWeight.w700,
                                ),
                              ),
                            ),
                            CheckoutAction(
                              key: const Key('checkout-edit-cart'),
                              label: copy.editCart,
                              onPressed: _busy ? null : _editCart,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList.builder(
                      itemCount: value.items.length,
                      itemBuilder: (context, index) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          border: Border(left: border, right: border),
                        ),
                        child: Column(
                          children: [
                            if (index > 0)
                              const Divider(height: 1, color: V2.line),
                            CheckoutItem(item: value.items[index]),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    sliver: SliverToBoxAdapter(
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          border: Border(
                            left: border,
                            right: border,
                            bottom: border,
                          ),
                          borderRadius: const BorderRadius.vertical(
                            bottom: Radius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasRx)
                    section(
                      CheckoutPrescription(
                        valid: rx.value == true,
                        loading: rx.isLoading,
                        failed: rx.hasError,
                        onPressed: _busy
                            ? null
                            : rx.hasError
                            ? () => ref.invalidate(checkoutRxProvider(value))
                            : _prescription,
                      ),
                    ),
                ],
                section(const CheckoutPayment()),
                if (value != null) section(CheckoutSummary(cart: value)),
                if (issue != null)
                  section(
                    CheckoutMessage(
                      message: _issue(copy, issue),
                      action: CheckoutAction(
                        label: copy.editCart,
                        onPressed: _busy ? null : _editCart,
                      ),
                    ),
                  ),
                if (offline)
                  section(
                    CheckoutMessage(
                      message: copy.offline,
                      action: CheckoutAction(
                        label: copy.retry,
                        onPressed: _busy ? null : _refresh,
                      ),
                    ),
                  ),
                if (_error != null)
                  section(
                    CheckoutMessage(
                      key: const Key('checkout-error'),
                      message: _error!,
                      error: true,
                    ),
                  ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
                  sliver: SliverToBoxAdapter(
                    child: FilledButton(
                      key: const Key('checkout-place'),
                      onPressed: ready ? _confirmAndPlaceOrder : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: V2.action,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (_busy)
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            ),
                          if (_busy) const SizedBox(width: 10),
                          Text(
                            _busy ? copy.placing : copy.place,
                            style: V2.text(
                              16,
                              color: ready || _busy ? Colors.white : V2.muted,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Icon(Icons.arrow_forward_rounded, size: 22),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
