import 'package:flutter/material.dart';
import 'models.dart';

/// The customer's Dari-first selection extended with Pashto for courier duties.
enum Language {
  fa('دری'),
  ps('پښتو'),
  en('English');

  const Language(this.label);
  final String label;
  Locale get locale => Locale(name);
  TextDirection get direction =>
      this == en ? TextDirection.ltr : TextDirection.rtl;
  String t(String en, String fa, String ps) => [fa, ps, en][index];
  String get deliveries => t('Deliveries', 'تحویلی‌ها', 'سپارنې');
  String get map => t('Map', 'نقشه', 'نقشه');
  String get finances => t('Finances', 'مالی', 'مالي');
  String get profile => t('Profile', 'حساب', 'حساب');
  String get signIn => t('Sign in', 'ورود', 'ننوتل');
  String get today => t('Today', 'امروز', 'نن');
  String get retry => t('Try again', 'کوشش دوباره', 'بیا هڅه وکړئ');
  String get due => t('Amount due', 'مبلغ قابل پرداخت', 'د ورکړې اندازه');
  String get received =>
      t('Cash received', 'پول دریافت‌شده', 'ترلاسه شوې نغدې');
  String get reason => t('Reason', 'دلیل', 'لامل');
  String get cash =>
      t('Cash on delivery', 'پرداخت نقدی هنگام تحویل', 'د سپارلو پر مهال نغدې');
  String get payment => t('Payment', 'پرداخت', 'تادیه');
  String get held =>
      t('Cash in hand', 'پول نقد نزد شما', 'ستاسو سره نغدې پیسې');
  String get outstanding => t('Outstanding', 'باقی‌مانده', 'پاتې');
  String get history => t('History', 'سابقه', 'مخینه');
  String get noJobs =>
      t('No assignments yet', 'هنوز تحویلی ندارید', 'تر اوسه سپارنې نشته');
  String get noCash =>
      t('No cash to collect', 'پول نقد نگیرید', 'نغدې مه اخلئ');
  String get routeMessage => t(
    'Sharing location during a delivery',
    'موقعیت هنگام تحویل شریک می‌شود',
    'د سپارلو پر مهال موقعیت شریکېږي',
  );
  String get change => t(
    'Your deliveries or settlements changed. Open the app to review.',
    'تحویلی یا تصفیه تغییر کرد. برنامه را بررسی کنید.',
    'سپارنه یا تصفیه بدله شوه. اپلیکیشن وګورئ.',
  );
  String get returnTip => t(
    'Keep the package separate and return it to the pharmacy for inspection.',
    'بسته را جدا نگه دارید و برای بررسی به دواخانه برگردانید.',
    'بسته جلا وساتئ او د کتنې لپاره یې درملتون ته یوسئ.',
  );
  String get startGps => t('Share location', 'اشتراک موقعیت', 'موقعیت شریکول');
  String get gpsHint => t(
    'Share location only while delivering. Stops on completion or loss of access.',
    'موقعیت تنها هنگام تحویل شریک می‌شود. با پایان تحویل یا لغو دسترسی متوقف می‌شود.',
    'موقعیت یوازې د سپارنې پر مهال شریکېږي. د سپارلو په پای یا د لاسرسي په لغوه کېدو بندېږي.',
  );
  String get noMap => t(
    'Use the written address if the map is unavailable.',
    'اگر نقشه کار نکرد، از آدرس نوشته‌شده استفاده کنید.',
    'که نقشه نه وي، لیکل شوې پته وکاروئ.',
  );
  String move(Move m) => switch (m) {
    Move.accept => t('Accept assignment', 'پذیرفتن تحویلی', 'سپارنه منل'),
    Move.decline => t('Decline assignment', 'نپذیرفتن تحویلی', 'سپارنه نه منم'),
    Move.pickup => t(
      'Confirm pickup',
      'تأیید دریافت بسته',
      'د بستې اخیستل تایید کړئ',
    ),
    Move.start => t('Start delivery', 'شروع تحویلی', 'سپارنه پیل کړئ'),
    Move.deliver => t('Complete delivery', 'تکمیل تحویلی', 'سپارنه بشپړه کړئ'),
    Move.fail => t('Unsuccessful', 'تحویل نشد', 'ونه سپارل شوه'),
    Move.refuse => t('Customer refused', 'مشتری نپذیرفت', 'پېرودونکي ونه منله'),
    Move.handCash => t(
      'Submit cash handover',
      'ثبت تسلیمی پول',
      'د پیسو سپارل ثبت کړئ',
    ),
  };
  String status(String code) => switch (code) {
    'ASSIGNED' => t('Assigned', 'واگذار شده', 'ټاکل شوې'),
    'DECLINED' => t('Declined', 'پذیرفته نشد', 'ونه منل شوه'),
    'ACCEPTED' => t('Accepted', 'پذیرفته شده', 'منل شوې'),
    'PICKED' => t('Collected', 'دریافت شد', 'ترلاسه شوه'),
    'IN_TRANSIT' => t('On the way', 'در مسیر', 'په لاره'),
    'DELIVERED' => t('Delivered', 'تحویل شد', 'وسپارل شوه'),
    'FAILED' => t('Failed', 'ناموفق', 'ناکامه'),
    'REFUSED' => t('Refused', 'رد شد', 'رد شوه'),
    'CANCELLED' => t('Cancelled', 'لغو شد', 'لغوه شوه'),
    'QUARANTINED' => t(
      'Returned for review',
      'برگشت برای بررسی',
      'د کتنې لپاره ستنه شوه',
    ),
    'DISPOSED' => t('Closed', 'بسته شد', 'تړل شوې'),
    'PENDING' => t('Pending', 'در انتظار تأیید', 'تایید ته منتظر'),
    'PAID' => t('Paid', 'پرداخت شد', 'ورکړل شوې'),
    'CONFIRMED' => t('Confirmed', 'تأیید شد', 'تایید شوه'),
    'REJECTED' => t('Rejected', 'رد شد', 'رد شوه'),
    'UNPAID' => t('Unpaid', 'پرداخت نشده', 'ناورکړې'),
    'REFUNDED' => t('Refunded', 'بازپرداخت شد', 'بېرته ورکړل شوې'),
    'live' => t('Sharing location', 'موقعیت شریک است', 'موقعیت شریکېږي'),
    'checking' => t('Checking access', 'بررسی دسترسی', 'د لاسرسي کتنه'),
    'waiting' => t('Waiting for GPS', 'در انتظار موقعیت', 'موقعیت ته منتظر'),
    'disabled' => error(Fault.disabled),
    'offline' => error(Fault.offline),
    'stale' => t('Location out of date', 'موقعیت قدیمی است', 'موقعیت زوړ دی'),
    'stopped' => t('Sharing off', 'اشتراک متوقف است', 'شریکول بند دي'),
    _ => t(
      'Contact dispatch',
      'با مسئول توزیع تماس بگیرید',
      'د وېش له مسوول سره اړیکه ونیسئ',
    ),
  };
  String error(Fault fault) => switch (fault) {
    Fault.login => t(
      'Check your email, password and verification code.',
      'ایمیل، رمز و کود تأیید را بررسی کنید.',
      'برېښنالیک، پټنوم او تایید کوډ وګورئ.',
    ),
    Fault.denied => t(
      'An authorized courier account is required.',
      'حساب معتبر پیک لازم است.',
      'د مجاز سپارونکي حساب ته اړتیا ده.',
    ),
    Fault.expired => t(
      'Sign in again to verify access.',
      'برای تأیید دسترسی دوباره وارد شوید.',
      'د لاسرسي لپاره بیا ننوځئ.',
    ),
    Fault.offline => t(
      'Not synchronized. Check your connection.',
      'همگام نشد. اتصال را بررسی کنید.',
      'همغږي نه شوه. اړیکه وګورئ.',
    ),
    Fault.retry => t(
      'No confirmation. Do not collect twice. Retry the same request.',
      'تأیید نشد. دوباره پول نگیرید. همان درخواست را تکرار کنید.',
      'تایید نه شوه. بیا پیسې مه اخلئ. هماغه غوښتنه تکرار کړئ.',
    ),
    Fault.rejected => t(
      'Request rejected. Refresh and check with dispatch.',
      'درخواست رد شد. تازه کنید و با مسئول توزیع تماس بگیرید.',
      'غوښتنه رد شوه. تازه یې کړئ او له مسوول سره اړیکه ونیسئ.',
    ),
    Fault.unavailable => t(
      'Unavailable. Try again or contact dispatch.',
      'در دسترس نیست. دوباره کوشش کنید یا با مسئول توزیع تماس بگیرید.',
      'شتون نه لري. بیا هڅه وکړئ یا له مسوول سره اړیکه ونیسئ.',
    ),
    Fault.permissions => t(
      'Allow location in Android settings to share your route.',
      'دسترسی به موقعیت را در تنظیمات فعال کنید.',
      'په تنظیماتو کې موقعیت ته اجازه ورکړئ.',
    ),
    Fault.notification => t(
      'Allow notifications before sharing location.',
      'اجازه اعلان را پیش از اشتراک موقعیت فعال کنید.',
      'د موقعیت شریکولو لپاره خبرتیاوې فعالې کړئ.',
    ),
    Fault.disabled => t(
      'Enable GPS in phone settings.',
      'موقعیت‌یابی را در تنظیمات فعال کنید.',
      'په تنظیماتو کې موقعیت فعال کړئ.',
    ),
    Fault.missing => t(
      'Check the amount and explain any difference.',
      'مبلغ را بررسی کنید و دلیل تفاوت را بنویسید.',
      'اندازه وګورئ او د توپیر لامل ولیکئ.',
    ),
    Fault.conflict => t(
      'Assignment changed. Refresh before continuing.',
      'تحویلی تغییر کرد. ابتدا تازه کنید.',
      'سپارنه بدله شوه. لومړی یې تازه کړئ.',
    ),
  };
}

extension Stage on Job {
  String get phase => tracking
      ? state
      : transit
      ? 'PICKED'
      : accepted && active
      ? 'ACCEPTED'
      : state;
}
