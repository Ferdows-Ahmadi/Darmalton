import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import 'tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';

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

/// Physical geometry is deliberately LTR; copy retains the ambient locale.
class V2CustomerTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const V2CustomerTopBar({
    this.back = false,
    this.homeSearchProgress,
    super.key,
  });
  final bool back;
  final double? homeSearchProgress;
  @override
  Size get preferredSize => Size.fromHeight(back ? 104 : 64);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).value;
    final unread = user == null
        ? 0
        : ref
                  .watch(notificationsProvider)
                  .value
                  ?.where((n) => !n.isRead)
                  .length ??
              0;
    if (homeSearchProgress != null) {
      final opacity = ((homeSearchProgress! - .8) / .2).clamp(0.0, 1.0);
      final active = homeSearchProgress! >= .8;
      return AppBar(
        automaticallyImplyLeading: false,
        toolbarHeight: 52,
        titleSpacing: 0,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: SizedBox(
          height: 52,
          child: Stack(
            children: [
              const Center(child: V2Wordmark(key: Key('home-wordmark'))),
              Positioned(
                left: 8,
                top: 0,
                child: IconButton(
                  key: const Key('account-menu-button'),
                  style: IconButton.styleFrom(fixedSize: const Size(52, 52)),
                  tooltip: DariStrings.t('حساب کاربری', 'Account'),
                  onPressed: () => context.push('/profile'),
                  icon: const CircleAvatar(
                    radius: 18,
                    backgroundColor: V2.surface,
                    child: Icon(Icons.person_outline_rounded, color: V2.ink),
                  ),
                ),
              ),
              Positioned(
                right: 8,
                top: 0,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    children: [
                      ExcludeSemantics(
                        excluding: !active,
                        child: IgnorePointer(
                          ignoring: !active,
                          child: Opacity(
                            opacity: opacity,
                            child: Transform.scale(
                              scale: .92 + opacity * .08,
                              child: IconButton(
                                key: const Key('collapsed-home-search'),
                                style: IconButton.styleFrom(
                                  fixedSize: const Size(48, 52),
                                ),
                                tooltip: DariStrings.t('جستجو', 'Search'),
                                onPressed: () => context.push('/search'),
                                icon: const Icon(
                                  Icons.search_rounded,
                                  size: 25,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('notification-button'),
                        style: IconButton.styleFrom(
                          fixedSize: const Size(52, 52),
                        ),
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
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 64,
      titleSpacing: 8,
      title: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          children: [
            IconButton(
              style: IconButton.styleFrom(fixedSize: const Size(52, 52)),
              key: const Key('account-menu-button'),
              tooltip: DariStrings.t('حساب کاربری', 'Account'),
              onPressed: () => context.push('/profile'),
              icon: const CircleAvatar(
                radius: 18,
                backgroundColor: V2.surface,
                child: Icon(
                  Icons.person_outline_rounded,
                  color: V2.ink,
                  size: 23,
                ),
              ),
            ),
            const Expanded(
              child: Center(child: V2Wordmark(key: Key('home-wordmark'))),
            ),
            IconButton(
              style: IconButton.styleFrom(fixedSize: const Size(52, 52)),
              key: const Key('notification-button'),
              tooltip: DariStrings.t('اعلان‌ها', 'Notifications'),
              onPressed: () => context.push('/notifications'),
              icon: Badge(
                isLabelVisible: unread > 0,
                label: Text('$unread'),
                child: const Icon(Icons.notifications_none_outlined, size: 24),
              ),
            ),
          ],
        ),
      ),
      bottom: back
          ? PreferredSize(
              preferredSize: const Size.fromHeight(40),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  key: const Key('listing-back'),
                  tooltip: DariStrings.t('بازگشت', 'Back'),
                  style: IconButton.styleFrom(
                    fixedSize: const Size(48, 40),
                    padding: EdgeInsets.zero,
                  ),
                  onPressed: () {
                    if (context.canPop()) context.pop();
                  },
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    textDirection: TextDirection.ltr,
                    size: 21,
                  ),
                ),
              ),
            )
          : null,
    );
  }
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
      constraints: const BoxConstraints(minHeight: 44, maxHeight: 44),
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
