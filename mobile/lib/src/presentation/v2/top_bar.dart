import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import 'tokens.dart';

class V2Wordmark extends StatelessWidget {
  const V2Wordmark({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: DariStrings.appName,
    child: SizedBox(
      width: 112,
      height: 42,
      // Enlarge the supplied artwork, including its lettering. No redraw/mirror.
      child: Center(
        child: Image.asset(
          'assets/branding/darmalton-wordmark.png',
          width: 112,
          fit: BoxFit.contain,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class V2TopBar extends StatelessWidget implements PreferredSizeWidget {
  const V2TopBar({
    required this.onMenu,
    required this.onAddress,
    required this.onNotifications,
    required this.addressLabel,
    this.unread = 0,
    this.showNotifications = true,
    super.key,
  });
  final VoidCallback onMenu, onAddress, onNotifications;
  final String addressLabel;
  final int unread;
  final bool showNotifications;
  @override
  Size get preferredSize => const Size.fromHeight(64);
  @override
  Widget build(BuildContext context) => AppBar(
    toolbarHeight: 64,
    centerTitle: false,
    automaticallyImplyLeading: false,
    titleSpacing: 12,
    title: Row(
      children: [
        InkWell(
          key: const Key('account-menu-button'),
          onTap: onMenu,
          borderRadius: V2.cardRadius,
          child: Tooltip(
            message: DariStrings.t('منوی حساب', 'Account menu'),
            child: const SizedBox(
              height: 52,
              child: V2Wordmark(key: Key('home-wordmark')),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: InkWell(
            key: const Key('home-address'),
            onTap: onAddress,
            borderRadius: V2.cardRadius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 20,
                    color: V2.action,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DariStrings.t('تحویل به', 'Deliver to'),
                          style: V2.text(11, color: V2.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          addressLabel,
                          style: V2.text(
                            12,
                            weight: FontWeight.w600,
                            color: V2.ink,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down,
                    size: 16,
                    color: V2.action,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (showNotifications)
          IconButton(
            key: const Key('notification-button'),
            tooltip: DariStrings.translate('اعلان‌ها'),
            onPressed: onNotifications,
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_none_outlined, size: 24),
            ),
          ),
      ],
    ),
  );
}

class V2SearchEntry extends StatelessWidget {
  const V2SearchEntry({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return SearchBar(
      key: const Key('home-search'),
      onTap: () => context.push('/search'),
      readOnly: true,
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: const WidgetStatePropertyAll(V2.surface),
      shape: const WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: V2.cardRadius),
      ),
      constraints: const BoxConstraints(minHeight: 48),
      leading: const Icon(Icons.search, color: V2.action),
      hintText: DariStrings.t(
        'جستجوی دوا، محصولات صحی، برند…',
        'Search medicines, health products, brands…',
      ),
      hintStyle: WidgetStatePropertyAll(V2.text(13, color: V2.muted)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14),
      ),
    );
  }
}
