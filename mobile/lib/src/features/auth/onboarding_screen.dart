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
        c.t('دواخانه مدرن درملتون', 'Darmalton pharmacy'),
        c.t(
          'خرید مطمئن دوا و مراقبت‌های صحی',
          'Trusted medicines & daily care',
        ),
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
          Align(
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
                      stops: page == 0
                          ? const [0, .25, .58, 1]
                          : const [0, .24, .56, 1],
                      colors: page == 0
                          ? const [
                              Colors.transparent,
                              Color(0x5916191b),
                              Color(0xE016191b),
                              V2.ink,
                            ]
                          : const [
                              Colors.transparent,
                              Color(0x6116191b),
                              Color(0xE616191b),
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
              padding: const EdgeInsets.fromLTRB(20, 15, 20, 32),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.start,
                      spacing: 8,
                      children: [
                        const AuthLanguageChoices(),
                        if (page == 2)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: V2
                                  .of(context)
                                  .surface
                                  .withValues(alpha: .9),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Text(
                                switch (c.language) {
                                  'ps' => 'له ۳ څخه ۳',
                                  'fa' => '۳ از ۳',
                                  _ => '3 of 3',
                                },
                                key: const Key('onboarding-final-step'),
                                style: V2.text(
                                  11,
                                  color: V2.of(context).ink,
                                  weight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                        else
                          TextButton(
                            onPressed: finish,
                            style: TextButton.styleFrom(
                              backgroundColor: V2
                                  .of(context)
                                  .surface
                                  .withValues(alpha: .9),
                              foregroundColor: V2.of(context).ink,
                              minimumSize: const Size(64, 32),
                              textStyle: V2
                                  .of(context)
                                  .text(12, weight: FontWeight.w600),
                            ),
                            child: Text(c.t('رد کردن', 'Skip')),
                          ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    flex: 0,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.sizeOf(context).height * .60,
                      ),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              scenes[page].$1,
                              textDirection: c.readingDirection,
                              style: const TextStyle(
                                color: Color(0xe6ffffff),
                                fontSize: 11,
                                height: 1.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _BalancedTitle(scenes[page].$2),
                            const SizedBox(height: 8),
                            Text(
                              scenes[page].$3,
                              textDirection: c.readingDirection,
                              style: const TextStyle(
                                color: Color(0xE6ffffff),
                                fontSize: 13,
                                height: 1.625,
                              ),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                runSpacing: 8,
                                spacing: 8,
                                children: [
                                  Semantics(
                                    label: '${page + 1} / 3',
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: List.generate(
                                        3,
                                        (i) => Container(
                                          width: i == page ? 28 : 8,
                                          height: 8,
                                          margin: EdgeInsetsDirectional.only(
                                            end: i == 2 ? 0 : 8,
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
                                    iconAlignment: IconAlignment.end,
                                    style: FilledButton.styleFrom(
                                      shape: const StadiumBorder(),
                                      minimumSize: Size(
                                        page == 2 ? 133 : 104,
                                        48,
                                      ),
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
                                      size: 18,
                                    ),
                                    label: Text(
                                      page == 2
                                          ? c.t('شروع کنید', 'Get started')
                                          : c.t('بعدی', 'Next'),
                                    ),
                                  ),
                                ],
                              ),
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

/// Match Stitch's text-balance without manual line breaks that become incorrect
/// on narrow viewports, different locales or enlarged text.
class _BalancedTitle extends StatelessWidget {
  const _BalancedTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      color: V2.surface,
      fontSize: 26,
      height: 1.25,
      fontWeight: FontWeight.bold,
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final painter = TextPainter(
          text: TextSpan(
            text: title,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: AuthCopy.of(context).readingDirection,
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.localeOf(context),
          maxLines: 2,
        )..layout(maxWidth: bounds.maxWidth);
        var width = bounds.maxWidth;
        if (!painter.didExceedMaxLines &&
            painter.computeLineMetrics().length == 2) {
          var low = width / 2;
          while (width - low > 1) {
            final proposal = (width + low) / 2;
            painter.layout(maxWidth: proposal);
            if (painter.didExceedMaxLines) {
              low = proposal;
            } else {
              width = proposal;
            }
          }
        }
        painter.dispose();
        return ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width),
          child: Text(
            title,
            textDirection: AuthCopy.of(context).readingDirection,
            style: style,
          ),
        );
      },
    );
  }
}
