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

/// Only advertise dispensing-specific departments with actual matching families.
/// Each public probe returns one representative; do not fetch complete inventories.
final directoryDispensingAvailability = FutureProvider.family<bool, bool>((
  ref,
  prescription,
) async {
  final page = await ref
      .read(apiClientProvider)
      .get<Map<String, dynamic>>(
        '/medicines/',
        skipAuthorization: true,
        query: {
          'family_listing': true,
          'include_variants': false,
          'page_size': 1,
          'shopper_category': 'medicines',
          'prescription_required': prescription,
        },
      );
  return ((page.data?['count'] as num?) ?? 0) > 0;
}, retry: (_, _) => null);
