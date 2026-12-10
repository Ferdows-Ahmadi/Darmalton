import 'package:flutter/material.dart';
import '../../core/models.dart';
import 'home_category_presentation.dart';
import 'search_results_screen.dart';

String _normalized(String value) => value
    .toLowerCase()
    .trim()
    .replaceAll('ي', 'ی')
    .replaceAll('ك', 'ک')
    .replaceAll('\u200c', ' ');
bool categoryMatches(Category category, String query) {
  final needle = _normalized(query);
  return [
    category.name,
    category.nameDari,
    category.slug,
    homeCategoryLabel(category),
  ].any((label) => _normalized(label).contains(needle));
}

class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context) =>
      const SearchResultsScreen(directory: true);
}
