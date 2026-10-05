import 'package:flutter/material.dart';
import '../../core/strings.dart';

class CheckoutCopy {
  const CheckoutCopy(this.language);
  factory CheckoutCopy.of(BuildContext context) =>
      CheckoutCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get title => t('پرداخت', 'Checkout');
  String get subtitle => t(
    'پیش از ثبت سفارش، سفارش خود را بررسی کنید.',
    'Review your order before placing it.',
  );
  String get address => t('آدرس تحویل', 'Delivery address');
  String get change => t('تغییر', 'Change');
  String get addAddress => t('افزودن آدرس', 'Add address');
  String get missingAddress => t(
    'برای ادامه، یک آدرس معتبر تحویل انتخاب کنید.',
    'Select a saved delivery address to continue.',
  );
  String get signIn => t('ورود به حساب', 'Sign in');
  String get identity => t(
    'برای انتخاب آدرس تحویل و ثبت سفارش وارد حساب شوید.',
    'Sign in to select a delivery address and place your order.',
  );
  String items(String count) =>
      t('محصولات سفارش ($count)', 'Order items ($count)');
  String get editCart => t('ویرایش سبد', 'Edit cart');
  String get rxTitle => t(
    'برای برخی محصولات نسخه لازم است',
    'Prescription required for some items',
  );
  String get rxBody => t(
    'برای تکمیل سفارش، نسخه خود را ارسال کنید.',
    'Upload your prescription to complete this order.',
  );
  String get rxReady => t(
    'نسخهٔ تأییدشده برای محصولات سفارش',
    'Prescription approved for these items',
  );
  String get rxReadyBody => t(
    'اعتبار نسخه هنگام ثبت سفارش دوباره بررسی می‌شود.',
    'Authorization is rechecked when you place your order.',
  );
  String get rxChecking =>
      t('در حال بررسی اعتبار نسخه…', 'Checking prescription authorization…');
  String get rxUnavailable => t(
    'بررسی اعتبار نسخه ممکن نشد. دوباره کوشش کنید.',
    'Unable to verify the prescription. Please retry.',
  );
  String get payment => t('روش پرداخت', 'Payment method');
  String get cod => t('پرداخت هنگام تحویل', 'Cash on Delivery');
  String get codBody =>
      t('هنگام دریافت سفارش پرداخت کنید', 'Pay when you receive your order');
  String get summary => t('خلاصه سفارش', 'Order summary');
  String subtotal(String count) =>
      t('قیمت محصولات ($count قلم)', 'Subtotal ($count items)');
  String get fee => t('هزینه ارسال', 'Delivery fee');
  String get currentTotal => t('مجموع فعلی', 'Current total');
  String get finalAmount => t(
    'مبلغ نهایی و هزینهٔ ارسال هنگام ثبت سفارش توسط سرور تأیید می‌شود.',
    'The server confirms the final amount and delivery fee when the order is placed.',
  );
  String get place => t('ثبت سفارش', 'Place order');
  String get placing => t('در حال ثبت…', 'Placing order…');
  String get confirm => t('تأیید و ثبت', 'Confirm and place');
  String get confirmBody => t(
    'آدرس و پرداخت هنگام تحویل تأیید است؟ قیمت، موجودی و نسخه توسط سرور بررسی می‌شود.',
    'Confirm this address and Cash on Delivery? The server rechecks prices, stock and prescription authorization.',
  );
  String get cancel => t('لغو', 'Cancel');
  String get retry => t('تلاش دوباره', 'Retry');
  String get loadFailure => t(
    'بارگیری معلومات پرداخت ممکن نشد. دوباره کوشش کنید.',
    'Unable to load checkout information. Please retry.',
  );
  String get failure => t(
    'سفارش ثبت نشد. معلومات را بررسی و دوباره کوشش کنید.',
    'The order was not placed. Review your details and try again.',
  );
  String get stock => t(
    'برخی محصولات موجود نیستند یا مقدار درخواستی قابل تأمین نیست. سبد را ویرایش کنید.',
    'Some items are unavailable or exceed current stock. Please edit your cart.',
  );
  String get price => t(
    'قیمت برخی محصولات در دسترس نیست. سبد را بررسی کنید.',
    'A price is unavailable for some items. Please review your cart.',
  );
  String get empty => t('سبد خرید شما خالی است.', 'Your cart is empty.');
  String get offline => t(
    'برای ثبت سفارش دوباره وصل شوید.',
    'Reconnect before placing your order.',
  );
}
