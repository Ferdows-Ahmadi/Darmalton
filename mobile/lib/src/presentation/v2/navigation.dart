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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: V2.line)),
      ),
      child: NavigationBar(
        selectedIndex: destination.index,
        onDestinationSelected: (index) {
          final next = CustomerDestination.values[index];
          if (GoRouterState.of(context).uri.path != next.route) {
            context.go(next.route);
          }
        },
        destinations: [
          for (final item in CustomerDestination.values)
            NavigationDestination(
              key: ValueKey('nav-${item.name}'),
              icon: Badge(
                isLabelVisible:
                    item == CustomerDestination.cart && cartCount > 0,
                label: Text('$cartCount'),
                child: Icon(item.icon),
              ),
              selectedIcon: Icon(item.selectedIcon),
              tooltip: item.label(languageCode),
              label:
                  languageCode == 'en' &&
                      constraints.maxWidth < 360 &&
                      item == CustomerDestination.prescriptions
                  ? 'Rx'
                  : item.label(languageCode),
            ),
        ],
      ),
    ),
  );
}
