import 'dart:typed_data';

import '../../presentation/v2/care_layout.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/auth_gate.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/phone_number.dart';
import '../../presentation/v2/tokens.dart';
import '../../presentation/v2/workflow_header.dart';
import 'account_copy.dart';
import 'account_data.dart';

class AccountHeader extends ConsumerWidget implements PreferredSizeWidget {
  const AccountHeader({required this.back, this.enabled = true, super.key});
  final VoidCallback back;
  final bool enabled;
  @override
  Size get preferredSize => const Size.fromHeight(60);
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
      height: preferredSize.height,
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

final _accountAvatarProvider = FutureProvider.autoDispose
    .family<Uint8List, (String, String)>((ref, avatar) async {
      final (owner, revision) = avatar;
      final session = ref.watch(authProvider).value;
      if (session?.id != owner || session?.avatarRevision != revision) {
        return Uint8List(0);
      }
      final bytes = await ref
          .watch(apiClientProvider)
          .privateDocument('/auth/me/avatar/');
      return Uint8List.fromList(bytes);
    }, retry: (_, _) => null);

class AccountAvatar extends ConsumerWidget {
  const AccountAvatar({required this.user, this.size = 58, super.key});
  final User user;
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final initials = accountInitials(user);
    final revision = user.avatarRevision;
    final bytes = revision == null
        ? null
        : ref.watch(_accountAvatarProvider((user.id, revision))).asData?.value;
    if (bytes != null && bytes.isNotEmpty) {
      return ClipOval(
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: V2.of(context).tint,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: initials.isEmpty
          ? Icon(
              Icons.person_outline_rounded,
              color: V2.of(context).action,
              size: 30,
            )
          : Text(
              initials,
              textDirection: TextDirection.ltr,
              style: V2.text(
                size > 70 ? 25 : 20,
                color: V2.of(context).action,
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
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: V2.of(context).tint),
                ),
                child: AccountAvatar(user: user, size: 72),
              ),
              PositionedDirectional(
                end: -8,
                bottom: -6,
                child: IconButton(
                  onPressed: open,
                  padding: EdgeInsets.zero,
                  tooltip: copy.t('تغییر عکس پروفایل', 'Change profile photo'),
                  icon: CircleAvatar(
                    radius: 13,
                    backgroundColor: V2.of(context).panel,
                    foregroundColor: V2.of(context).action,
                    child: Icon(StitchSymbols.photoCamera, size: 14),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            accountName(user).isEmpty ? copy.title : accountName(user),
            style: V2.text(
              17,
              color: V2.of(context).ink,
              weight: FontWeight.bold,
            ),
          ),
          if (user.phone?.isNotEmpty == true)
            Text(
              formatAfghanPhone(user.phone!),
              textDirection: TextDirection.ltr,
              style: V2.text(12, color: V2.of(context).muted),
            ),
          OutlinedButton.icon(
            key: const Key('account-edit'),
            onPressed: open,
            icon: const Icon(StitchSymbols.edit, size: 16),
            label: Text(copy.edit),
          ),
        ],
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
            child: Icon(icon, color: V2.of(context).ink, size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: V2.text(
                    14,
                    color: V2.of(context).ink,
                    weight: FontWeight.w500,
                  ),
                ),
                if (icon == Icons.language_rounded ||
                    icon == StitchSymbols.payments)
                  Text(
                    subtitle,
                    style: V2.text(11, color: V2.of(context).muted),
                  ),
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
            color: V2.of(context).action,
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
    color: V2.of(context).panel,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: V2.of(context).line),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0)
            Padding(
              padding: EdgeInsetsDirectional.only(start: 54, end: 12),
              child: Divider(height: 1, color: V2.of(context).line),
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
        color: V2.of(context).surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: V2.of(context).ice,
            child: Icon(
              Icons.person_outline_rounded,
              color: V2.of(context).action,
              size: 30,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            copy.guestBody,
            textAlign: TextAlign.center,
            textDirection: V2.readingDirection(context),
            style: V2.text(12, color: V2.of(context).muted),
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
                decoration: careSurface(context),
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
                          Icon(
                            data[i].$2,
                            color: V2.of(context).action,
                            size: 22,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            data[i].$3,
                            textAlign: TextAlign.center,
                            style: V2.text(
                              12,
                              color: V2.of(context).ink,
                              weight: FontWeight.w600,
                              height: 1.2,
                            ),
                          ),
                          if (data[i].$4 != null)
                            Text(
                              c.count(data[i].$4!),
                              style: V2.text(
                                14,
                                color: V2.of(context).ink,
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
