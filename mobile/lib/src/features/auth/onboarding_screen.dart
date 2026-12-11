import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';
import 'auth_components.dart';
import 'auth_copy.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  final pager = PageController();
  var page = 0;
  var leaving = false;
  @override
  void dispose() {
    pager.dispose();
    super.dispose();
  }

  Future<void> finish() async {
    if (leaving) return;
    leaving = true;
    try {
      await ref.read(guestAccountPromptProvider.notifier).markSeen();
    } finally {
      if (mounted) context.go('/welcome');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AuthCopy.of(context);
    final scenes = [
      (
        c.t('دواخانه درملتون', 'Darmalton pharmacy'),
        c.t('خرید مطمئن دوا و محصولات صحی', 'Trusted medicines & daily care'),
        c.t(
          'دواها، ویتامین‌ها و محصولات مراقبتی را با معلومات روشن و قیمت‌های مشخص پیدا کنید.',
          'Discover medicines, vitamins and care essentials with clear product details and pricing.',
        ),
      ),
      (
        c.t('خدمات نسخه داکتر', 'Prescription services'),
        c.t(
          'ارسال نسخه و بررسی توسط فارمسست',
          'Submit prescriptions for pharmacist review',
        ),
        c.t(
          'تصویر نسخه داکتر خود را محرمانه بفرستید تا فارمسست اقلام مورد نیاز را بررسی کند.',
          'Send your prescription privately for review by the pharmacy team.',
        ),
      ),
      (
        c.t('تحویل سفارش', 'Pharmacy delivery'),
        c.t('ارسال دوا در ساحات تحت پوشش', 'Delivery in supported locations'),
        c.t(
          'آدرس تحویل خود را انتخاب کنید و وضعیت سفارش‌تان را در برنامه پیگیری کنید.',
          'Choose your delivery address and follow your order in the app.',
        ),
      ),
    ];
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          PageView.builder(
            controller: pager,
            itemCount: 3,
            onPageChanged: (v) => setState(() => page = v),
            itemBuilder: (context, i) => Image.asset(
              'assets/stitch/onboarding-${i + 1}.webp',
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              key: Key('onboarding-photo-$i'),
            ),
          ),
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 112,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x73000000), Colors.transparent],
                  ),
                ),
              ),
            ),
          ),
          const Align(
            alignment: Alignment.bottomCenter,
            child: FractionallySizedBox(
              widthFactor: 1,
              heightFactor: .3843,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0, .25, .58, 1],
                      colors: [
                        Colors.transparent,
                        Color(0x59181715),
                        Color(0xE0181715),
                        V2.ink,
                      ],
                    ),
                  ),
                  child: SizedBox.expand(),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const AuthLanguageChoices(),
                      TextButton(
                        onPressed: finish,
                        style: TextButton.styleFrom(
                          backgroundColor: V2.surface.withValues(alpha: .9),
                          foregroundColor: V2.ink,
                          minimumSize: const Size(64, 32),
                          textStyle: V2.text(12, weight: FontWeight.w600),
                        ),
                        child: Text(c.t('رد کردن', 'Skip')),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .60,
                      ),
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              scenes[page].$1,
                              style: const TextStyle(
                                color: Color(0xffffd4bc),
                                fontSize: 11,
                                height: 1.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              scenes[page].$2,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 26,
                                height: 1.25,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              scenes[page].$3,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                height: 1.625,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Semantics(
                                  label: '${page + 1} / 3',
                                  child: Row(
                                    children: List.generate(
                                      3,
                                      (i) => Container(
                                        width: i == page ? 24 : 7,
                                        height: 7,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            7,
                                          ),
                                          color: i == page
                                              ? V2.action
                                              : Colors.white60,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                FilledButton.icon(
                                  key: const Key('onboarding-next'),
                                  style: FilledButton.styleFrom(
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: page == 2
                                      ? finish
                                      : () {
                                          if (MediaQuery.disableAnimationsOf(
                                            context,
                                          )) {
                                            pager.jumpToPage(page + 1);
                                          } else {
                                            pager.nextPage(
                                              duration: const Duration(
                                                milliseconds: 230,
                                              ),
                                              curve: Curves.easeOut,
                                            );
                                          }
                                        },
                                  icon: Icon(
                                    page == 2
                                        ? StitchSymbols.check
                                        : StitchSymbols.arrowForward,
                                    size: 17,
                                  ),
                                  label: Text(
                                    page == 2
                                        ? c.t('شروع کنید', 'Get started')
                                        : c.t('بعدی', 'Next'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
