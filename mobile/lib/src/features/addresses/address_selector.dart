import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../cart/cart_components.dart' show CartColors;
import '../../core/localized_text.dart';
import '../../core/app_settings.dart' show localCacheProvider;
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import 'address_editor_screen.dart';
export 'address_editor_screen.dart' show AddressEditorScreen;

bool shouldClearSelectedAddress({
  required String? selectedAddressId,
  required String deletedAddressId,
}) => selectedAddressId == deletedAddressId;

Future<String?> showAddressSelector(
  BuildContext context,
  WidgetRef ref, {
  bool selectForCheckout = true,
}) => context.push<String>(
  selectForCheckout ? '/addresses?intent=select' : '/addresses',
);

Future<void> selectDeliveryAddress(WidgetRef ref, Address address) async {
  final user = await ref.read(authProvider.future);
  if (user == null) return;
  await ref
      .read(localCacheProvider)
      .writeSelectedAddressId(user.id, address.id);
  ref.invalidate(selectedAddressIdProvider);
  // Checkout selection never updates the saved address or its default status.
}

Future<bool> deleteSavedAddress(
  BuildContext context,
  WidgetRef ref,
  Address address,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('حذف آدرس'),
      content: Text(
        DariStrings.t(
          'آدرس «${address.labelOrFallback}» حذف شود؟',
          'Delete “${address.labelOrFallback}”?',
          pashto: '«${address.labelOrFallback}» پته ړنګه شي؟',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('لغو'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: CartColors.destructive,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('حذف'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  try {
    final user = await ref.read(authProvider.future);
    final selectedId = user == null
        ? null
        : await ref.read(localCacheProvider).readSelectedAddressId(user.id);
    await ref.read(apiClientProvider).delete('/addresses/${address.id}/');
    if (user != null &&
        shouldClearSelectedAddress(
          selectedAddressId: selectedId,
          deletedAddressId: address.id,
        )) {
      await ref.read(localCacheProvider).deleteSelectedAddressId(user.id);
    }
    ref.invalidate(addressesProvider);
    ref.invalidate(selectedAddressIdProvider);
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            DariStrings.t(
              'آدرس حذف نشد. دوباره کوشش کنید.',
              'Could not delete the address. Try again.',
            ),
          ),
        ),
      );
    }
    return false;
  }
}

Future<void> showAddressEditor(
  BuildContext context,
  WidgetRef ref, {
  Address? address,
  double? initialLatitude,
  double? initialLongitude,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => AddressEditorScreen(
      address: address,
      initialLatitude: initialLatitude,
      initialLongitude: initialLongitude,
    ),
  ),
);

extension on Address {
  String get labelOrFallback => label.isEmpty ? 'آدرس تحویل' : label;
}
