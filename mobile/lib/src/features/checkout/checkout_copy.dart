import 'package:flutter/material.dart';
import '../../core/strings.dart';

class CheckoutCopy {
  const CheckoutCopy(this.language);
  factory CheckoutCopy.of(BuildContext context) =>
      CheckoutCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get title => t('تکمیل سفارش و پرداخت', 'Checkout');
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
  String items(String count) => DariStrings.tForLanguage(
    language,
    'محصولات سفارش ($count)',
    'Order items ($count)',
    pashto: 'د فرمایش توکي ($count)',
  );
  String get editCart => t('ویرایش سبد', 'Edit cart');
  String get rxTitle => t(
    'برای برخی محصولات نسخه لازم است',
    'Prescription required for some items',
  );
  String get rxBody => t(
    'تأییدی نسخه و تعداد مجاز هر دوا را بررسی کنید. سپس دوباره کوشش کنید.',
    'Review the prescription approval and permitted quantity for each medicine, then try again.',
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
  String subtotal(String count) => DariStrings.tForLanguage(
    language,
    'قیمت محصولات ($count قلم)',
    "Subtotal ($count ${count == '1' ? 'item' : 'items'})",
    pashto: 'د توکو بیه ($count توکي)',
  );
  String get fee => t('هزینه ارسال', 'Delivery fee');
  String get currentTotal => t('مبلغ قابل پرداخت', 'Total payable');
  String get products => t('قیمت محصولات', 'Product subtotal');
  String get discount => t('تخفیف', 'Discount');
  String get quoteFailure => t(
    'هزینهٔ تحویل دریافت نشد. دوباره کوشش کنید.',
    'Could not get the delivery quote. Try again.',
  );
  String get quotePending => t(
    'برای دریافت مبلغ نهایی، آدرس تحویل را بررسی کنید.',
    'Review your delivery address for the full payable amount.',
  );
  String counts(
    int products,
    int packs,
    String p,
    String n,
  ) => DariStrings.tForLanguage(
    language,
    '$p محصول · $n بسته',
    '$p ${products == 1 ? 'product' : 'products'} · $n ${packs == 1 ? 'pack' : 'packs'}',
    pashto: '$p توکي · $n بستې',
  );
  String get place => t('ثبت سفارش', 'Place order');
  String get placing => t('در حال ثبت…', 'Placing order…');
  String get confirm => t('تأیید و ثبت', 'Confirm and place');
  String get confirmBody => t(
    'آدرس تحویل و روش پرداخت انتخاب‌شده را تأیید می‌کنید؟ قیمت، موجودی و نسخهٔ لازم هنگام ثبت سفارش بررسی می‌شود.',
    'Confirm the selected delivery address and payment method? We’ll check prices, availability and any required prescription before placing your order.',
  );
  String get cancel => t('لغو', 'Cancel');
  String get retry => t('تلاش دوباره', 'Retry');
  String get checkingReceipt => DariStrings.tForLanguage(
    language,
    'بررسی رسید…',
    'Checking receipt…',
    pashto: 'رسید کتل کېږي…',
  );
  String get receiptUnavailable => DariStrings.tForLanguage(
    language,
    'بررسی رسید ذخیره‌شده ممکن نشد. قفل گوشی را باز کنید و دوباره کوشش کنید.',
    'Could not read the saved receipt. Unlock your phone and try again.',
    pashto:
        'خوندي شوی رسید ونه لوستل شو. د موبایل قفل خلاص کړئ او بیا هڅه وکړئ.',
  );
  String get uncertain => DariStrings.tForLanguage(
    language,
    'ثبت سفارش هنوز تأیید نشده است. پس از وصل شدن، رسید را بررسی کنید.',
    'Order status is unknown. Reconnect and check the receipt before trying again.',
    pashto:
        'د فرمایش حالت لا معلوم نه دی. له انټرنټ سره تر نښلېدو وروسته رسید وګورئ.',
  );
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
