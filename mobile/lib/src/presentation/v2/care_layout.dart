import 'package:flutter/material.dart';
import 'tokens.dart';

/// Low-elevation surfaces and section headings for the customer journey.
BoxDecoration careSurface(
  BuildContext context, {
  Color? color,
  double radius = 16,
}) => BoxDecoration(
  color: color ?? V2.of(context).panel,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: V2.of(context).line),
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
          color: V2.of(context).tint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: V2.of(context).action, size: 23),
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
                color: V2.of(context).ink,
                height: 1.28,
              ),
            ),
            if (detail != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  detail!,
                  style: V2.text(12, color: V2.of(context).body, height: 1.38),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
