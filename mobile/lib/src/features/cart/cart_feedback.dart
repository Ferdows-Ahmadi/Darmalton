import '../../core/api_client.dart';
import '../../core/strings.dart';

/// A cart update has no editable form. Explain the rejected action directly.
String cartFailure(ApiException error, String fallback, {String? language}) {
  if (error.code == 'ordering_closed') {
    return DariStrings.tForLanguage(
      language ?? DariStrings.languageCode,
      'سفارش آنلاین فعلاً بسته است. سبد خود را نگه دارید و بعداً بررسی کنید.',
      'Online ordering is closed. Keep your cart and check again later.',
      pashto: 'آنلاین فرمایش اوس بند دی. ټوکرۍ مو وساتئ او وروسته بیا وګورئ.',
    );
  }
  if (error.statusCode == 429) return DariStrings.rateLimit();
  final details = [
    error.message,
    ...error.fields.values,
  ].join(' ').toLowerCase();
  final limit = RegExp(
    r'only (\d+) units are (available|authorized)',
  ).firstMatch(details);
  if (limit != null) {
    final count = limit[1]!;
    return limit[2] == 'authorized'
        ? DariStrings.t(
            'مقدار مجاز در این نسخه $count عدد است. تعداد را کم کنید.',
            'This prescription allows up to $count units. Reduce the quantity.',
            pashto: 'دا نسخه تر $count پورې اجازه لري. شمېر کم کړئ.',
          )
        : DariStrings.t(
            '$count عدد موجود است. تعداد را کم کنید.',
            'Only $count units are available. Reduce the quantity.',
            pashto: 'یوازې $count شته. شمېر کم کړئ.',
          );
  }
  if (error.fields.containsKey('quantity') ||
      details.contains('insufficient stock') && error.statusCode != null) {
    return DariStrings.t(
      'تعداد درخواستی موجود نیست. تعداد را بررسی کنید.',
      'This quantity is unavailable. Review the quantity in your cart.',
    );
  }
  if (details.contains('prescription has expired')) {
    return DariStrings.t(
      'اعتبار این نسخه پایان یافته است. نسخه‌های خود را بررسی کنید.',
      'This prescription has expired. Review your prescriptions.',
    );
  }
  if (error.fields.containsKey('prescription_id') ||
      details.contains('prescription')) {
    return DariStrings.t(
      'اجازهٔ نسخه را برای این دوا و تعداد آن بررسی کنید.',
      'Check the prescription approval for this medicine and quantity.',
    );
  }
  if (error.fields.containsKey('medicine_id')) {
    return DariStrings.t(
      'این دوا اکنون قابل سفارش نیست. سبد را بررسی کنید.',
      'This medicine is currently unavailable. Review your cart.',
    );
  }
  if (error.fields.containsKey('address_id')) {
    return DariStrings.t(
      'یک آدرس تحویل معتبر انتخاب کنید.',
      'Choose a valid delivery address.',
    );
  }
  return error.statusCode == null && error.fields.isEmpty
      ? error.message
      : fallback;
}
