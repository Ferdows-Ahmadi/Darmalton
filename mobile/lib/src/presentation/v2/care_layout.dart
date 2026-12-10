import 'package:flutter/material.dart';
import 'tokens.dart';

/// Low-elevation surfaces and section headings for the customer journey.
BoxDecoration careSurface({Color color = Colors.white, double radius = 16}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x101c3870),
          blurRadius: 12,
          offset: Offset(0, 3),
        ),
      ],
    );

class CareHeading extends StatelessWidget {
  const CareHeading({
    required this.title,
    required this.icon,
    this.detail,
    super.key,
  });
  final String title;
  final String? detail;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: V2.tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: V2.action, size: 23),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: V2.text(
                21,
                weight: FontWeight.w700,
                color: V2.ink,
                height: 1.28,
              ),
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  detail!,
                  style: V2.text(12, color: V2.body, height: 1.38),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
