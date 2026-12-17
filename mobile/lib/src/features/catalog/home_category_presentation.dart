import 'package:flutter/material.dart';
import '../../core/models.dart';
import '../../core/strings.dart';

/// Concise UI aliases keyed by real categories, without changing classification.
/// Supplied localized names and unknown backend categories retain their own data.
String homeCategoryLabel(Category category) {
  if (DariStrings.isPashto) {
    if (category.namePashto.trim().isNotEmpty) return category.namePashto;
    return const {
          'allergy': 'حساسیت',
          'anaerobic-bacteria': 'بې‌هوا باکتریاوې',
          'antibiotics': 'انټي بیوټیکونه',
          'appiteite': 'اشتها',
          'brain-improve': 'د مغز روغتیا',
          'calcium-channel-blockers-ccbs': 'د کلسیم کانال بندوونکي',
          'diabetes': 'شکر',
          'digestive-health': 'د هاضمې روغتیا',
          'heart-health': 'د زړه روغتیا',
          'respiratory': 'تنفسي سیستم',
          'skin-care': 'د پوستکي پاملرنه',
          'antibacterial': 'د باکتریاوو ضد',
          'antibiotic': 'انټي بیوټیکونه',
          'dietary-supplement': 'غذایي بشپړوونکي',
          'iron-supplement': 'د اوسپنې بشپړوونکی',
          'iron-supplements': 'د اوسپنې بشپړوونکي',
          'kidney-stones': 'د پښتورګو تیږې',
          'pain-relief': 'د درد کمول',
          'proton-pump-inhabitor-ppi': 'د پروټون پمپ مخنیوونکي',
          'vitamins': 'ویټامینونه',
          'herbal-and-nutracatical-dietary-suppelments': 'بوټیز بشپړوونکي',
          'nutrition-and-dietary-supplements': 'غذایي بشپړوونکي',
          'netritional-and-mineral-suppelment-tonics':
              'غذایي او معدني تقویه کوونکي',
        }[category.slug] ??
        category.displayName;
  }
  if (DariStrings.isEnglish) {
    return const {
          'antibacterial': 'Antibacterial',
          'antibiotic': 'Antibiotics',
          'appiteite': 'Appetite',
          'brain-improve': 'Brain health',
          'calcium-channel-blockers-ccbs': 'Calcium channel blockers',
          'anaerobic-bacteria': 'Anaerobic bacteria',
          'kidney-stones': 'Kidney stones',
          'dietary-supplement': 'Dietary supplements',
          'iron-supplement': 'Iron supplement',
          'iron-supplements': 'Iron supplements',
          'pain-relief': 'Pain relief',
          'proton-pump-inhabitor-ppi': 'Proton pump inhibitors',
          'vitamins': 'Vitamins',
          'herbal-and-nutracatical-dietary-suppelments': 'Herbal supplements',
          'nutrition-and-dietary-supplements': 'Nutritional supplements',
          'netritional-and-mineral-suppelment-tonics':
              'Nutritional and mineral tonics',
        }[category.slug] ??
        category.name;
  }
  if (category.nameDari.trim().isNotEmpty) return category.nameDari;
  return const {
        'allergy': 'حساسیت',
        'anaerobic-bacteria': 'باکتری‌های بی‌هوازی',
        'antibiotics': 'آنتی‌بیوتیک‌ها',
        'appiteite': 'اشتها',
        'brain-improve': 'صحت مغز',
        'calcium-channel-blockers-ccbs': 'مسدودکننده‌های کانال کلسیم',
        'diabetes': 'دیابت',
        'digestive-health': 'صحت دستگاه هاضمه',
        'heart-health': 'صحت قلب',
        'respiratory': 'دستگاه تنفسی',
        'skin-care': 'مراقبت پوست',
        'antibacterial': 'ضد باکتری',
        'antibiotic': 'آنتی‌بیوتیک',
        'dietary-supplement': 'مکمل‌ها',
        'iron-supplement': 'مکمل آهن',
        'iron-supplements': 'مکمل‌های آهن',
        'kidney-stones': 'سنگ کلیه',
        'pain-relief': 'تسکین درد',
        'proton-pump-inhabitor-ppi': 'مهارکننده‌های پمپ پروتون',
        'vitamins': 'ویتامین‌ها',
        'herbal-and-nutracatical-dietary-suppelments': 'مکمل‌های گیاهی',
        'nutrition-and-dietary-supplements': 'مکمل‌های تغذیه‌ای',
        'netritional-and-mineral-suppelment-tonics':
            'تونیک‌های تغذیه‌ای و معدنی',
      }[category.slug] ??
      category.name;
}

bool homeCategoryHasLocalizedLabel(Category category) =>
    DariStrings.isEnglish ||
    (DariStrings.isPashto ? category.namePashto : category.nameDari)
        .trim()
        .isNotEmpty ||
    homeCategoryLabel(category) != category.name;

IconData homeCategoryIcon(String slug) => switch (slug) {
  'antibacterial' => Icons.medication_outlined,
  'antibiotic' => Icons.vaccines_outlined,
  'dietary-supplement' => Icons.spa_outlined,
  'iron-supplement' || 'iron-supplements' => Icons.water_drop_outlined,
  'kidney-stones' => Icons.health_and_safety_outlined,
  'pain-relief' => Icons.healing_outlined,
  _ => Icons.local_pharmacy_outlined,
};
