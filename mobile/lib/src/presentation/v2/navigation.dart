import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/customer_navigation.dart';
import 'motion.dart';
import 'stitch_symbols.dart';
import 'tokens.dart';

class V2Navigation extends StatelessWidget {
  const V2Navigation({
    required this.destination,
    required this.languageCode,
    this.cartCount = 0,
    this.animateCartBadge = false,
    this.stitchHome = false,
    super.key,
  });
  final CustomerDestination destination;
  final String languageCode;
  final int cartCount;
  final bool animateCartBadge;
  final bool stitchHome;

  @override
  Widget build(BuildContext context) {
    final selected = destination;
    final compact =
        stitchHome && MediaQuery.textScalerOf(context).scale(10) <= 12;
    return Material(
      color: V2.of(context).panel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: V2.of(context).line)),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: compact ? 64 : 0),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: stitchHome ? 4 : 0),
              child: Row(
                children: [
                  for (final item in CustomerDestination.primary)
                    Expanded(
                      child: Semantics(
                        selected: item == selected,
                        button: true,
                        child: InkWell(
                          key: ValueKey('nav-${item.name}'),
                          onTap: () {
                            final shell = StatefulNavigationShell.maybeOf(
                              context,
                            );
                            if (shell != null) {
                              shell.goBranch(
                                CustomerDestination.primary.indexOf(item),
                                initialLocation: item == selected,
                              );
                            } else if (GoRouterState.of(context).uri.path !=
                                item.route) {
                              context.go(item.route);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 8,
                              horizontal: 2,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: V2Motion.of(
                                    context,
                                    V2Motion.quick,
                                  ),
                                  width: 54,
                                  height: stitchHome ? 21 : 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Icon(
                                    switch (item) {
                                      CustomerDestination.home =>
                                        StitchSymbols.home,
                                      CustomerDestination.categories =>
                                        StitchSymbols.gridView,
                                      CustomerDestination.favorites =>
                                        StitchSymbols.favorite,
                                      CustomerDestination.orders =>
                                        StitchSymbols.receiptLong,
                                      CustomerDestination.account =>
                                        StitchSymbols.person,
                                      _ => item.icon,
                                    },
                                    fill: item == selected ? 1 : 0,
                                    color: item == selected
                                        ? V2.of(context).action
                                        : stitchHome
                                        ? V2.of(context).muted
                                        : V2.of(context).body,
                                    size: 21,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.label(languageCode),
                                  maxLines: 1,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: V2.text(
                                    10,
                                    color: item == selected
                                        ? V2.of(context).action
                                        : stitchHome
                                        ? V2.of(context).muted
                                        : V2.of(context).body,
                                    weight: item == selected
                                        ? FontWeight.w700
                                        : stitchHome
                                        ? FontWeight.w400
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
