import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

/// Owner-scoped screen-lifetime data. Filters never use incomplete pages.
final orderHistoryProvider = FutureProvider.autoDispose<List<Order>>((
  ref,
) async {
  final auth = ref.watch(authProvider);
  final user = auth.isLoading
      ? await ref.read(authProvider.future)
      : auth.value;
  if (!ref.mounted) throw StateError('History request superseded');
  if (user == null) {
    throw const ApiException('Authentication required', statusCode: 401);
  }
  try {
    return await loadOrderHistory(
      ref.read(apiClientProvider),
      isCurrent: () =>
          ref.mounted && ref.read(authProvider).value?.id == user.id,
    );
  } on ApiException catch (error) {
    if (error.statusCode == 401 &&
        ref.mounted &&
        ref.read(authProvider).value?.id == user.id) {
      await ref.read(authProvider.notifier).sessionExpired();
    }
    rethrow;
  }
}, retry: (_, _) => null);

Future<List<Order>> loadOrderHistory(
  ApiClient api, {
  bool Function()? isCurrent,
}) async {
  final orders = <String, Order>{};
  final visited = <int>{};
  int page = 1;
  int? expected;
  while (true) {
    if (isCurrent?.call() == false) {
      throw StateError('History request superseded');
    }
    if (!visited.add(page)) throw const FormatException('Repeated orders page');
    final response = await api.get<Map<String, dynamic>>(
      '/orders/',
      query: page == 1 ? null : {'page': page},
    );
    if (isCurrent?.call() == false) {
      throw StateError('History request superseded');
    }
    final data = response.data!;
    final count = data['count'] as int;
    expected ??= count;
    if (expected != count) {
      throw const FormatException('History changed during pagination; refresh');
    }
    for (final row in data['results'] as List<dynamic>) {
      final order = Order.fromJson(row as Map<String, dynamic>);
      orders[order.id] = order;
    }
    final next = data['next'] as String?;
    if (next == null) break;
    // Extract the page number, never forward credentials to a next-link host.
    final uri = Uri.parse(next);
    if (!uri.path.endsWith('/orders/') ||
        uri.queryParameters.keys.any((key) => key != 'page')) {
      throw const FormatException('Unexpected orders pagination link');
    }
    final nextPage = int.tryParse(uri.queryParameters['page'] ?? '');
    if (nextPage == null || nextPage <= page) {
      throw const FormatException('Invalid orders page');
    }
    page = nextPage;
  }
  if (orders.length != expected) {
    throw const FormatException('Incomplete history; refresh');
  }
  return orders.values.toList()
    ..sort((a, b) => b.placedAt.compareTo(a.placedAt));
}
