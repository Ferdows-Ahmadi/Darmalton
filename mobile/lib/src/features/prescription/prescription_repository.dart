import '../../core/api_client.dart';
import '../../core/models.dart';

abstract interface class PrescriptionRepositoryBase {
  Future<Prescription> upload({
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    void Function(int sent, int total)? onProgress,
  });

  Future<void> cancel(String id);

  Future<void> respond(String id, String message);
}

class PrescriptionRepository implements PrescriptionRepositoryBase {
  const PrescriptionRepository(this._api);
  final ApiClient _api;

  @override
  Future<Prescription> upload({
    required String filePath,
    required String filename,
    required Map<String, String> fields,
    void Function(int sent, int total)? onProgress,
  }) async {
    final response = await _api.postFile<Map<String, dynamic>>(
      '/prescriptions/',
      filePath: filePath,
      filename: filename,
      fields: fields,
      onSendProgress: onProgress,
    );
    return Prescription.fromJson(response.data!);
  }

  @override
  Future<void> cancel(String id) async {
    await _api.post('/prescriptions/$id/cancel/', data: const {});
  }

  @override
  Future<void> respond(String id, String message) async {
    await _api.post('/prescriptions/$id/respond/', data: {'response': message});
  }
}
