import 'package:flutter/material.dart';
import '../../core/strings.dart';

class ConfirmationCopy {
  const ConfirmationCopy(this.language);
  factory ConfirmationCopy.of(BuildContext context) =>
      ConfirmationCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en, {String? pashto}) =>
      DariStrings.tForLanguage(language, fa, en, pashto: pashto);
  String get title => t('رسید سفارش', 'Order receipt');
  String get thanks =>
      t('سفارش شما دریافت شد.', 'Thank you. We received your order.');
  String get number => t('شماره سفارش', 'Order number');
  String get copy => t('کاپی شماره سفارش', 'Copy order number');
  String get copied => t('کاپی شد', 'Copied');
  String get address => t('آدرس تحویل', 'Delivery address');
  String get payment => t('روش پرداخت', 'Payment method');
  String get cod => t('پرداخت هنگام تحویل', 'Cash on Delivery');
  String get due => t('پرداخت هنگام دریافت سفارش', 'Payment due on delivery');
  String get paid => t('پرداخت‌شده', 'Paid');
  String get pending => t('پرداخت در انتظار است', 'Payment pending');
  String get failed => t('مشکل در پرداخت', 'Payment issue');
  String get refunded => t('مبلغ بازپرداخت شده است', 'Payment refunded');
  String get unavailablePayment =>
      t('روش پرداخت در دسترس نیست', 'Payment method unavailable');
  String items(String count) => DariStrings.tForLanguage(
    language,
    'محصولات سفارش ($count)',
    'Order items ($count)',
    pashto: 'د فرمایش توکي ($count)',
  );
  String get summary => t('خلاصه سفارش', 'Order summary');
  String subtotal(String count) => DariStrings.tForLanguage(
    language,
    'قیمت محصولات ($count قلم)',
    "Subtotal ($count ${count == '1' ? 'item' : 'items'})",
    pashto: 'د توکو بیه ($count توکي)',
  );
  String get fee => t('هزینه ارسال', 'Delivery fee');
  String get total => t('مجموع', 'Total');
  String get info => t(
    'با تغییر وضعیت سفارش، به شما اطلاع داده می‌شود.',
    'You’ll be notified as your order status changes.',
  );
  String get track => t('پیگیری سفارش', 'Track order');
  String get shop => t('ادامه خرید', 'Continue shopping');
  String get back => t('سفارش‌ها', 'Orders');
  String get notifications => t('اعلان‌ها', 'Notifications');
  String get atPlacement =>
      t('وضعیت نسخه هنگام ثبت سفارش', 'Prescription status at order placement');
  String rx(String state) => switch (state) {
    'APPROVED' => t('نسخه تأییدشده', 'Prescription approved'),
    'SUBMITTED' => t('نسخه ارسال‌شده', 'Prescription submitted'),
    'UNDER_REVIEW' => t('نسخه در حال بررسی', 'Prescription under review'),
    'CLARIFICATION_REQUESTED' => t(
      'نسخه به توضیح نیاز دارد',
      'Prescription needs clarification',
    ),
    'CANCELLED' => t('نسخه لغوشده', 'Prescription cancelled'),
    'REJECTED' => t('نسخه ردشده', 'Prescription rejected'),
    'EXPIRED' => t('اعتبار نسخه پایان یافته', 'Prescription expired'),
    _ => state,
  };
}
