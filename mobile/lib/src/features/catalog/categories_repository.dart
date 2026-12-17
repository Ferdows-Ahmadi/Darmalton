import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/app_settings.dart';
import '../../core/providers.dart';

/// Complete public taxonomy, retained in memory. Typing never fetches again.
final v2CategoriesProvider = FutureProvider<List<Category>>((ref) async {
  // The common stream emits the encrypted snapshot and then the live taxonomy.
  final value = ref.watch(categoriesProvider);
  if (value.hasError) {
    final cache = ref.read(localCacheProvider);
    final saved = await cache.readCategories();
    if (saved.isNotEmpty &&
        (value.error is ApiException &&
            (value.error! as ApiException).statusCode == null)) {
      return saved;
    }
    throw value.error!;
  }
  return value.value ?? await ref.watch(categoriesProvider.future);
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
