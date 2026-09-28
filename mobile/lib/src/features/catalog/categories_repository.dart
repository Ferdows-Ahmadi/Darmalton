import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

/// Complete public taxonomy, retained in memory. Typing never fetches again.
final v2CategoriesProvider = FutureProvider<List<Category>>((ref) async {
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<List<dynamic>>('/categories/', skipAuthorization: true);
    final items = response.data!
        .map(
          (item) => Category.fromJson(Map<String, dynamic>.from(item as Map)),
        )
        .toList();
    if (ref.mounted) ref.read(offlineProvider.notifier).markOnline();
    return items;
  } on ApiException catch (error) {
    if (ref.mounted && error.statusCode == null) {
      ref.read(offlineProvider.notifier).markOffline();
    }
    rethrow;
  }
}, retry: (_, _) => null);
