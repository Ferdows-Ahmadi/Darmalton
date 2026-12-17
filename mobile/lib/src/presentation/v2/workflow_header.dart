import 'package:flutter/material.dart';
import 'stitch_symbols.dart';
import 'package:go_router/go_router.dart';
import 'tokens.dart';

/// A labelled, directional toolbar for transactional destinations.
class WorkflowHeader extends StatelessWidget implements PreferredSizeWidget {
  static const standardHeight = 61.0;
  static const compactHeight = 57.0;

  const WorkflowHeader(
    this.title, {
    super.key,
    this.onBack,
    this.backEnabled = true,
    this.backKey,
    this.actions = const [],
    this.fallback = '/catalogue',
    this.height = standardHeight,
  });
  final String title, fallback;
  final bool backEnabled;
  final Key? backKey;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final double height;
  @override
  Size get preferredSize => Size.fromHeight(height);
  @override
  Widget build(BuildContext context) => AppBar(
    automaticallyImplyLeading: false,
    centerTitle: true,
    titleSpacing: 0,
    toolbarHeight: height,
    leadingWidth: 54,
    backgroundColor: V2.of(context).surface,
    foregroundColor: V2.of(context).ink,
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
      style: V2.text(
        height == compactHeight ? 15 : 16,
        color: V2.of(context).ink,
        weight: FontWeight.w700,
      ),
    ),
    actions: actions,
    shape: Border(bottom: BorderSide(color: V2.of(context).line)),
  );
}
