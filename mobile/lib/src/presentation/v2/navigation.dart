import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/customer_navigation.dart';
import 'tokens.dart';

class V2Navigation extends StatelessWidget {
  const V2Navigation({
    required this.destination,
    required this.languageCode,
    this.cartCount = 0,
    super.key,
  });
  final CustomerDestination destination;
  final String languageCode;
  final int cartCount;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: V2.line)),
    ),
    child: SafeArea(
      top: false,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final item in CustomerDestination.primary)
            Expanded(
              child: Semantics(
                selected: item == destination,
                button: true,
                child: InkWell(
                  key: ValueKey('nav-${item.name}'),
                  onTap: () {
                    if (GoRouterState.of(context).uri.path != item.route) {
                      context.go(item.route);
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 2,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Badge(
                          isLabelVisible:
                              item == CustomerDestination.cart && cartCount > 0,
                          label: Text('$cartCount'),
                          child: Icon(
                            item == destination ? item.selectedIcon : item.icon,
                            color: item == destination ? V2.action : V2.muted,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          languageCode == 'en' &&
                                  item == CustomerDestination.prescriptions
                              ? 'Prescription'
                              : item.label(languageCode),
                          textAlign: TextAlign.center,
                          style: V2.text(
                            10,
                            color: item == destination ? V2.action : V2.muted,
                            weight: item == destination
                                ? FontWeight.w700
                                : FontWeight.w400,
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
  );
}
