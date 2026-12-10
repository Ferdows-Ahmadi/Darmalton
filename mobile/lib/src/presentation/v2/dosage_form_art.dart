import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Unbranded illustrations of dosage forms, never representations of a particular pack.
enum IllustratedForm {
  tablet,
  capsule,
  softgel,
  bottle,
  injection,
  drops,
  tube,
  powder,
  spray,
  unspecified,
}

IllustratedForm illustratedFormOf(String value) {
  final form = value.trim().toLowerCase();
  if (form.contains('injection') ||
      form.contains('injectable') ||
      form.contains('infusion') ||
      form.contains('vial') ||
      form.contains('ampoule') ||
      form.contains('syringe')) {
    return IllustratedForm.injection;
  }
  if (form.contains('spray') || form.contains('aerosol')) {
    return IllustratedForm.spray;
  }
  if (form.contains('drop') || form.contains('ophthalmic')) {
    return IllustratedForm.drops;
  }
  if (form.contains('softgel') || form.contains('soft gel')) {
    return IllustratedForm.softgel;
  }
  if (form.contains('capsule')) return IllustratedForm.capsule;
  if (form.contains('tablet') ||
      form.contains('pill') ||
      form.contains('lozenge')) {
    return IllustratedForm.tablet;
  }
  if (form.contains('cream') ||
      form.contains('ointment') ||
      form.contains('gel') ||
      form.contains('paste')) {
    return IllustratedForm.tube;
  }
  if (form.contains('powder') ||
      form.contains('granule') ||
      form.contains('sachet')) {
    return IllustratedForm.powder;
  }
  if (form.contains('syrup') ||
      form.contains('solution') ||
      form.contains('suspension') ||
      form.contains('liquid') ||
      form.contains('elixir') ||
      form.contains('oil') ||
      form.contains('bottle')) {
    return IllustratedForm.bottle;
  }
  return IllustratedForm.unspecified;
}

class PackFormIllustration extends StatelessWidget {
  const PackFormIllustration({required this.form, super.key});
  final String form;

  @override
  Widget build(BuildContext context) => SizedBox.expand(
    child: CustomPaint(painter: _DosagePainter(illustratedFormOf(form))),
  );
}

