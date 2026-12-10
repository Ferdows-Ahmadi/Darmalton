import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/customer_navigation.dart';
import 'motion.dart';
import 'tokens.dart';

class V2Navigation extends StatelessWidget {
  const V2Navigation({
    required this.destination,
    required this.languageCode,
    this.cartCount = 0,
    this.animateCartBadge = false,
    super.key,
  });
  final CustomerDestination destination;
  final String languageCode;
  final int cartCount;
  final bool animateCartBadge;

  @override
  Widget build(BuildContext context) {
    final selected = destination == CustomerDestination.favorites
        ? CustomerDestination.account
        : destination;
    return Material(
      color: const Color(0xfffafbff),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: V2.line)),
        ),
        child: SafeArea(
          top: false,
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
                        final shell = StatefulNavigationShell.maybeOf(context);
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
                          vertical: 6,
                          horizontal: 2,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedContainer(
                              duration: V2Motion.of(context, V2Motion.quick),
                              width: 54,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: item == selected
                                    ? V2.tint
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(
                                item == selected
                                    ? item.selectedIcon
                                    : item.icon,
                                color: item == selected ? V2.action : V2.body,
                                size: 21,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              languageCode == 'en' &&
                                      item == CustomerDestination.prescriptions
                                  ? 'Prescription'
                                  : item.label(languageCode),
                              maxLines: 1,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: V2.text(
                                10,
                                color: item == selected ? V2.action : V2.body,
                                weight: item == selected
                                    ? FontWeight.w700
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
    );
  }
}
