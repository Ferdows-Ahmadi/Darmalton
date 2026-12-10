import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'strings.dart';

/// A shortcut to a primary tab must select that branch, just like its tab
/// button. Pushing it would put a second tab root on the current branch.
void openCustomerLocation(BuildContext context, String location) {
  final path = Uri.parse(location).path;
  final index = CustomerDestination.primary.indexWhere(
    (destination) => destination.route == path,
  );
  final shell = StatefulNavigationShell.maybeOf(context);
  if (index >= 0 && shell != null) {
    if (location == path) {
      shell.goBranch(index);
    } else {
      // A link can select a tab and supply an exact prescription pack.
      context.go(location);
    }
  } else {
    context.push(location);
  }
}

/// Reading order is handled by Directionality, including Dari RTL.
enum CustomerDestination {
  home('/catalogue', 'خانه', 'Home', Icons.home_outlined, Icons.home_rounded),
  categories(
    '/categories',
    'دسته‌بندی',
    'Categories',
    Icons.grid_view_outlined,
    Icons.grid_view_rounded,
  ),
  prescriptions(
    '/prescription',
    'نسخه‌ها',
    'Prescriptions',
    Icons.receipt_long_outlined,
    Icons.receipt_long_rounded,
  ),
  orders(
    '/orders',
    'سفارش‌ها',
    'Orders',
    Icons.inventory_2_outlined,
    Icons.inventory_2_rounded,
  ),
  cart(
    '/cart',
    'سبد خرید',
    'Cart',
    Icons.shopping_cart_outlined,
    Icons.shopping_cart_rounded,
  ),
  account(
    '/profile',
    'حساب',
    'Account',
    Icons.person_outline_rounded,
    Icons.person_rounded,
  ),
  favorites(
    '/favorites',
    'علاقه‌مندی‌ها',
    'Favorites',
    Icons.favorite_border_rounded,
    Icons.favorite_rounded,
  );

  const CustomerDestination(
    this.route,
    this.dari,
    this.english,
    this.icon,
    this.selectedIcon,
  );
  final String route;
  final String dari;
  final String english;
  final IconData icon;
  final IconData selectedIcon;

  static const primary = [home, categories, prescriptions, orders, account];

  String label(String language) =>
      DariStrings.tForLanguage(language, dari, english);

  static CustomerDestination forPath(String path) {
    final route = Uri.parse(path).path;
    if (route == '/favorites') return favorites;
    if (route.startsWith('/prescription')) return prescriptions;
    if (route == '/cart' || route == '/checkout') return cart;
    if (route.startsWith('/orders')) return orders;
    if (route.startsWith('/profile') ||
        route.startsWith('/settings') ||
        route == '/notifications') {
      return account;
    }
    if (route == '/categories' ||
        route == '/search' ||
        route.startsWith('/medicines/')) {
      return categories;
    }
    return home;
  }
}
