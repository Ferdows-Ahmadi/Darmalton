import 'package:flutter/widgets.dart';

import '../../core/api_client.dart';
import '../../core/google_identity_service.dart';
import '../../core/strings.dart';

/// App-owned authentication copy uses the existing application locale.
class AuthCopy {
  const AuthCopy(this.language);

  factory AuthCopy.of(BuildContext context) =>
      AuthCopy(Localizations.localeOf(context).languageCode);

  final String language;

  TextDirection get readingDirection =>
      language == 'en' ? TextDirection.ltr : TextDirection.rtl;

  String t(String fa, String en) => DariStrings.tForLanguage(language, fa, en);
  String get signIn => t('ورود', 'Sign in');
  String get createAccount => t('ایجاد حساب', 'Create account');
  String get createTitle => t('ساخت حساب جدید', 'Create your account');
  String get signInBody => t(
    'با نشانی ایمیل و رمز عبور خود وارد درملتون شوید.',
    'Sign in to Darmalton with your email and password.',
  );
  String get createBody => t(
    'حساب درملتون خود را با ایمیل یا گوگل ایجاد کنید.',
    'Create your Darmalton account with email or Google.',
  );
  String get google => t('ادامه با حساب گوگل', 'Continue with Google');
  String get or => t('یا', 'or');
  String get email => t('آدرس ایمیل', 'Email address');
  String get password => t('رمز عبور', 'Password');
  String get nameOptional => t('نام (اختیاری)', 'Name (optional)');
  String get firstName => t('نام', 'First name');
  String get lastName => t('تخلص', 'Last name');
  String get phone => t('شماره تماس (اختیاری)', 'Phone number (optional)');
  String get showPassword => t('نمایش رمز', 'Show password');
  String get hidePassword => t('پنهان کردن رمز', 'Hide password');
  String get signingIn => t('در حال ورود…', 'Signing in…');
  String get creating => t('در حال ایجاد حساب…', 'Creating account…');
  String get googlePending =>
      t('در حال ادامه با گوگل…', 'Continuing with Google…');
  String get newCustomer => t('در درملتون تازه هستید؟', 'New to Darmalton?');
  String get existingCustomer =>
      t('قبلاً حساب دارید؟', 'Already have an account?');
  String get guest => t('ادامه به‌عنوان مهمان', 'Continue as guest');
  String get forgotPassword => t('فراموشی رمز عبور؟', 'Forgot password?');
  String get recoveryUnavailable => t(
    'بازیابی رمز عبور هنوز در درملتون فعال نیست. اگر این حساب قبلاً با گوگل متصل شده است، از همان روش وارد شوید؛ در غیر آن با پشتیبانی تماس بگیرید.',
    'Password recovery is not available yet. If this account was already linked to Google, sign in using that method; otherwise contact support.',
  );
  String get support => t('کمک و پشتیبانی', 'Help & support');
  String get close => t('بستن', 'Close');
  String get back => t('بازگشت', 'Back');
  String get emailInvalid =>
      t('یک آدرس ایمیل معتبر وارد کنید.', 'Enter a valid email address.');
  String get required => t('این بخش الزامی است.', 'This field is required.');
  String get passwordLength =>
      t('رمز عبور حداقل ۸ نویسه باشد.', 'Use at least 8 characters.');
  String get phoneInvalid => t(
    'شماره معتبر افغانستان را مانند +93 700 123 456 وارد کنید.',
    'Enter a valid Afghan number, such as +93 700 123 456.',
  );
  String get invalidFields => t(
    'معلومات حساب را بررسی و دوباره کوشش کنید.',
    'Check your account details and try again.',
  );
  String get invalidCredentials =>
      t('ایمیل یا رمز عبور درست نیست.', 'The email or password is incorrect.');
  String get networkFailure => t(
    'ارتباط برقرار نشد. اینترنت خود را بررسی و دوباره کوشش کنید.',
    'Could not connect. Check your internet connection and try again.',
  );
  String get serverFailure => t(
    'ورود انجام نشد. دوباره کوشش کنید.',
    'Could not complete sign-in. Please try again.',
  );
  String get cancelled => t(
    'ورود با گوگل لغو شد. می‌توانید دوباره کوشش کنید یا بدون ورود ادامه دهید.',
    'Google sign-in was cancelled. You can try again or continue as guest.',
  );
  String get googleConfiguration => t(
    'تنظیمات ورود با گوگل کامل نیست. از ایمیل استفاده کنید یا با پشتیبانی تماس بگیرید.',
    'Google sign-in is not configured yet. Use email or contact support.',
  );
  String get googleUnsupported => t(
    'ورود با گوگل در این دستگاه پشتیبانی نمی‌شود. از ایمیل استفاده کنید.',
    'Google sign-in is unavailable on this device. Use email instead.',
  );
  String get googleFailure => t(
    'ورود با گوگل انجام نشد. دوباره کوشش کنید یا از ایمیل استفاده کنید.',
    'Could not complete Google sign-in. Try again or use email instead.',
  );
  String get googleUnavailable => t(
    'ورود با گوگل فعلاً در دسترس نیست. دوباره کوشش کنید یا از ایمیل استفاده کنید.',
    'Google sign-in is currently unavailable. Try again or use email instead.',
  );
  String get googleEmailUnverified => t(
    'گوگل آدرس ایمیل این حساب را تأیید نکرد. از حساب گوگل با ایمیل تأییدشده یا ورود با ایمیل استفاده کنید.',
    'Google could not verify this account’s email. Use a verified Google account or sign in with email.',
  );
  String get inactiveAccount => t(
    'این حساب غیرفعال است. با پشتیبانی تماس بگیرید.',
    'This account is inactive. Contact support.',
  );
  String get customerRequired => t(
    'این حساب باید از روش فعلی ورود کارمندان استفاده کند.',
    'This account must use its existing staff sign-in method.',
  );
  String get existingEmailConflict => t(
    'این ایمیل قبلاً حساب دارد. برای تأیید مالکیت با روش فعلی آن حساب وارد شوید.',
    'This email already has an account. Sign in using its existing method to verify ownership.',
  );
  String get entryTitle =>
      t('سلامتی شما، نزدیک‌تر به خانه', 'Your health, closer to home');
  String get entryBody => t(
    'دواها را مرور کنید یا برای مدیریت سفارش‌ها و نسخه‌ها وارد حساب شوید.',
    'Browse medicines, or sign in to manage your orders and prescriptions.',
  );
  String get entryAction => t('ورود / ایجاد حساب', 'Sign in / Create account');

