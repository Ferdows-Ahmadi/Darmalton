import 'package:flutter/material.dart';

enum HistoryFilter {
  all,
  review,
  preparing,
  shipping,
  completed,
  cancelled,
  active,
}

class HistoryCopy {
  HistoryCopy(this.language);
  factory HistoryCopy.of(BuildContext context) =>
      HistoryCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en, String ps) => language == 'en'
      ? en
      : language == 'ps'
      ? ps
      : fa;
  String count(int value) => language == 'en'
      ? '$value'
      : '$value'.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
        );
  String get title => t('سفارش‌های من', 'My orders', 'زما فرمایشونه');
  String get subtitle => t(
    'سفارش‌های خود را پیگیری و مدیریت کنید.',
    'Track and manage your orders.',
    'خپل فرمایشونه تعقیب او اداره کړئ.',
  );
  String filter(HistoryFilter value) => switch (value) {
    HistoryFilter.all => t('همه سفارش‌ها', 'All orders', 'ټول فرمایشونه'),
    HistoryFilter.review => t('در حال بررسی', 'Under review', 'تر کتنې لاندې'),
    HistoryFilter.preparing => t('در حال آماده‌سازی', 'Preparing', 'چمتو کېږي'),
    HistoryFilter.shipping => t('در حال ارسال', 'In transit', 'په لاره کې'),
    HistoryFilter.active => t('در حال انجام', 'Active', 'روان'),
    HistoryFilter.completed => t('تکمیل‌شده', 'Completed', 'بشپړ شوي'),
    HistoryFilter.cancelled => t('لغوشده', 'Cancelled', 'لغوه شوي'),
  };
  String get active => t('سفارش‌های فعال', 'Active orders', 'روان فرمایشونه');
  String get past => t('سفارش‌های گذشته', 'Past orders', 'تېر فرمایشونه');
  String productsAndPacks(int products, int packs) => t(
    '${count(products)} محصول · ${count(packs)} بسته',
    '${count(products)} ${products == 1 ? 'product' : 'products'} · ${count(packs)} ${packs == 1 ? 'pack' : 'packs'}',
    '${count(products)} توکي · ${count(packs)} بستې',
  );
  String items(int value) => t(
    '${count(value)} قلم',
    '${count(value)} ${value == 1 ? 'item' : 'items'}',
    '${count(value)} توکي',
  );
  String get track => t('پیگیری سفارش', 'Track order', 'فرمایش تعقیبول');
  String get details => t('مشاهده جزئیات', 'View details', 'جزئیات کتل');
  String get empty =>
      t('هنوز سفارشی ندارید', 'No orders yet', 'تراوسه فرمایش نه لرئ');
  String get emptyBody => t(
    'پس از ثبت سفارش، سفارش‌های شما در اینجا نمایش داده می‌شوند.',
    'When you place an order, it will appear here so you can track it easily.',
    'د فرمایش له ثبت وروسته به دلته ښکاره شي.',
  );
  String get shopping => t('شروع خرید', 'Start shopping', 'پېرود پیل کړئ');
  String get filterEmpty => t(
    'سفارشی با این وضعیت ندارید',
    'No orders with this status',
    'په دې حالت کې فرمایش نشته',
  );
  String get filterEmptyBody => t(
    'سفارش‌های مرتبط با این وضعیت در اینجا نمایش داده می‌شوند.',
    'Orders with this status will appear here.',
    'په دې حالت کې فرمایشونه به دلته ښکاره شي.',
  );
  String get failed => t(
    'سفارش‌ها دریافت نشد.',
    'Could not load your orders.',
    'فرمایشونه ترلاسه نه شول.',
  );
  String get offline => t(
    'اتصال برقرار نیست. برای دریافت سفارش‌ها دوباره تلاش کنید.',
    'No connection. Retry to load your orders.',
    'اړیکه نشته. بیا هڅه وکړئ.',
  );
  String get refreshFailed => t(
    'تازه‌سازی انجام نشد؛ آخرین سفارش‌های دریافت‌شده نمایش داده می‌شوند.',
    'Could not refresh. Showing the last loaded orders.',
    'تازه کول ترسره نه شول؛ وروستي فرمایشونه ښودل کېږي.',
  );
  String get refresh =>
      t('تازه‌سازی سفارش‌ها', 'Refresh orders', 'فرمایشونه تازه کړئ');
  String get retry => t('تلاش دوباره', 'Retry', 'بیا هڅه وکړئ');
}
