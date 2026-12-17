import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import 'address_components.dart';
import 'address_copy.dart';
import 'address_selector.dart';

/// Resolve the exact owner-scoped address again after authentication or reload.
class AddressEditRoute extends ConsumerWidget {
  const AddressEditRoute({required this.addressId, super.key});
  final String addressId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(addressesProvider)
      .when(
        loading: () => const Scaffold(
          appBar: AddressHeader(),
          body: Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => Scaffold(
          appBar: const AddressHeader(),
          body: Center(
            child: FilledButton(
              onPressed: () => ref.invalidate(addressesProvider),
              child: Text(AddressCopy.of(context).retry),
            ),
          ),
        ),
        data: (items) {
          final address = items.where((a) => a.id == addressId).firstOrNull;
          if (address == null) {
            return Scaffold(
              appBar: const AddressHeader(),
              body: Center(
                child: Text(
                  AddressCopy.of(context).missing,
                  style: V2.of(context).text(16),
                ),
              ),
            );
          }
          return AddressEditorScreen(
            key: ValueKey(address.id),
            address: address,
          );
        },
      );
}
