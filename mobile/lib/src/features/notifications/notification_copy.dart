import 'package:flutter/material.dart';
import '../../core/strings.dart';
import '../cart/cart_components.dart' show cartCount;

class NotificationCopy {
  NotificationCopy.of(BuildContext context)
    : language = Localizations.localeOf(context).languageCode;
  final String language;
  bool get english => language == 'en';
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get title => t('اعلان‌ها', 'Notifications');
  String get subtitle => t(
    'از وضعیت سفارش‌ها و حساب خود باخبر شوید.',
    'Stay updated with your orders and account.',
  );
  String get all => t('همه', 'All');
  String unread(int? count) =>
      t('خوانده‌نشده', 'Unread') +
      (count == null || count == 0 ? '' : ' (${cartCount(count)})');
  String get today => t('امروز', 'Today');
  String get yesterday => t('دیروز', 'Yesterday');
  String get earlier => t('پیش‌تر', 'Earlier');
  String get empty => t('هنوز اعلانی ندارید', 'No notifications yet');
  String get emptyUnread =>
      t('اعلان خوانده‌نشده ندارید', 'No unread notifications');
  String get emptyBody => t(
    'به‌روزرسانی سفارش‌ها، نسخه‌ها و حساب شما در این‌جا نمایش داده می‌شود.',
    "We'll let you know about your orders, prescriptions and account updates here.",
  );
  String get readAll => t('خواندن همه', 'Mark all as read');
  String get failed => t(
    'اعلان‌ها بارگیری نشد. دوباره تلاش کنید.',
    'Notifications could not load. Please retry.',
  );
  String get refresh => t('تازه‌سازی اعلان‌ها', 'Refresh notifications');
  String get retry => t('تلاش دوباره', 'Retry');
  String get unavailable => t(
    'اعلان پس‌زمینه در این نصب در دسترس نیست.',
    'Background alerts are unavailable on this installation.',
  );
  String get disabled => t(
    'اعلان‌های دستگاه خاموش است. صندوق اعلان‌ها همچنان در دسترس است.',
    'Device alerts are off. Your inbox remains available.',
  );
  String get enable => t('فعال‌کردن اعلان‌ها', 'Enable alerts');
  String get settings => t('تنظیمات اعلان', 'Notification settings');
  String get arrival =>
      t('به‌روزرسانی تازه در درملتون', 'There is a new Darmalton update');
  String get view => t('مشاهده', 'View');
  String get inaccessible => t(
    'این به‌روزرسانی در دسترس این حساب نیست.',
    'This update is unavailable for this account.',
  );
  String get signIn => t(
    'برای مشاهده اعلان‌ها وارد شوید.',
    'Sign in to view your notifications.',
  );
  String get login => t('ورود', 'Sign in');
  String get back => t('بازگشت', 'Back');
  String time(DateTime date) {
    final value = date.toLocal();
    final now = DateTime.now();
    final sameDay =
        value.year == now.year &&
        value.month == now.month &&
        value.day == now.day;
    final raw = sameDay
        ? '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}'
        : '${value.year}/${value.month}/${value.day}';
    return english
        ? raw
        : raw.replaceAllMapped(
            RegExp('[0-9]'),
            (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
          );
  }
}

int notificationDateGroup(DateTime stamp, DateTime now) {
  final local = stamp.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return 0;
  if (day == DateTime(now.year, now.month, now.day - 1)) return 1;
  return 2;
}
