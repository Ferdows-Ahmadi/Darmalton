import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/strings.dart';
import '../../presentation/v2/tokens.dart';

enum DirectoryGroup { medicines, vitamins, care, devices, baby, heart }

DirectoryGroup categoryGroup(String slug) {
  if (slug.contains('supple') ||
      slug.contains('suppel') ||
      slug.contains('vitamin') ||
      slug.contains('tonics')) {
    return DirectoryGroup.vitamins;
  }
  if (slug.contains('device')) return DirectoryGroup.devices;
  if (slug.contains('baby') || slug.contains('mother')) {
    return DirectoryGroup.baby;
  }
  if (slug.contains('heart') || slug.contains('calcium-channel')) {
    return DirectoryGroup.heart;
  }
  if (slug.contains('care') ||
      slug.contains('pain-relief') ||
      slug.contains('appiteite') ||
      slug.contains('brain-')) {
    return DirectoryGroup.care;
  }
  return DirectoryGroup.medicines;
}

extension DirectoryGroupDesign on DirectoryGroup {
  String get art =>
      'assets/stitch/${switch (this) {
        DirectoryGroup.medicines || DirectoryGroup.heart => 'cat-medicines',
        DirectoryGroup.vitamins => 'cat-vitamins',
        DirectoryGroup.care => 'cat-skin',
        DirectoryGroup.devices => 'cat-equipment',
        DirectoryGroup.baby => 'cat-baby',
      }}.webp';
  String get label => switch (this) {
    DirectoryGroup.medicines => DariStrings.t('دواها', 'Medicines'),
    DirectoryGroup.vitamins => DariStrings.t('ویتامین‌ها', 'Vitamins'),
    DirectoryGroup.care => DariStrings.t('مراقبت روزانه', 'Everyday care'),
    DirectoryGroup.devices => DariStrings.t('وسایل طبی', 'Devices'),
    DirectoryGroup.baby => DariStrings.t('مادر و کودک', 'Mother & baby'),
    DirectoryGroup.heart => DariStrings.t('صحت قلب', 'Heart health'),
  };
  Color get tint => const [
    Color(0xffe1eeff),
    Color(0xfffff3d9),
    Color(0xffddf2ea),
    Color(0xffe2f1f7),
    Color(0xfff9e9f0),
    Color(0xfff6e7ec),
  ][index];
}

String categoryPurpose(Category c) => switch (c.slug) {
  'antibiotic' || 'antibacterial' || 'anaerobic-bacteria' => DariStrings.t(
    'بسته‌های موجود و شرایط نسخه را ببینید.',
    'View packs and prescription requirements.',
  ),
  'pain-relief' => DariStrings.t(
    'شکل و بسته‌بندی دواهای این دسته را ببینید.',
    'Browse available pain relief formulations.',
  ),
  'proton-pump-inhabitor-ppi' => DariStrings.t(
    'بسته‌های این گروه از دواهای معده.',
    'Explore this group of stomach medicines.',
  ),
  'kidney-stones' => DariStrings.t(
    'محصولات دستهٔ کلیه و مجاری ادرار.',
    'Browse kidney and urinary products.',
  ),
  _ when categoryGroup(c.slug) == DirectoryGroup.vitamins => DariStrings.t(
    'قوت‌ها و بسته‌بندی‌های مکمل‌ها را ببینید.',
    'Compare supplement strengths and packs.',
  ),
  _ when categoryGroup(c.slug) == DirectoryGroup.heart => DariStrings.t(
    'محصولات دستهٔ قلب و فشار خون.',
    'Browse heart and blood pressure medicines.',
  ),
  _ => DariStrings.t(
    'محصولات و بسته‌های موجود در این دسته.',
    'Explore the products in this category.',
  ),
};

class DirectoryArt extends StatelessWidget {
  const DirectoryArt(this.group, {super.key, this.slug = '', this.size = 56});
  final DirectoryGroup group;
  final double size;
  final String slug;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: group.tint,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Image.asset(
      switch (slug) {
        'rx-department' => 'assets/stitch/prescription.webp',
        'otc-department' => 'assets/stitch/cat-medicines.webp',
        'pain-relief' => 'assets/stitch/cat-medicines.webp',
        'kidney-stones' => 'assets/stitch/cat-medicines.webp',
        'proton-pump-inhabitor-ppi' => 'assets/stitch/cat-medicines.webp',
        _ => group.art,
      },
      fit: BoxFit.contain,
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
        64,
        256,
      ),
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) => Icon(switch (group) {
        DirectoryGroup.medicines => Icons.medication_outlined,
        DirectoryGroup.vitamins => Icons.spa_outlined,
        DirectoryGroup.care => Icons.health_and_safety_outlined,
        DirectoryGroup.baby => Icons.child_care,
        DirectoryGroup.heart => Icons.monitor_heart_outlined,
        DirectoryGroup.devices => Icons.monitor_weight_outlined,
      }, color: V2.of(context).action),
    ),
  );
}

String shopperLabel(String slug) => switch (slug) {
  'medicines' => DirectoryGroup.medicines.label,
  'vitamins-supplements' => DariStrings.t(
    'ویتامین‌ها و مکمل‌ها',
    'Vitamins and supplements',
  ),
  'personal-care' => DariStrings.t('مراقبت شخصی', 'Personal care'),
  'skin-care' => DariStrings.t('مراقبت پوست', 'Skin care'),
  'baby-care' => DirectoryGroup.baby.label,
  'medical-devices' => DirectoryGroup.devices.label,
  _ => DariStrings.t('دستهٔ انتخاب‌شده', 'Selected category'),
};
