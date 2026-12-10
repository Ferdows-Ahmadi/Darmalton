import '../../presentation/v2/care_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth_gate.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/phone_number.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import '../cart/cart_components.dart' show CartColors;
import 'account_copy.dart';
import 'account_data.dart';

class AccountHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AccountHeader({required this.back, this.enabled = true, super.key});
  final VoidCallback back;
  final bool enabled;
  @override
  Size get preferredSize => const Size.fromHeight(56);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final copy = AccountCopy.of(context);
    final auth = ref.watch(authProvider);
    final count = ref.watch(accountUnreadCountProvider);
    final unread =
        !auth.isLoading &&
            !auth.hasError &&
            auth.value != null &&
            !count.isLoading &&
            !count.hasError
        ? count.value
        : null;
    return WorkflowHeader(
      auth.value == null ? copy.guestTitle : copy.title,
      onBack: back,
      backEnabled: enabled,
      backKey: const Key('account-back'),
      actions: [
        IconButton(
          key: const Key('account-bell'),
          tooltip: copy.notifications,
          onPressed: !enabled
              ? null
              : () async {
                  await context.push('/notifications');
                  if (context.mounted) {
                    ref.invalidate(accountUnreadCountProvider);
                  }
                },
          icon: Badge(
            isLabelVisible: unread != null && unread > 0,
            label: Text(copy.count(unread ?? 0)),
            child: const Icon(Icons.notifications_none_outlined, size: 22),
          ),
        ),
      ],
    );
  }
}

class AccountAvatar extends StatelessWidget {
  const AccountAvatar({required this.user, this.size = 58, super.key});
  final User user;
  final double size;
  @override
  Widget build(BuildContext context) {
    final initials = accountInitials(user);
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xffdbe8ff), Color(0xff98bfff)],
        ),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: initials.isEmpty
          ? const Icon(Icons.person_outline_rounded, color: V2.action, size: 30)
          : Text(
              initials,
              textDirection: TextDirection.ltr,
              style: V2.text(
                size > 70 ? 25 : 20,
                color: V2.action,
                weight: FontWeight.w700,
              ),
            ),
    );
  }
}

class AccountSummary extends StatelessWidget {
  const AccountSummary({required this.user, required this.open, super.key});
  final User user;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final copy = AccountCopy.of(context);
    final align = Directionality.of(context) == TextDirection.ltr
        ? TextAlign.left
        : TextAlign.right;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('account-edit'),
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
          child: Row(
            children: [
              AccountAvatar(user: user),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      accountName(user).isEmpty
                          ? copy.title
                          : accountName(user),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: V2.text(
                        14,
                        color: V2.ink,
                        weight: FontWeight.w700,
                      ),
                    ),
                    if (user.phone?.isNotEmpty == true)
                      Text(
                        formatAfghanPhone(user.phone!),
                        textDirection: TextDirection.ltr,
                        textAlign: align,
                        style: V2.text(11, color: V2.muted),
                      ),
                    if (user.email.isNotEmpty)
                      Text(
                        user.email,
                        textDirection: TextDirection.ltr,
                        textAlign: align,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: V2.text(11, color: V2.muted),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.edit_outlined,
                color: V2.action,
                size: 22,
                textDirection: TextDirection.ltr,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AccountRow extends StatelessWidget {
  const AccountRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.open,
    this.count,
    super.key,
  });
  final IconData icon;
  final String title, subtitle;
  final VoidCallback open;
  final int? count;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: open,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            height: 30,
            child: Icon(icon, color: V2.ink, size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: V2.text(14, color: V2.ink, weight: FontWeight.w500),
                ),
                if (icon == Icons.language_rounded ||
                    icon == Icons.payments_outlined)
                  Text(subtitle, style: V2.text(11, color: V2.muted)),
              ],
            ),
          ),
          if (count != null && count! > 0) ...[
            const SizedBox(width: 5),
            Badge(label: Text(AccountCopy.of(context).count(count!))),
          ],
          const SizedBox(width: 5),
          Icon(
            Directionality.of(context) == TextDirection.ltr
                ? Icons.chevron_right_rounded
                : Icons.chevron_left_rounded,
            color: V2.action,
            size: 21,
            textDirection: TextDirection.ltr,
          ),
        ],
      ),
    ),
  );
}

class AccountGroup extends StatelessWidget {
  const AccountGroup({required this.rows, super.key});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: V2.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsetsDirectional.only(start: 54, end: 12),
              child: Divider(height: 1, color: V2.line),
            ),
          rows[i],
        ],
      ],
    ),
  );
}

class AccountGuest extends StatelessWidget {
  const AccountGuest({this.destination = '/catalogue', super.key});
  final String destination;
  @override
  Widget build(BuildContext context) {
    final copy = AccountCopy.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: V2.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 28,
            backgroundColor: CartColors.aqua,
            child: Icon(
              Icons.person_outline_rounded,
              color: V2.action,
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            copy.guestBody,
            textAlign: TextAlign.center,
            style: V2.text(12, color: V2.muted),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () =>
                  context.push(authenticationLocation('login', destination)),
              child: Text(copy.signIn),
            ),
          ),
        ],
      ),
    );
  }
}

class AccountShortcuts extends ConsumerWidget {
  const AccountShortcuts({required this.userId, required this.open, super.key});
  final String userId;
  final void Function(String) open;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = AccountCopy.of(context);
    final orders = ref
        .watch(accountCountProvider((userId, '/orders/')))
        .asData
        ?.value;
    final rx = ref
        .watch(accountCountProvider((userId, '/prescriptions/')))
        .asData
        ?.value;
    final fav = ref.watch(favoritesProvider).asData?.value.length;
    final data = [
      ('orders', Icons.inventory_2_outlined, c.orders, orders, '/orders'),
      (
        'prescriptions',
        Icons.description_outlined,
        c.prescriptions,
        rx,
        '/prescription',
      ),
      (
        'favorites',
        Icons.favorite_border_rounded,
        c.favorites,
        fav,
        '/favorites',
      ),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < data.length; i++) ...[
            if (i > 0) const SizedBox(width: 7),
            Expanded(
              child: DecoratedBox(
                decoration: careSurface(),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: Key('account-${data[i].$1}'),
                    onTap: () => open(data[i].$5),
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 11,
                        horizontal: 3,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(data[i].$2, color: V2.action, size: 22),
                          const SizedBox(height: 4),
                          Text(
                            data[i].$3,
                            textAlign: TextAlign.center,
                            style: V2.text(
                              12,
                              color: V2.ink,
                              weight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                          if (data[i].$4 != null)
                            Text(
                              c.count(data[i].$4!),
                              style: V2.text(
                                14,
                                color: V2.ink,
                                weight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
