import 'package:flutter/material.dart';

import 'strings.dart';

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

  static const primary = [home, categories, prescriptions, cart, favorites];

  String label(String language) =>
      DariStrings.tForLanguage(language, dari, english);

  static CustomerDestination forPath(String path) {
    final route = Uri.parse(path).path;
    if (route == '/favorites') return favorites;
    if (route.startsWith('/prescription')) return prescriptions;
    if (route == '/cart' || route == '/checkout') return cart;
    if (route.startsWith('/profile') ||
        route.startsWith('/settings') ||
        route.startsWith('/orders') ||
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