  String apiError(ApiException error) {
    // Provider verification and account restrictions are not password errors.
    // Stable backend codes select localized UI copy; backend text is not shown.
    switch (error.code) {
      case 'account_email_unavailable':
        return t(
          'ارسال ایمیل فعلاً در دسترس نیست. بعداً دوباره کوشش کنید.',
          'Account email is temporarily unavailable. Try again later.',
        );
      case 'invalid_google_token':
      case 'google_challenge_invalid':
        return googleFailure;
      case 'google_sign_in_unavailable':
      case 'google_auth_unavailable':
        return googleUnavailable;
      case 'google_configuration_error':
      case 'google_auth_not_configured':
        return googleConfiguration;
      case 'google_email_unverified':
        return googleEmailUnverified;
      case 'inactive_account':
        return inactiveAccount;
      case 'google_customer_required':
      case 'customer_required':
        return customerRequired;
      case 'google_link_required':
        return existingEmailConflict;
    }
    if (error.code?.startsWith('google_') ?? false) return googleFailure;
    if (error.statusCode == 409) return existingEmailConflict;
    if (error.fields.values
        .join(' ')
        .toLowerCase()
        .contains('invalid email or password')) {
      return invalidCredentials;
    }
    if (error.statusCode == 429) return DariStrings.rateLimit(language);
    if (error.fields.isNotEmpty) return invalidFields;
    if (error.statusCode == 400 || error.statusCode == 401) {
      return invalidCredentials;
    }
    if (error.statusCode == null) return networkFailure;
    return serverFailure;
  }

  String error(Object? error) => switch (error) {
    GoogleIdentityException(:final kind) => switch (kind) {
      GoogleIdentityFailure.cancelled => cancelled,
      GoogleIdentityFailure.configuration => googleConfiguration,
      GoogleIdentityFailure.unsupported => googleUnsupported,
      GoogleIdentityFailure.network => networkFailure,
      GoogleIdentityFailure.failed => googleFailure,
    },
    ApiException exception => apiError(exception),
    _ => serverFailure,
  };

  String? fieldError(Object? error, String field) {
    if (error is! ApiException || !error.fields.containsKey(field)) return null;
    final value = error.fields[field];
    final messages = value is List
        ? value.map((v) => '$v').toList()
        : ['$value'];
    return messages
        .map((message) => _fieldMessage(field, message))
        .toSet()
        .join('\n');
  }

  String _fieldMessage(String field, String message) {
    final normalized = message.toLowerCase();
    if (field == 'current_password' && normalized.contains('incorrect')) {
      return t(
        'رمز عبور فعلی درست نیست.',
        'Your current password is incorrect.',
      );
    }
    final length = RegExp(
      r'(?:longer than|more than) (\d+) characters',
    ).firstMatch(normalized);
    if (length != null) {
      return DariStrings.tForLanguage(
        language,
        'حداکثر ${length[1]} نویسه وارد کنید.',
        'Use no more than ${length[1]} characters.',
        pashto: 'تر ${length[1]} تورو پورې ولیکئ.',
      );
    }
    if (normalized.contains('too short') || normalized.contains('at least 8')) {
      return passwordLength;
    }
    if (normalized.contains('too common')) {
      return t(
        'این رمز عبور بسیار رایج است. رمز دیگری انتخاب کنید.',
        'This password is too common. Choose a different one.',
      );
    }
    if (normalized.contains('entirely numeric')) {
      return t(
        'رمز عبور نباید تنها از ارقام باشد.',
        'Your password cannot contain only numbers.',
      );
    }
    if (normalized.contains('too similar')) {
      return t(
        'رمز عبور به معلومات شخصی شما بسیار نزدیک است.',
        'Your password is too similar to your personal details.',
      );
    }
    if (normalized.contains('already exists') ||
        normalized.contains('unique')) {
      if (field == 'email') return existingEmailConflict;
      if (field == 'phone') {
        return t(
          'این شماره تماس قبلاً استفاده شده است.',
          'This phone number is already in use.',
        );
      }
      return t(
        'این معلومات قبلاً استفاده شده است. معلومات خود را بررسی کنید.',
        'These details are already in use. Check your information.',
      );
    }
    if (normalized.contains('email')) return emailInvalid;
    if (normalized.contains('phone') || normalized.contains('afghan')) {
      return phoneInvalid;
    }
    if (normalized.contains('required') || normalized.contains('blank')) {
      return required;
    }
    return t('معلومات این بخش را بررسی کنید.', 'Check this field.');
  }
}
