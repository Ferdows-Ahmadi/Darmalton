import '../../core/api_client.dart';
import '../../core/models.dart';

/// Read saved packs in their local order, omitting withdrawn catalogue rows.
Future<List<Medicine>> fetchExactMedicines(
  ApiClient api,
  Iterable<String> ids,
) async {
  final ordered = ids.toSet().toList();
  final matches = <String, Medicine>{};
  const batchSize = 60;
  for (var start = 0; start < ordered.length; start += batchSize) {
    final batch = ordered.skip(start).take(batchSize).toSet();
    final response = await api.get<Map<String, dynamic>>(
      '/medicines/',
      skipAuthorization: true,
      query: {
        'ids': batch.join(','),
        'page_size': batchSize,
        'include_variants': false,
      },
    );
    for (final row in response.data!['results'] as List) {
      final medicine = Medicine.fromJson(Map<String, dynamic>.from(row as Map));
      if (batch.contains(medicine.id)) matches[medicine.id] = medicine;
    }
  }
  return [for (final id in ordered) ?matches[id]];
}
