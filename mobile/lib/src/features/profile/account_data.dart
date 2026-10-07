import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../../core/models.dart';
import '../notifications/notification_data.dart';

// Every bell and the Account row share the same server unread count.
final accountUnreadCountProvider = unreadCountProvider;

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
