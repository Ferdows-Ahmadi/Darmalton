import '../../core/customer_demo.dart';
import '../../core/customer_navigation.dart' show openCustomerLocation;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/strings.dart';
import 'tokens.dart';
import 'motion.dart';
import 'money.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import '../../features/notifications/notification_data.dart';

class V2Wordmark extends StatelessWidget {
  const V2Wordmark({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Semantics(
      image: true,
      label: DariStrings.appName,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: customerDemo ? 88 : 112,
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
            if (customerDemo)
              Text(
                DariStrings.t('آزمایشی', 'Demo'),
                style: V2.text(10, color: V2.muted),
              ),
          ],
        ),
      ),
    );
  }
}

/// Keep the brand toolbar anchored; nested navigation follows reading direction.
class V2CustomerTopBar extends ConsumerWidget implements PreferredSizeWidget {
  const V2CustomerTopBar({
    this.back = false,
    this.showSearch = false,
    this.homeSearchProgress,
    this.homeToolbarHeight = 52,
    super.key,
  }) : assert(homeToolbarHeight >= 44);
  final bool back;
  final bool showSearch;
  final double? homeSearchProgress;
  final double homeToolbarHeight;
  @override
  Size get preferredSize =>
      Size.fromHeight(homeSearchProgress != null ? homeToolbarHeight : 52);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Localizations.localeOf(context);
    final user = ref.watch(authProvider).value;
    final unread = user == null ? 0 : ref.watch(unreadCountProvider).value ?? 0;
    final home = homeSearchProgress != null;
    final active = home ? homeSearchProgress! >= 1 : showSearch;
    final height = home ? homeToolbarHeight : 52.0;
    final lang = Localizations.localeOf(context).languageCode;
    Widget action(
      String key,
      String tip,
      IconData icon,
      VoidCallback tap, {
      int count = 0,
    }) {
      return IconButton(
        key: Key(key),
        tooltip: tip,
        onPressed: tap,
        style: IconButton.styleFrom(
          minimumSize: const Size(44, 44),
          fixedSize: Size(home ? 44 : 48, height),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: Badge(
          isLabelVisible: count > 0,
          backgroundColor: V2.action,
          label: Text(formatV2Count(count, lang)),
          child: Icon(icon, size: 22, color: V2.ink),
        ),
      );
    }

    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: height,
      titleSpacing: 0,
      backgroundColor: V2.surface,
      surfaceTintColor: Colors.transparent,
      title: Padding(
        padding: EdgeInsetsDirectional.only(start: back ? 0 : 8, end: 6),
        child: Row(
          children: [
            if (back)
              action(
                'listing-back',
                DariStrings.t('بازگشت', 'Back'),
                Icons.arrow_back_rounded,
                () => context.canPop()
                    ? context.pop()
                    : context.go('/categories'),
              ),
            const Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: V2Wordmark(key: Key('home-wordmark')),
              ),
            ),
            if (home || showSearch)
              ExcludeSemantics(
                excluding: !active,
                child: IgnorePointer(
                  ignoring: !active,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: active ? 1 : 0),
                    duration: V2Motion.of(context, V2Motion.quick),
                    builder: (_, value, child) =>
                        Opacity(opacity: active ? value : 0, child: child),
                    child: action(
                      'collapsed-home-search',
                      DariStrings.t('جستجو', 'Search'),
                      Icons.search_rounded,
                      () => context.push('/search'),
                    ),
                  ),
                ),
              ),
            Consumer(
              builder: (_, observer, _) {
                final count = observer.watch(
                  cartProvider.select((cart) => cart.value?.items.length ?? 0),
                );
                return action(
                  'header-cart',
                  DariStrings.t('سبد خرید', 'Cart'),
                  Icons.shopping_bag_outlined,
                  () {
                    if (GoRouterState.of(context).uri.path != '/cart') {
                      context.push('/cart');
                    }
                  },
                  count: count,
                );
              },
            ),
            action(
              'notification-button',
              DariStrings.t('اعلان‌ها', 'Notifications'),
              Icons.notifications_none_outlined,
              () => context.push('/notifications'),
              count: unread,
            ),
            if (!back)
              action(
                'account-menu-button',
                DariStrings.t('حساب کاربری', 'Account'),
                Icons.person_outline_rounded,
                () => openCustomerLocation(context, '/profile'),
              ),
          ],
        ),
      ),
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
