import '../../core/models.dart';

// Approved exact-SKU display aliases. Backend identity, numbers and SKU remain
// untouched; lexical translation also covers compact/compound pack strings.
const _aliases = <String, String>{
  'tablet': 'قرص',
  'tablets': 'قرص',
  'capsule': 'کپسول',
  'capsules': 'کپسول',
  'bottle': 'بوتل',
  'bottles': 'بوتل',
  'syrup': 'شربت',
  'syrups': 'شربت',
  'suspension': 'سوسپانسیون',
  'suspensions': 'سوسپانسیون',
  'powder': 'پودر',
  'powders': 'پودر',
  'pack': 'بسته',
  'packs': 'بسته',
  'sachet': 'ساشه',
  'sachets': 'ساشه',
  'drop': 'قطره',
  'drops': 'قطره',
  'vial': 'ویال',
  'vials': 'ویال',
  'ampoule': 'آمپول',
  'ampoules': 'آمپول',
  'injection': 'آمپول',
  'infusion': 'انفیوژن',
  'in': 'در',
  'per': 'در هر',
  'ampule': 'آمپول',
  'ampules': 'آمپول',
  'box': 'جعبه',
  'boxes': 'جعبه',
  'blister': 'بلیستر',
  'blisters': 'بلیستر',
  'carton': 'کارتن',
  'cartons': 'کارتن',
  'case': 'جعبهٔ حمل',
  'cases': 'جعبهٔ حمل',
  'package': 'بسته',
  'packages': 'بسته',
  'container': 'ظرف',
  'containers': 'ظرف',
  'tube': 'تیوب',
  'tubes': 'تیوب',
  'tray': 'سینی',
  'trays': 'سینی',
  'bag': 'کیسه',
  'bags': 'کیسه',
  'cup': 'پیاله',
  'cups': 'پیاله',
  'pouch': 'پاکت',
  'pouches': 'پاکت',
  'can': 'قوطی',
  'cans': 'قوطی',
  'syringe': 'سرنج',
  'syringes': 'سرنج',
  'patch': 'چسب',
  'patches': 'چسب',
  'packet': 'پاکت',
  'packets': 'پاکت',
  'softgel': 'کپسول نرم',
  'softgels': 'کپسول نرم',
  'gummy': 'پاستیل',
  'gummies': 'پاستیل',
  'strip': 'نوار',
  'strips': 'نوار',
  'teaspoon': 'قاشق چای‌خوری',
  'teaspoons': 'قاشق چای‌خوری',
  'tbsp': 'قاشق غذاخوری',
  'gram': 'گرام',
  'grams': 'گرام',
  'mcg': 'میکروگرام',
  'iu': 'واحد بین‌المللی',
  'meq': 'میلی‌اکی‌والان',
  'plastic': 'پلاستیکی',
  'coated': 'روکش‌دار',
  'vegetarian': 'گیاهی',
  'veggie': 'گیاهی',
  'vegan': 'وگان',
  'organic': 'ارگانیک',
  'premium': 'ممتاز',
  'pellets': 'دانه‌ها',
  'lyophilized': 'خشک‌شده با انجماد',
  'for': 'برای',
  'solution': 'محلول',
  'gelatin': 'ژلاتین',
  'mg': 'میلی‌گرام',
  'g': 'گرام',
  'ml': 'میلی‌لیتر',
};

const _phrases = <String, String>{
  'chewable tablet': 'قرص جویدنی',
  'chewable tablets': 'قرص جویدنی',
  'w/v': 'وزن/حجم',
  'vegetable cap(s)': 'کپسول گیاهی',
  'vegetable caps': 'کپسول گیاهی',
  'vegetable cap': 'کپسول گیاهی',
  'administration cards': 'کارت مصرف دوا',
  'administration card': 'کارت مصرف دوا',
  'fluid ounce': 'اونس مایع',
  'fluid ounces': 'اونس مایع',
  'fl. oz.': 'اونس مایع',
  'fl oz': 'اونس مایع',
  'v-cap': 'کپسول گیاهی',
  'v-caps': 'کپسول گیاهی',
  'film coated': 'با روکش فلمی',
  'sugar coated': 'با روکش قندی',
  'gelatin coated': 'با روکش ژلاتینی',
  'delayed release': 'با رهایش تأخیری',
  'extended release': 'با رهایش طولانی',
  'single-dose': 'تک‌دوزی',
  'multi-dose': 'چنددوزی',
  'unit-dose': 'دوز واحد',
  'pharmacy bulk package': 'بستهٔ عمدهٔ دواخانه',
};
final _phrasePattern = RegExp(
  r'(?<![a-z])(?:' +
      (_phrases.keys.toList()..sort((a, b) => b.length.compareTo(a.length)))
          .map(RegExp.escape)
          .join('|') +
      r')(?![a-z])',
  caseSensitive: false,
);
final _asciiWords = RegExp(r'[A-Za-z]+');
final _parentheticalCount = RegExp(
  r'\b([a-z-]+)\((s|ies)\)',
  caseSensitive: false,
);

String dariMedicineMetadata(String raw) => raw
    .replaceAllMapped(_parentheticalCount, (m) {
      final word = m[1]!.toLowerCase();
      return _aliases[word] ?? _phrases[word] ?? m[0]!;
    })
    .replaceAllMapped(_phrasePattern, (m) => _phrases[m[0]!.toLowerCase()]!)
    .replaceAllMapped(RegExp(r'(\d)(?=[A-Za-z])'), (m) => '${m[1]} ')
    .replaceAllMapped(
      _asciiWords,
      (m) => _aliases[m[0]!.toLowerCase()] ?? m[0]!,
    )
    .replaceAllMapped(RegExp(r'[0-9]'), (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)]);

String dariMedicineStrength(Medicine medicine) {
  final original = medicine.strength.trim();
  final generic = medicine.genericName.trim();
  final localized = medicine.genericNameDari.trim();
  if (generic.isNotEmpty &&
      localized.isNotEmpty &&
      original.toLowerCase().startsWith(generic.toLowerCase())) {
    final suffix = original.substring(generic.length);
    if (suffix.isEmpty || RegExp(r'^[\s:,(]').hasMatch(suffix)) {
      return localized + dariMedicineMetadata(suffix);
    }
  }
  return dariMedicineMetadata(original);
}
