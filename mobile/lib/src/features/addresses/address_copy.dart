import 'package:flutter/widgets.dart';
import '../../core/strings.dart';

/// Address UI copy uses the existing locale infrastructure. Customer-entered
/// address text is preserved; only known label aliases are localized.
class AddressCopy {
  const AddressCopy(this.language);
  factory AddressCopy.of(BuildContext context) =>
      AddressCopy(Localizations.localeOf(context).languageCode);
  final String language;
  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get title => t('آدرس‌ها', 'Addresses');
  String get subtitle =>
      t('آدرس‌های تحویل خود را مدیریت کنید', 'Manage your delivery addresses');
  String get add => t('آدرس جدید اضافه کنید', 'Add new address');
  String get defaultLabel => t('پیش‌فرض', 'Default');
  String get emptyTitle => t('آدرسی ثبت نشده است', 'No saved addresses');
  String get emptyBody => t(
    'برای تحویل سفارش، آدرس خود را اضافه کنید.',
    'Add a delivery address for your orders.',
  );
  String get retry => t('تلاش دوباره', 'Retry');
  String get failure =>
      t('دریافت آدرس‌ها ممکن نشد', 'Unable to load addresses');
  String get offline => t(
    'آفلاین هستید؛ آدرس‌های ذخیره‌شده قابل انتخاب‌اند، اما افزودن و ویرایش پس از اتصال فعال می‌شود.',
    'You are offline. Saved addresses can be selected; reconnect to add or edit.',
  );
  String get newTitle => t('آدرس جدید', 'New address');
  String get editTitle => t('ویرایش آدرس', 'Edit address');
  String get missing =>
      t('این آدرس در دسترس نیست', 'This address is unavailable');
  String get delete => t('حذف آدرس', 'Delete address');
  String get back => t('بازگشت', 'Back');
  String get editorSubtitle =>
      t('معلومات تحویل خود را وارد کنید.', 'Enter your delivery details.');
  String get contact => t('معلومات تماس', 'Contact details');
  String get addressSection => t('آدرس تحویل', 'Delivery address');
  String get location => t('موقعیت اختیاری', 'Optional location');
  String get locationBody => t(
    'آدرس نوشته‌شده همیشه قابل استفاده است.',
    'Your written address always works without GPS.',
  );
  String get useLocation => t('استفاده از موقعیت فعلی', 'Use current location');
  String get locating => t('در حال دریافت موقعیت…', 'Getting location…');
  String get chooseMap => t('انتخاب روی نقشه', 'Choose on map');
  String get mapTitle => t('انتخاب موقعیت روی نقشه', 'Confirm location');
  String get mapHint => t(
    'برای جابه‌جایی نشان، نقشه را لمس کنید.',
    'Tap the map to adjust the pin.',
  );
  String get confirmLocation => t('استفاده از این موقعیت', 'Confirm location');
  String get locationSelected => t('موقعیت انتخاب شد', 'Location selected');
  String get removeLocation => t('حذف موقعیت', 'Remove location');
  String get locationDenied => t(
    'اجازهٔ موقعیت داده نشد. آدرس را دستی وارد کنید.',
    'Location permission was denied. You can enter the address manually.',
  );
  String get locationUnavailable => t(
    'موقعیت فعلی در دسترس نیست. آدرس را دستی وارد کنید.',
    'Current location is unavailable. You can enter the address manually.',
  );
  String get mapUnavailable => t(
    'نقشه بارگیری نشد. آدرس دستی قابل استفاده است.',
    'The map could not load. Manual address entry is still available.',
  );
  String get setDefault =>
      t('به عنوان آدرس پیش‌فرض تنظیم شود', 'Set as default address');
  String get save => t('ذخیره آدرس', 'Save address');
  String get saving => t('در حال ذخیره…', 'Saving…');
  String get saved => t('آدرس ذخیره شد', 'Address saved');
  String get required => t('این بخش الزامی است.', 'This field is required.');
  String get invalidPhone => t(
    'شماره معتبر افغانستان را مانند +93 700 123 456 وارد کنید.',
    'Enter a valid Afghan number, such as +93 700 123 456.',
  );
  String tooLong(int length) => DariStrings.tForLanguage(
    language,
    'حداکثر $length نویسه وارد کنید.',
    'Use no more than $length characters.',
    pashto: 'تر $length ډېر توري مه لیکئ.',
  );
  String get saveFailure => t(
    'آدرس ذخیره نشد. دوباره کوشش کنید.',
    'Unable to save the address. Try again.',
  );
  String get invalidField =>
      t('معلومات این بخش را بررسی کنید.', 'Check this field.');
  String fieldIssue(String key, Object? detail) {
    final message = detail is List ? detail.join(' ') : '$detail';
    final normalized = message.toLowerCase();
    if (key == 'recipient_phone' &&
        (language != 'en' ||
            normalized.contains('afghan') ||
            normalized.contains('valid'))) {
      return invalidPhone;
    }
    if (normalized.contains('required') || normalized.contains('blank')) {
      return required;
    }
    final limit = RegExp(
      r'(?:longer than|more than) (\d+) characters',
    ).firstMatch(normalized);
    if (limit != null) return tooLong(int.parse(limit[1]!));
    return language == 'en' ? message : invalidField;
  }

  String get cancel => t('لغو', 'Cancel');
  String field(String key) => switch (key) {
    'label' => t('نام آدرس', 'Address label'),
    'recipient_name' => t('نام گیرنده', 'Recipient name'),
    'recipient_phone' => t('شماره تماس', 'Phone number'),
    'province' => t('ولایت', 'Province'),
    'city' => t('شهر', 'City'),
    'district' => t('ناحیه یا ولسوالی', 'District'),
    'street_address' => t('آدرس دقیق', 'Street / area / house'),
    'landmark' => t('نشانی نزدیک', 'Landmark (optional)'),
    'delivery_instructions' => t('راهنمای تحویل', 'Delivery note (optional)'),
    _ => key,
  };
  String label(String raw) => switch (raw.trim().toLowerCase()) {
    'home' || 'خانه' => t('خانه', 'Home'),
    'work' || 'محل کار' || 'کار' => t('محل کار', 'Work'),
    'family' || 'خانواده' => t('خانواده', 'Family'),
    'other' || 'دیگر' => t('دیگر', 'Other'),
    '' => t('آدرس تحویل', 'Delivery address'),
    _ => raw,
  };
  String country(String code) =>
      code == 'AF' ? t('افغانستان', 'Afghanistan') : code;
}
