import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

// A filtered pagination count is authoritative even with more than 12 unread
// notifications. Account's bell and row consume this same owner-scoped value.
final accountUnreadCountProvider = FutureProvider.autoDispose<int>((ref) async {
  final auth = ref.watch(authProvider);
  final user = auth.isLoading || auth.hasError ? null : auth.value;
  if (!ref.mounted) throw StateError('Account request superseded');
  if (user == null) return 0;
  try {
    final response = await ref
        .read(apiClientProvider)
        .get<Map<String, dynamic>>(
          '/notifications/',
          query: {'unread': 'true'},
        );
    if (!ref.mounted || ref.read(authProvider).value?.id != user.id) {
      throw StateError('Account request superseded');
    }
    final count = response.data?['count'];
    if (count is! int || count < 0) {
      throw const FormatException('Invalid unread count');
    }
    return count;
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        ref.mounted &&
        ref.read(authProvider).value?.id == user.id) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
}, retry: (_, _) => null);

final accountVersionProvider = FutureProvider.autoDispose<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
}, retry: (_, _) => null);

String accountName(User user) => '${user.firstName} ${user.lastName}'.trim();
String accountInitials(User user) {
  final parts = accountName(
    user,
  ).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '';
  String initial(String word) =>
      String.fromCharCode(word.runes.first).toUpperCase();
  return initial(parts.first) + (parts.length > 1 ? initial(parts.last) : '');
}
