import 'package:flutter/material.dart';
import '../../core/strings.dart';

class TrackingCopy {
  const TrackingCopy(this.language);
  factory TrackingCopy.of(BuildContext context) =>
      TrackingCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get title => t('پیگیری سفارش', 'Order tracking');
  String get subtitle =>
      t('وضعیت سفارش خود را مشاهده کنید.', 'Follow your order status.');
  String get back => t('بازگشت', 'Back');
  String get number => t('شماره سفارش', 'Order number');
  String get copy => t('کاپی شماره سفارش', 'Copy order number');
  String get copied => t('کاپی شد', 'Copied');
  String get notifications => t('اعلان‌ها', 'Notifications');
  String get refresh => t('تازه‌سازی وضعیت سفارش', 'Refresh order status');
  String get refreshing => t('در حال تازه‌سازی وضعیت…', 'Refreshing status…');
  String get refreshFailed => t(
    'تازه‌سازی انجام نشد؛ آخرین وضعیت دریافت‌شده نمایش داده می‌شود.',
    'Could not refresh. Showing the last loaded status.',
  );
  String get retry => t('تلاش دوباره', 'Retry');
  String get loadFailed =>
      t('وضعیت سفارش دریافت نشد.', 'Could not load this order.');
  String get info => t(
    'به‌روزرسانی‌های سفارش در بخش اعلان‌ها موجود است.',
    'Order updates appear in Notifications.',
  );
  String get support => t('تماس با پشتیبانی', 'Contact support');
  String get current => t('مرحلهٔ جاری', 'Current stage');
  String get upcoming => t('هنوز انجام نشده', 'Not reached yet');
  String get details => t('جزئیات سفارش', 'Order details');
  String items(String count) => DariStrings.tForLanguage(
    language,
    'محصولات سفارش ($count)',
    'Order items ($count)',
    pashto: 'د فرمایش توکي ($count)',
  );
  String label(String state) => switch (state) {
    'PENDING' => t('سفارش ثبت شد', 'Order placed'),
    'CONFIRMED' => t('سفارش تأیید شد', 'Order confirmed'),
    'PREPARING' => t('آماده‌سازی سفارش', 'Preparing your order'),
    'READY_FOR_DELIVERY' => t('آمادهٔ ارسال', 'Ready for delivery'),
    'OUT_FOR_DELIVERY' => t('در حال ارسال', 'Out for delivery'),
    'DELIVERED' => t('تحویل شد', 'Delivered'),
    'CANCELLED' => t('سفارش لغو شد', 'Order cancelled'),
    'REJECTED' => t('سفارش رد شد', 'Order rejected'),
    _ => state,
  };
  String description(String state) => switch (state) {
    'PENDING' => t(
      'سفارش منتظر تأیید داروخانه است.',
      'Awaiting pharmacy confirmation.',
    ),
    'CONFIRMED' => t(
      'داروخانه سفارش شما را تأیید کرده است.',
      'The pharmacy confirmed your order.',
    ),
    'PREPARING' => t(
      'محصولات سفارش شما آماده می‌شود.',
      'Your items are being prepared.',
    ),
    'READY_FOR_DELIVERY' => t(
      'سفارش برای مرحلهٔ ارسال آماده است.',
      'Your order is ready for the delivery stage.',
    ),
    'OUT_FOR_DELIVERY' => t(
      'سفارش شما در راه است.',
      'Your order is on the way.',
    ),
    'DELIVERED' => t(
      'سفارش شما با موفقیت تحویل شد.',
      'Your order was delivered successfully.',
    ),
    'CANCELLED' => t('این سفارش لغو شده است.', 'This order was cancelled.'),
    'REJECTED' => t(
      'داروخانه نتوانست سفارش را تأیید کند.',
      'The pharmacy could not confirm this order.',
    ),
    _ => t('آخرین وضعیت سفارش', 'Latest order status'),
  };
}