class _DosagePainter extends CustomPainter {
  const _DosagePainter(this.form);
  final IllustratedForm form;
  static const ice = Color(0xfff8fbff),
      grey = Color(0xffb9c9de),
      blue = Color(0xff437ee5);
  static const navy = Color(0xff32508a), pale = Color(0xffc8ddff);
  Paint fill(Color color) => Paint()..color = color;
  Paint shade(Rect bounds, List<Color> colors) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    ).createShader(bounds);
  void rrect(Canvas c, Rect r, double radius, List<Color> colors) =>
      c.drawRRect(
        RRect.fromRectAndRadius(r, Radius.circular(radius)),
        shade(r, colors),
      );
  void stroke(Canvas c, Offset a, Offset b, Color color, double width) =>
      c.drawLine(
        a,
        b,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
  void artPath(Canvas c, Path p, List<Color> colors) =>
      c.drawPath(p, shade(p.getBounds(), colors));

  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    final s = math.min(size.width, size.height) / 100;
    c.save();
    c.translate((size.width - 100 * s) / 2, (size.height - 100 * s) / 2);
    c.scale(s);
    // A drawn ellipse is cheaper and more legible at grid size than a blurred photo shadow.
    c.save();
    c.translate(51, 77);
    c.scale(1, .16);
    const floor = Rect.fromLTWH(-31, -31, 62, 62);
    c.drawOval(
      floor,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x252b4f8b), Color(0x002b4f8b)],
        ).createShader(floor),
    );
    c.restore();
    switch (form) {
      case IllustratedForm.tablet:
        tablet(c, 33, 57, -.34, 1);
        tablet(c, 65, 44, .28, .91);
      case IllustratedForm.capsule:
        capsule(c, 47, 49, -.61, 1, false);
      case IllustratedForm.softgel:
        capsule(c, 37, 54, -.44, .69, true);
        capsule(c, 63, 42, -.83, .63, true);
      case IllustratedForm.bottle:
      case IllustratedForm.drops:
      case IllustratedForm.spray:
      case IllustratedForm.injection:
        bottle(c);
      case IllustratedForm.tube:
        c.save();
        c.translate(50, 50);
        c.rotate(.33);
        c.translate(-50, -50);
        final tube = Path()
          ..moveTo(32, 20)
          ..lineTo(68, 20)
          ..lineTo(61, 63)
          ..quadraticBezierTo(60, 68, 57, 69)
          ..lineTo(43, 69)
          ..quadraticBezierTo(39, 68, 38, 63)
          ..close();
        artPath(c, tube, [
          ice,
          const Color(0xffe0f0ff),
          const Color(0xff8fb0d8),
        ]);
        rrect(c, const Rect.fromLTWH(32, 20, 36, 5), 2, [grey, ice, grey]);
        final band = Path()
          ..moveTo(35, 34)
          ..lineTo(65.5, 33)
          ..lineTo(64, 44)
          ..lineTo(36.5, 47)
          ..close();
        artPath(c, band, [const Color(0xff68b9b1), const Color(0xff367e93)]);
        rrect(c, const Rect.fromLTWH(42, 68, 16, 9), 2, [grey, ice, grey]);
        c.restore();
      case IllustratedForm.powder:
        c.save();
        c.translate(50, 49);
        c.rotate(-.13);
        c.translate(-50, -49);
        final p = Path()
          ..moveTo(30, 20)
          ..lineTo(68, 20)
          ..quadraticBezierTo(65, 46, 70, 73)
          ..lineTo(31, 76)
          ..quadraticBezierTo(34, 47, 30, 20)
          ..close();
        artPath(c, p, [const Color(0xffadc7f1), ice, const Color(0xffb7cdec)]);
        stroke(c, const Offset(33, 26), const Offset(65, 26), grey, 2);
        stroke(c, const Offset(34, 69), const Offset(65, 67), grey, 2);
        artPath(
          c,
          Path()
            ..moveTo(32, 44)
            ..lineTo(67, 36)
            ..lineTo(68, 49)
            ..lineTo(33, 57)
            ..close(),
          [pale, blue],
        );
        c.restore();
      case IllustratedForm.unspecified:
        final doc = Path()
          ..moveTo(33, 21)
          ..lineTo(57, 21)
          ..lineTo(70, 34)
          ..lineTo(70, 70)
          ..quadraticBezierTo(70, 75, 65, 75)
          ..lineTo(33, 75)
          ..quadraticBezierTo(28, 75, 28, 70)
          ..lineTo(28, 26)
          ..quadraticBezierTo(28, 21, 33, 21)
          ..close();
        artPath(c, doc, [pale, ice, grey]);
        artPath(
          c,
          Path()
            ..moveTo(56, 21)
            ..lineTo(69, 34)
            ..lineTo(56, 34)
            ..close(),
          [ice, grey],
        );
        stroke(c, const Offset(39, 45), const Offset(58, 45), navy, 3);
        stroke(c, const Offset(39, 53), const Offset(56, 53), grey, 2.5);
        stroke(c, const Offset(39, 61), const Offset(51, 61), grey, 2.5);
    }
    c.restore();
  }

  void tablet(Canvas c, double x, double y, double a, double s) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    c.scale(s);
    c.drawOval(
      const Rect.fromLTWH(-21, -6, 42, 23),
      shade(const Rect.fromLTWH(-21, -6, 42, 23), [
        grey,
        const Color(0xff91a9ce),
      ]),
    );
    const top = Rect.fromLTWH(-21, -12, 42, 24);
    c.drawOval(
      top,
      shade(top, [ice, const Color(0xffedf3ff), const Color(0xffcadaee)]),
    );
    stroke(
      c,
      const Offset(-8, -9),
      const Offset(6, 8),
      const Color(0xffbecce1),
      2,
    );
    stroke(c, const Offset(-7, -9), const Offset(7, 7), Colors.white, 1.1);
    c.restore();
  }

  void capsule(Canvas c, double x, double y, double a, double s, bool soft) {
    c.save();
    c.translate(x, y);
    c.rotate(a);
    c.scale(s);
    const rect = Rect.fromLTWH(-34, -15, 68, 30);
    c.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(15)));
    c.drawRect(
      rect,
      shade(
        rect,
        soft
            ? [
                const Color(0xffffe9a9),
                const Color(0xffe9a140),
                const Color(0xffb5752b),
              ]
            : [Colors.white, ice, grey],
      ),
    );
    if (!soft) {
      const half = Rect.fromLTWH(-2, -16, 38, 32);
      c.drawRect(
        half,
        shade(half, [const Color(0xff7baeff), blue, const Color(0xff2459ae)]),
      );
      stroke(
        c,
        const Offset(-2, -15),
        const Offset(-2, 14),
        const Color(0xffa9bad3),
        1.3,
      );
    }
    stroke(
      c,
      const Offset(-21, -8),
      const Offset(-11, -9),
      const Color(0x99ffffff),
      2.5,
    );
    c.restore();
  }

  void bottle(Canvas c) {
    final injection = form == IllustratedForm.injection,
        drops = form == IllustratedForm.drops,
        spray = form == IllustratedForm.spray;
    final x = injection || drops ? 35.0 : 30.0,
        w = injection || drops ? 30.0 : 42.0,
        top = injection ? 35.0 : 33.0;
    final body = Path()
      ..moveTo(42, top - 6)
      ..lineTo(58, top - 6)
      ..lineTo(58, top)
      ..quadraticBezierTo(x + w, top + 3, x + w, top + 11)
      ..lineTo(x + w, 68)
      ..quadraticBezierTo(x + w, 76, x + w - 7, 76)
      ..lineTo(x + 7, 76)
      ..quadraticBezierTo(x, 76, x, 68)
      ..lineTo(x, top + 11)
      ..quadraticBezierTo(x, top + 2, 42, top)
      ..close();
    artPath(
      c,
      body,
      injection || spray
          ? [ice, pale, grey]
          : [
              const Color(0xffbbdedf),
              const Color(0xff72a7b8),
              const Color(0xff4a7d94),
            ],
    );
    if (drops) {
      artPath(
        c,
        Path()
          ..moveTo(42, 30)
          ..lineTo(46, 17)
          ..quadraticBezierTo(50, 11, 54, 17)
          ..lineTo(58, 30)
          ..close(),
        [ice, grey],
      );
      rrect(c, const Rect.fromLTWH(40, 27, 20, 6), 2, [ice, pale, grey]);
    } else if (spray) {
      rrect(c, const Rect.fromLTWH(44, 18, 12, 15), 2, [pale, grey]);
      rrect(c, const Rect.fromLTWH(44, 15, 23, 7), 2, [ice, grey]);
    } else {
      rrect(
        c,
        Rect.fromLTWH(38, top - 15, 24, 13),
        3,
        injection ? [grey, ice, grey] : [pale, ice, grey],
      );
      for (int i = 0; i < 4 && !injection; i++) {
        stroke(
          c,
          Offset(42 + i * 4, top - 12),
          Offset(42 + i * 4, top - 6),
          grey,
          1,
        );
      }
      if (injection) {
        rrect(c, Rect.fromLTWH(39, top - 16, 22, 4), 2, [blue, pale, blue]);
      }
    }
    // Plain color band with a light reflection. No trade dress, print or identity marks.
    rrect(
      c,
      Rect.fromLTWH(x + 1, 48, w - 2, 16),
      2,
      injection
          ? [pale, ice, pale]
          : [ice, const Color(0xffdbeefa), const Color(0xffa3c7db)],
    );
    stroke(
      c,
      Offset(x + 5, top + 10),
      Offset(x + 5, 45),
      const Color(0x99ffffff),
      2.2,
    );
  }

  @override
  bool shouldRepaint(_DosagePainter oldDelegate) => oldDelegate.form != form;
}
