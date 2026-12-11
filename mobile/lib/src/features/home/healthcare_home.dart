import 'package:flutter/material.dart';
import '../../presentation/v2/stitch_symbols.dart';
import '../../core/customer_navigation.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';

/// Decorative hero art is never used as a package photograph.
class HealthcareHero extends StatelessWidget {
  const HealthcareHero({super.key});

  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final wide = MediaQuery.sizeOf(context).width >= 365;
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        Positioned.fill(
          child: CustomPaint(painter: _HomeWash(Directionality.of(context))),
        ),
        PositionedDirectional(
          end: -50,
          bottom: -74,
          width: 210,
          height: 270,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(120),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xffc4d8ff), Color(0xffaccbff)],
              ),
            ),
          ),
        ),
        PositionedDirectional(
          end: -5,
          bottom: 2,
          width: wide ? 170 : 132,
          height: wide ? 165 : 140,
          child: Image.asset(
            'assets/stitch/cat-medicines.webp',
            fit: BoxFit.contain,
            cacheWidth: 420,
            matchTextDirection: true,
            excludeFromSemantics: true,
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: wide ? 207 : 180),
          child: FractionallySizedBox(
            widthFactor: .64,
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(23, 21, 0, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    DariStrings.t(
                      'دواخانهٔ آنلاین شما',
                      'YOUR DIGITAL PHARMACY',
                    ),
                    style: V2
                        .text(
                          10.5,
                          color: const Color(0xff23375c),
                          weight: FontWeight.w800,
                          height: 1.25,
                        )
                        .copyWith(
                          letterSpacing: DariStrings.isEnglish ? 1.35 : 0,
                        ),
                  ),
                  const SizedBox(height: 7),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: DariStrings.t(
                            'مراقبت صحی،\n',
                            'Care, closer\n',
                          ),
                        ),
                        TextSpan(
                          text: DariStrings.t('نزدیک به شما', 'to you.'),
                          style: const TextStyle(color: V2.action),
                        ),
                      ],
                    ),
                    style: V2.text(
                      wide ? 35 : 31,
                      weight: FontWeight.w800,
                      color: V2.ink,
                      height: 1.06,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    DariStrings.t(
                      'دواها را پیدا کنید، نسخه بفرستید و سفارش خود را پیگیری کنید.',
                      'Find medicines, send a prescription and track your order in one place.',
                    ),
                    style: V2.text(13, color: V2.body, height: 1.32),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Soft vignette and a free-form blue silhouette beneath the capsule.
/// Its near edge follows reading order and fades before the search field.
class _HomeWash extends CustomPainter {
  const _HomeWash(this.direction);
  final TextDirection direction;
  @override
  void paint(Canvas canvas, Size size) {
    if (direction == TextDirection.rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final bounds = Offset.zero & size;
    final glow = Paint()
      ..shader = const RadialGradient(
        center: Alignment(.77, .18),
        radius: .82,
        colors: [Color(0xffc3d8ff), Color(0xffe6efff), V2.surface],
      ).createShader(bounds);
    canvas.drawRect(bounds, glow);
    final w = size.width, h = size.height;
    final shape = Path()
      ..moveTo(w, .17 * h)
      ..cubicTo(.90 * w, -.04 * h, .75 * w, -.02 * h, .69 * w, .27 * h)
      ..cubicTo(.66 * w, .42 * h, .64 * w, .52 * h, .59 * w, .58 * h)
      ..cubicTo(.53 * w, .74 * h, .63 * w, .90 * h, .73 * w, .77 * h)
      ..cubicTo(.81 * w, .66 * h, .90 * w, .87 * h, w, .72 * h)
      ..close();
    canvas.drawPath(
      shape,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffd0e0ff), Color(0xffaecbfa)],
        ).createShader(bounds),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, h * .86, w, h * .14),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00f4f6fc), V2.surface],
        ).createShader(Rect.fromLTWH(0, h * .86, w, h * .14)),
    );
  }

  @override
  bool shouldRepaint(_HomeWash oldDelegate) =>
      oldDelegate.direction != direction;
}

class HealthcareServices extends StatelessWidget {
  const HealthcareServices({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    final services = [
      (
        Icons.description_outlined,
        DariStrings.t('ارسال نسخه', 'Upload prescription'),
        '/prescription',
      ),
      (
        StitchSymbols.supportAgent,
        DariStrings.t('راهنمای دواخانه', 'Pharmacy help'),
        '/settings/help',
      ),
      (
        Icons.inventory_2_outlined,
        DariStrings.t('پیگیری سفارش', 'Track order'),
        '/orders',
      ),
    ];
    return Padding(
      padding: V2.gutter,
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        columnWidths: const {1: FixedColumnWidth(10), 3: FixedColumnWidth(10)},
        children: [
          TableRow(
            children: [
              for (var i = 0; i < services.length; i++) ...[
                if (i > 0) const SizedBox.shrink(),
                Material(
                  color: i == 0
                      ? const Color(0xffdbe8ff)
                      : const Color(0xfff7faff),
                  shadowColor: const Color(0x3836518d),
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xffd6e4fb)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: ValueKey('service-${services[i].$3}'),
                    onTap: () => openCustomerLocation(context, services[i].$3),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 94),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 5,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 34,
                            child: Center(
                              child: i == 0
                                  ? const ExcludeSemantics(
                                      child: Directionality(
                                        textDirection: TextDirection.ltr,
                                        child: Text(
                                          'Rx',
                                          style: TextStyle(
                                            fontFamily: 'serif',
                                            fontWeight: FontWeight.bold,
                                            fontSize: 28,
                                            height: 1,
                                            color: V2.action,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Icon(
                                      services[i].$1,
                                      size: 30,
                                      color: V2.action,
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            services[i].$2,
                            textAlign: TextAlign.center,
                            style: V2.text(
                              13,
                              weight: FontWeight.w700,
                              height: 1.14,
                              color: V2.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class SeasonalHealthcare extends StatelessWidget {
  const SeasonalHealthcare({super.key});
  @override
  Widget build(BuildContext context) {
    Localizations.localeOf(context);
    return Padding(
      padding: V2.gutter,
      child: Material(
        color: V2.action,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openCustomerLocation(context, '/categories'),
          child: Stack(
            children: [
              Positioned.fill(
                child: Image.asset(
                  'assets/stitch/home-family.webp',
                  matchTextDirection: true,
                  fit: BoxFit.cover,
                  cacheWidth: 900,
                  excludeFromSemantics: true,
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.centerStart,
                      end: AlignmentDirectional.centerEnd,
                      colors: [
                        Color(0xeb064cae),
                        Color(0x80034ba3),
                        Color(0x00044cb8),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                constraints: const BoxConstraints(minHeight: 94),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
                alignment: AlignmentDirectional.centerStart,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            DariStrings.t('مراقبت فصلی', 'Seasonal care'),
                            style: V2.text(
                              22,
                              weight: FontWeight.w800,
                              height: 1.18,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            DariStrings.t(
                              'محصولات مراقبت روزانه را ببینید.',
                              'Explore everyday care essentials.',
                            ),
                            style: V2.text(13, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      radius: 17,
                      backgroundColor: Colors.white,
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        size: 20,
                        color: V2.ink,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
