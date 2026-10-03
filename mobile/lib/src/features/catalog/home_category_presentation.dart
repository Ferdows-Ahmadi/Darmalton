import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/strings.dart';

/// Short display aliases for known catalogue categories with missing Dari names.
/// Backend names/identity are never modified; unknown categories keep their data.
String homeCategoryLabel(Category category) {
  if (DariStrings.isEnglish) return category.name;
  if (category.nameDari.trim().isNotEmpty) return category.nameDari;
  return const {
        'antibacterial': 'ضد باکتری',
        'antibiotic': 'آنتی‌بیوتیک',
        'dietary-supplement': 'مکمل‌ها',
        'iron-supplement': 'مکمل آهن',
        'iron-supplements': 'مکمل آهن',
        'kidney-stones': 'سنگ کلیه',
        'pain-relief': 'تسکین درد',
      }[category.slug] ??
      category.name;
}

bool homeCategoryHasLocalizedLabel(Category category) =>
    DariStrings.isEnglish ||
    category.nameDari.trim().isNotEmpty ||
    const {
      'antibacterial',
      'antibiotic',
      'dietary-supplement',
      'iron-supplement',
      'iron-supplements',
      'kidney-stones',
      'pain-relief',
    }.contains(category.slug);

IconData homeCategoryIcon(String slug) => switch (slug) {
  'antibacterial' => Icons.medication_outlined,
  'antibiotic' => Icons.vaccines_outlined,
  'dietary-supplement' => Icons.spa_outlined,
  'iron-supplement' || 'iron-supplements' => Icons.water_drop_outlined,
  'kidney-stones' => Icons.health_and_safety_outlined,
  'pain-relief' => Icons.healing_outlined,
  _ => Icons.local_pharmacy_outlined,
};
