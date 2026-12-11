import 'package:flutter/material.dart';
import 'stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import 'tokens.dart';

/// A labelled, directional toolbar for transactional destinations.
class WorkflowHeader extends StatelessWidget implements PreferredSizeWidget {
  const WorkflowHeader(
    this.title, {
    super.key,
    this.onBack,
    this.backEnabled = true,
    this.backKey,
    this.actions = const [],
    this.fallback = '/catalogue',
  });
  final String title, fallback;
  final bool backEnabled;
  final Key? backKey;
  final VoidCallback? onBack;
  final List<Widget> actions;
  @override
  Size get preferredSize => const Size.fromHeight(54);
  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: false,
    centerTitle: true,
    titleSpacing: 0,
    toolbarHeight: 54,
    backgroundColor: V2.surface,
    foregroundColor: V2.ink,
    leading: IconButton(
      key: backKey,
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      icon: const Icon(StitchSymbols.chevronLeft, size: 19),
      onPressed: !backEnabled
          ? null
          : onBack ??
                () {
                  final r = GoRouter.maybeOf(context);
                  if (r == null) {
                    Navigator.maybePop(context);
                  } else if (r.canPop()) {
                    r.pop();
                  } else {
                    r.go(fallback);
                  }
                },
    ),
    title: Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: V2.text(16, color: V2.ink, weight: FontWeight.w700, height: 1.15),
    ),
    actions: actions,
  );
}
