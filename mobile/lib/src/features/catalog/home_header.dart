import '../../presentation/v2/tokens.dart';
import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import '../../core/widgets.dart' show DarmaltonWordmark;
import '../../core/strings.dart';

/// Location, original wordmark/menu and notifications share one compact row.
class HomeAppBar extends StatelessWidget implements PreferredSizeWidget {
  const HomeAppBar({
    required this.showNotifications,
    required this.unreadNotifications,
    required this.onNotifications,
    required this.onMenu,
    this.addressLabel,
    this.onAddress,
    super.key,
  });
  final bool showNotifications;
  final int unreadNotifications;
  final VoidCallback onNotifications, onMenu;
  final String? addressLabel;
  final VoidCallback? onAddress;
  @override
  Size get preferredSize => const Size.fromHeight(48);
  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: 48,
    backgroundColor: V2.of(context).panel,
    surfaceTintColor: Colors.transparent,
    automaticallyImplyLeading: false,
    titleSpacing: 10,
    title: Directionality(
      textDirection: TextDirection.ltr,
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: InkWell(
              key: const Key('home-address'),
              onTap: onAddress,
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const Icon(
                      StitchSymbols.locationOn,
                      size: 19,
                      color: Color(0xFF123D49),
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        addressLabel ??
                            DariStrings.t('آدرس تحویل', 'Delivery address'),
                        textDirection: DariStrings.isEnglish
                            ? TextDirection.ltr
                            : TextDirection.rtl,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.3,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF18323C),
                        ),
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_down, size: 13),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            flex: 5,
            child: Tooltip(
              message: DariStrings.t('منوی حساب', 'Account menu'),
              child: InkWell(
                key: const Key('account-menu-button'),
                onTap: onMenu,
                borderRadius: BorderRadius.circular(8),
                child: const SizedBox(
                  height: 48,
                  child: Center(
                    child: DarmaltonWordmark(
                      key: Key('home-wordmark'),
                      height: 30,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          if (showNotifications)
            IconButton(
              key: const Key('notification-button'),
              tooltip: DariStrings.translate('اعلان‌ها'),
              onPressed: onNotifications,
              iconSize: 23,
              icon: Badge(
                isLabelVisible: unreadNotifications > 0,
                label: Text('$unreadNotifications'),
                child: const Icon(
                  Icons.notifications_none_rounded,
                  color: Color(0xFF123D49),
                ),
              ),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    ),
  );
}

class HomeSearch extends StatelessWidget {
  const HomeSearch({super.key});
  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFEEF3F6),
    borderRadius: BorderRadius.circular(10),
    child: InkWell(
      key: const Key('home-search'),
      onTap: () => context.push('/search'),
      borderRadius: BorderRadius.circular(10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 42),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  DariStrings.t(
                    'جستجوی دوا، مکمل، برند و ...',
                    'Search medicines, supplements, brands…',
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: Color(0xFF81919F),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                StitchSymbols.search,
                size: 22,
                color: Color(0xFF123D49),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
