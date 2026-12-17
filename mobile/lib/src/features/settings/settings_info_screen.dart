import '../support/support_center.dart';
import '../home/published_content.dart';
import '../../presentation/v2/care_layout.dart';
import '../../presentation/v2/workflow_header.dart';
import '../../presentation/v2/tokens.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design_system.dart';
import '../../core/localized_text.dart';
import '../../core/strings.dart';

enum SettingsInfoKind { about, terms, privacy, help, contact }

class SettingsInfoScreen extends ConsumerWidget {
  const SettingsInfoScreen({required this.kind, super.key});

  final SettingsInfoKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (kind == SettingsInfoKind.help || kind == SettingsInfoKind.contact) {
      return SupportCenter(
        compose:
            GoRouterState.of(context).uri.queryParameters['compose'] == '1',
        initialThread: GoRouterState.of(
          context,
        ).uri.queryParameters['conversation'],
      );
    }
    final fallback = _content(kind);
    final page = ref
        .watch(publishedPagesProvider)
        .asData
        ?.value
        .where((item) => item.slug == kind.name)
        .firstOrNull;
    final body = page?.displayBody ?? fallback.body;
    if (kind == SettingsInfoKind.privacy) {
      return SupportHistoryScreen(
        privacyNotice: body,
        showPrivacyFirst:
            GoRouterState.of(context).uri.queryParameters['tab'] != 'support',
      );
    }
    return Scaffold(
      appBar: WorkflowHeader(
        page?.displayTitle ?? fallback.title,
        fallback: '/profile',
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            height: 96,
            decoration: careSurface(context, color: V2.of(context).tint),
            alignment: AlignmentDirectional.centerStart,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Icon(fallback.icon, color: V2.of(context).action, size: 37),
          ),
          const SizedBox(height: 12),
          for (final paragraph in body.split('\n\n'))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DarmaltonCard(
                child: Text(
                  paragraph,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
          if (kind == SettingsInfoKind.about) const PublishedLibrary(),
        ],
      ),
    );
  }
}

({String title, IconData icon, String body}) _content(
  SettingsInfoKind kind,
) => switch (kind) {
  SettingsInfoKind.about => (
    title: DariStrings.t('درباره درملتون', 'About Darmalton'),
    icon: Icons.local_pharmacy_outlined,
    body: DariStrings.t(
      'درملتون یک سامانه فروش آنلاین دوا و محصولات صحی با تجربه نخست به زبان دری است. '
          'قیمت، موجودی، نسخه و وضعیت سفارش فقط از سرور معتبر داروخانه دریافت می‌شود.',
      'Darmalton is an online pharmacy for medicines and health products, designed Dari-first. '
          'Prices, stock, prescriptions, and order status come only from the trusted pharmacy server.',
    ),
  ),
  SettingsInfoKind.terms => (
    title: DariStrings.t('شرایط استفاده', 'Terms of use'),
    icon: Icons.gavel_outlined,
    body: DariStrings.t(
      'از درملتون تنها برای سفارش قانونی و شخصی استفاده کنید. معلومات دوا آموزشی است و '
          'جای تشخیص یا نسخه داکتر را نمی‌گیرد. دواهای نسخه‌ای تنها پس از تأیید فارمسست '
          'قابل سفارش‌اند. سفارش، بازگشت و بازپرداخت تابع بررسی داروخانه است.',
      'Use Darmalton only for lawful personal orders. Medicine information is educational '
          'and does not replace diagnosis or a doctor\'s prescription. Prescription medicines '
          'can be ordered only after pharmacist approval. Orders, returns, and refunds are subject to pharmacy review.',
    ),
  ),
  SettingsInfoKind.privacy => (
    title: DariStrings.t('حریم خصوصی', 'Privacy'),
    icon: Icons.privacy_tip_outlined,
    body: DariStrings.t(
      'توکن ورود در ذخیره امن دستگاه نگهداری می‌شود. مشخصات عمومی، تصاویر و آخرین قیمت‌های دریافت‌شده برای مرور آفلاین ذخیره می‌شوند. '
          'قیمت و موجودی پیش از ثبت سفارش دوباره بررسی می‌شوند. نسخه و معلومات پرداخت در حافظهٔ عمومی ذخیره نمی‌شوند. نسخه‌های ارسالی فقط برای مالک و کارکنان مجاز قابل دسترس است.\n\n'
          'عکس پروفایل و معلومات صحی اختیاری از راه حساب شما در دسترس است.',
      'The sign-in token is stored in secure device storage. Product details, images and last-known prices can be saved for offline browsing. '
          'Prices and stock are checked again before orders are placed. Prescriptions and payment details are excluded from the public cache. Uploaded prescriptions are visible only to their owner and authorized staff.\n\n'
          'Your profile photo and optional health information are available through your account.',
    ),
  ),
  SettingsInfoKind.help => (
    title: DariStrings.t('مرکز کمک', 'Help center'),
    icon: Icons.support_agent_rounded,
    body: DariStrings.t(
      'برای مشکل ورود، سفارش یا نسخه ابتدا اتصال اینترنت را بررسی و صفحه را تازه کنید. '
          'اگر مشکل ادامه داشت، شماره سفارش یا نسخه را یادداشت و با پشتیبانی تماس بگیرید. '
          'هیچ‌گاه رمز عبور یا کد ورود خود را برای دیگران نفرستید.',
      'For sign-in, order, or prescription problems, first check your internet connection and refresh. '
          'If the problem continues, note the order or prescription number and contact support. '
          'Never share your password or sign-in code.',
    ),
  ),
  SettingsInfoKind.contact => (
    title: DariStrings.t('تماس با ما', 'Contact us'),
    icon: Icons.contact_support_outlined,
    body: DariStrings.t(
      'برای کمک درباره سفارش یا نسخه، شماره مربوط را یادداشت کنید و از راه تماس رسمی داروخانه استفاده نمایید.',
      'For help with an order or prescription, note its reference number and use the pharmacy’s official support channel.',
    ),
  ),
};
