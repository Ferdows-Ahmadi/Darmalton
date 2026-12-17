import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import 'address_selector.dart' show deleteSavedAddress;
import 'address_copy.dart';

class AddressHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AddressHeader({this.title, super.key});
  final String? title;
  @override
  Size get preferredSize => const Size.fromHeight(52);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return WorkflowHeader(
      title ?? AddressCopy.of(context).title,
      backKey: const Key('address-back'),
      fallback: '/profile',
    );
  }
}

IconData addressIcon(String label) => switch (label.trim().toLowerCase()) {
  'home' || 'خانه' => Icons.home_outlined,
  'work' || 'محل کار' || 'کار' => Icons.work_outline_rounded,
  'family' || 'خانواده' => Icons.people_outline_rounded,
  _ => StitchSymbols.locationOn,
};

class SavedAddressCard extends ConsumerWidget {
  const SavedAddressCard({
    required this.address,
    required this.selecting,
    required this.busy,
    required this.onTap,
    super.key,
  });
  final Address address;
  final bool selecting;
  final ValueNotifier<String?> busy;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = AddressCopy.of(context);
    final selected =
        selecting &&
        ref.watch(
          selectedAddressIdProvider.select(
            (value) => value.value == address.id,
          ),
        );
    final locality = [
      address.district.trim(),
      address.city.trim(),
      address.province.trim(),
    ].where((part) => part.isNotEmpty).toSet().join('، ');
    return ValueListenableBuilder<String?>(
      valueListenable: busy,
      builder: (context, working, _) => Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: V2Motion.of(context, const Duration(milliseconds: 180)),
          decoration: BoxDecoration(
            color: V2.of(context).panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected || address.isDefault
                  ? V2.of(context).action
                  : V2.of(context).line,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('address-${address.id}'),
              onTap: working == null ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: address.isDefault
                            ? V2.of(context).tint
                            : V2.of(context).ice,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        addressIcon(address.label),
                        color: V2.of(context).action,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  copy.label(address.label),
                                  style: V2.text(
                                    13,
                                    weight: FontWeight.w700,
                                    color: V2.of(context).ink,
                                  ),
                                ),
                              ),
                              if (address.isDefault)
                                Container(
                                  key: ValueKey(
                                    'address-default-${address.id}',
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: V2.action,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    copy.defaultLabel,
                                    style: V2.text(
                                      10,
                                      color: Colors.white,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          if (locality.isNotEmpty)
                            Text(
                              locality,
                              style: V2.text(11, color: V2.of(context).muted),
                            ),
                          Text(
                            address.streetAddress.trim().isEmpty &&
                                    address.latitude != null
                                ? '${address.latitude}, ${address.longitude}'
                                : address.streetAddress,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: V2.text(12, color: V2.of(context).ink),
                          ),
                          if (address.deliveryInstructions.trim().isNotEmpty)
                            Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: V2.of(context).ice,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                address.deliveryInstructions,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: V2.text(11, color: V2.of(context).muted),
                              ),
                            ),
                          if (!address.isDefault && !selecting && onTap != null)
                            TextButton(
                              key: ValueKey(
                                'address-make-default-${address.id}',
                              ),
                              onPressed: working != null
                                  ? null
                                  : () async {
                                      busy.value = address.id;
                                      try {
                                        await ref
                                            .read(apiClientProvider)
                                            .patch<Map<String, dynamic>>(
                                              '/addresses/${address.id}/',
                                              data: {'is_default': true},
                                            );
                                        if (context.mounted) {
                                          ref.invalidate(addressesProvider);
                                        }
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(copy.saveFailure),
                                            ),
                                          );
                                        }
                                      } finally {
                                        if (context.mounted) busy.value = null;
                                      }
                                    },
                              child: Text(
                                copy.setDefault,
                                style: V2.text(
                                  11,
                                  color: V2.of(context).action,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!selecting && onTap != null)
                      LayoutBuilder(
                        builder: (context, constraints) => Flex(
                          direction:
                              MediaQuery.sizeOf(context).width < 350 ||
                                  MediaQuery.textScalerOf(context).scale(12) >
                                      16
                              ? Axis.vertical
                              : Axis.horizontal,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(StitchSymbols.edit, size: 17),
                              style: IconButton.styleFrom(
                                backgroundColor: V2.of(context).ice,
                              ),
                              tooltip: copy.editTitle,
                              onPressed: working == null ? onTap : null,
                            ),
                            IconButton(
                              icon: const Icon(StitchSymbols.delete, size: 17),
                              style: IconButton.styleFrom(
                                backgroundColor: V2.of(context).ice,
                              ),
                              tooltip: copy.delete,
                              onPressed: working != null
                                  ? null
                                  : () async {
                                      busy.value = address.id;
                                      try {
                                        await deleteSavedAddress(
                                          context,
                                          ref,
                                          address,
                                        );
                                      } finally {
                                        if (context.mounted) busy.value = null;
                                      }
                                    },
                            ),
                          ],
                        ),
                      )
                    else if (working == address.id)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? Icons.chevron_left_rounded
                            : Icons.chevron_right_rounded,
                        size: 22,
                        textDirection: TextDirection.ltr,
                        color: V2.of(context).muted,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
