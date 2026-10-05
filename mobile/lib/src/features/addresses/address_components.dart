import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/design_system.dart' show DarmaltonColors;
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../presentation/v2/motion.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/top_bar.dart' show V2Wordmark;
import 'address_copy.dart';

class AddressHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AddressHeader({super.key});
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread =
        ref
            .watch(notificationsProvider)
            .value
            ?.where((n) => !n.isRead)
            .length ??
        0;
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      toolbarHeight: 64,
      title: SizedBox(
        height: 64,
        child: Stack(
          children: [
            const Center(child: V2Wordmark()),
            Positioned(
              left: 8,
              top: 8,
              child: IconButton(
                key: const Key('address-back'),
                tooltip: AddressCopy.of(context).back,
                onPressed: () {
                  if (Navigator.of(context).canPop()) Navigator.pop(context);
                },
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  textDirection: TextDirection.ltr,
                  size: 23,
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                tooltip: DariStrings.t('اعلان‌ها', 'Notifications'),
                onPressed: () => context.push('/notifications'),
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(
                    Icons.notifications_none_outlined,
                    size: 24,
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

IconData addressIcon(String label) => switch (label.trim().toLowerCase()) {
  'home' || 'خانه' => Icons.home_outlined,
  'work' || 'محل کار' || 'کار' => Icons.work_outline_rounded,
  'family' || 'خانواده' => Icons.people_outline_rounded,
  _ => Icons.location_on_outlined,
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
    final area = <String>{
      address.city.trim(),
      address.province.trim(),
    }.where((part) => part.isNotEmpty).join(', ');
    final locality = [
      area,
      copy.country(address.countryCode),
    ].where((part) => part.isNotEmpty).join(', ');
    return ValueListenableBuilder<String?>(
      valueListenable: busy,
      builder: (context, working, _) => Semantics(
        button: true,
        selected: selected,
        child: AnimatedContainer(
          duration: V2Motion.of(context, const Duration(milliseconds: 180)),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? V2.action : V2.line),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: ValueKey('address-${address.id}'),
              onTap: working == null ? onTap : null,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: const BoxDecoration(
                        color: DarmaltonColors.mint,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        addressIcon(address.label),
                        color: V2.action,
                        size: 27,
                      ),
                    ),
                    const SizedBox(width: 14),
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
                                    16,
                                    weight: FontWeight.w700,
                                    color: V2.ink,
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
                                    color: DarmaltonColors.mintStrong,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    copy.defaultLabel,
                                    style: V2.text(
                                      12,
                                      color: V2.success,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            address.streetAddress,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: V2.text(14, color: V2.muted),
                          ),
                          if (locality.isNotEmpty)
                            Text(
                              locality,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(14, color: V2.muted),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (working == address.id)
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
                        color: V2.muted,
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
