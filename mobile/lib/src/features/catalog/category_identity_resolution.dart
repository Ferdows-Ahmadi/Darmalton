import '../../core/models.dart';
import '../../core/strings.dart';

/// Routes may carry a category's stable ID or its slug; both identify the same
/// record. Display resolution never changes that record or its membership.
Category? resolveCategoryIdentity(
  Iterable<Category> categories,
  String identity,
) {
  final value = identity.trim();
  if (value.isEmpty) return null;
  final uuid = _uuidKey(value);
  for (final category in categories) {
    if (category.id == value ||
        (uuid != null && _uuidKey(category.id) == uuid)) {
      return category;
    }
  }
  for (final category in categories) {
    if (category.slug == value) return category;
  }
  return null;
}

String? _uuidKey(String value) {
  final compact = value.replaceAll('-', '');
  return RegExp(r'^[a-fA-F0-9]{32}$').hasMatch(compact)
      ? compact.toLowerCase()
      : null;
}

/// Unknown or not-yet-loaded IDs are never customer-facing category names.
String unresolvedCategoryLabel(String languageCode, {bool loading = false}) =>
    loading
    ? DariStrings.tForLanguage(
        languageCode,
        'در حال بارگذاری دسته‌بندی…',
        'Loading category…',
      )
    : DariStrings.tForLanguage(
        languageCode,
        'دسته‌بندی در دسترس نیست',
        'Category unavailable',
      );
