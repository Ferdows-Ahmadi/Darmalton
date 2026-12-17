import 'package:flutter/material.dart';
import '../../core/strings.dart';

class AccountCopy {
  const AccountCopy(this.language);
  factory AccountCopy.of(BuildContext context) =>
      AccountCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String count(int value) => language == 'en'
      ? '$value'
      : '$value'.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
        );
  String get title => t('حساب کاربری من', 'My account');
  String get subtitle => t(
    'مشخصات و تنظیمات خود را مدیریت کنید.',
    'Manage your profile and preferences.',
  );
  String get guestTitle => t('حساب کاربری', 'Your account');
  String get guestBody => t(
    'برای مدیریت سفارش‌ها، آدرس‌ها و نسخه‌ها وارد حساب شوید.',
    'Sign in to manage orders, addresses and prescriptions.',
  );
  String get signIn => t('ورود به حساب', 'Sign in');
  String get edit => t('ویرایش پروفایل', 'Edit profile');
  String get editSubtitle => t(
    'اطلاعات شخصی خود را به‌روزرسانی کنید.',
    'Update your personal information.',
  );
  String get orders => t('سفارش‌های من', 'My orders');
  String get ordersBody =>
      t('پیگیری و مدیریت سفارش‌ها', 'Track and manage your orders');
  String get addresses => t('آدرس‌های من', 'Saved addresses');
  String get addressesBody =>
      t('مدیریت آدرس‌های تحویل', 'Manage your delivery addresses');
  String get prescriptions => t('نسخه‌های من', 'Prescriptions');
  String get prescriptionsBody =>
      t('مشاهده نسخه‌های تجویزی', 'View your prescriptions');
  String get favorites => t('علاقه‌مندی‌ها', 'Favorites');
  String get favoritesBody =>
      t('داروهای ذخیره‌شده شما', 'Your saved medicines');
  String get notifications => t('اعلان‌ها', 'Notifications');
  String get notificationsBody =>
      t('به‌روزرسانی‌های سفارش و حساب', 'Order and account updates');
  String get languageLabel => t('زبان', 'Language');
  String get settings => t('تنظیمات', 'Settings');
  String get settingsBody => t('تنظیمات برنامه', 'App preferences');
  String get support => t('کمک و پشتیبانی', 'Help & support');
  String get supportBody =>
      t('تماس با ما یا دریافت راهنمایی', 'Contact us or get help');
  String get signOut => t('خروج از حساب', 'Sign out');
  String get confirmSignOut =>
      t('می‌خواهید از حساب کاربری خود خارج شوید؟', 'Sign out of your account?');
  String get cancel => t('انصراف', 'Cancel');
  String get signOutFailed =>
      t('خروج انجام نشد. دوباره تلاش کنید.', 'Could not sign out. Try again.');
  String version(String value) => DariStrings.tForLanguage(
    language,
    'نسخه برنامه $value',
    'App version $value',
    pashto: 'د اپلېکېشن نسخه $value',
  );
  String get back => t('بازگشت', 'Back');
  String get firstName => t('نام', 'First name');
  String get lastName => t('نام خانوادگی', 'Last name');
  String get phone => t('شماره تماس', 'Phone number');
  String get email => t('آدرس ایمیل', 'Email address');
  String get emailReadOnly =>
      t('ایمیل از داخل برنامه تغییر نمی‌کند.', 'Email cannot be changed here.');
  String get phoneOptional => t('اختیاری', 'Optional');
  String get save => t('ذخیره تغییرات', 'Save changes');
  String get saving => t('در حال ذخیره…', 'Saving…');
  String get saved => t('اطلاعات حساب ذخیره شد.', 'Profile updated.');
  String get failed => t(
    'تغییرات ذخیره نشد. دوباره تلاش کنید.',
    'Could not save changes. Try again.',
  );
  String get offline =>
      t('اتصال برقرار نیست. دوباره تلاش کنید.', 'No connection. Try again.');
  String get nameTooLong =>
      t('نام باید حداکثر ۱۵۰ نویسه باشد.', 'Use no more than 150 characters.');
  String get invalidPhone => t(
    'شماره معتبر افغانستان را وارد کنید.',
    'Enter a valid Afghan mobile number.',
  );
  String get phoneUsed => t(
    'این شماره تماس قبلاً استفاده شده است.',
    'This phone number is already in use.',
  );
  String get fieldError => t('این مقدار را بررسی کنید.', 'Check this value.');
  String get retry => t('تلاش دوباره', 'Retry');
  String get loadFailed =>
      t('معلومات حساب دریافت نشد.', 'Could not load your account.');
}
