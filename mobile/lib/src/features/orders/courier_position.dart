import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/providers.dart';
import '../../presentation/v2/tokens.dart';

class CourierPosition extends ConsumerWidget {
  const CourierPosition({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final owner = ref.watch(authProvider.select((s) => s.asData?.value?.id));
    if (owner == null) return const SizedBox.shrink();
    // A different customer or order must never inherit the previous reading.
    return _Position(key: ValueKey((owner, orderId)), orderId: orderId);
  }
}

class _Position extends ConsumerStatefulWidget {
  const _Position({required super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<_Position> createState() => _PositionState();
}

class _PositionState extends ConsumerState<_Position> {
  Timer? timer;
  Map<String, dynamic>? fix;
  bool failed = false, loading = false;

  static bool _valid(Object? value, double min, double max) {
    final n = double.tryParse(value?.toString() ?? '');
    return n != null && n.isFinite && n >= min && n <= max;
  }

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (loading) return;
    timer?.cancel();
    final user = ref.read(authProvider).asData?.value?.id;
    if (user == null) return;
    setState(() => loading = true);
    Map<String, dynamic>? next;
    var stop = false, unavailable = false;
    try {
      final result = await ref
          .read(apiClientProvider)
          .get<Map<String, dynamic>>('/tracking/${widget.orderId}/');
      final data = result.data;
      if (data == null || data['active'] is! bool) {
        throw const FormatException();
      }
      if (data['active'] == true) {
        if (data['recorded_at'] != null &&
            (DateTime.tryParse(data['recorded_at'].toString()) == null ||
                !_valid(data['latitude'], -90, 90) ||
                !_valid(data['longitude'], -180, 180) ||
                !_valid(data['accuracy'], 0, 100000))) {
          throw const FormatException();
        }
        next = data;
      }
    } on ApiException catch (err) {
      stop = [401, 403, 404].contains(err.statusCode);
      unavailable = !stop;
    } catch (_) {
      // Never leave a cached coordinate visible on an unauthorized or failed read.
      unavailable = true;
    }
    if (!mounted || ref.read(authProvider).asData?.value?.id != user) return;
    setState(() {
      fix = next;
      failed = unavailable;
      loading = false;
    });
    if (!stop) timer = Timer(const Duration(seconds: 12), refresh);
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = fix;
    final locale = Localizations.localeOf(context).languageCode;
    String tr(String fa, String ps, String en) => locale == 'ps'
        ? ps
        : locale == 'en'
        ? en
        : fa;
    if (failed) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                'موقعیت پیک فعلاً در دسترس نیست.',
                'د سپارونکي ځای اوس نه ښکاري.',
                'Courier location is temporarily unavailable.',
              ),
              style: V2.of(context).text(14, weight: FontWeight.w700),
            ),
            TextButton.icon(
              onPressed: loading ? null : refresh,
              icon: loading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(tr('تلاش دوباره', 'بیا هڅه', 'Try again')),
            ),
          ],
        ),
      );
    }
    if (data == null) return const SizedBox.shrink();
    final time = DateTime.tryParse(
      data['recorded_at']?.toString() ?? '',
    )?.toLocal();
    final coordinates = '${data['latitude']},${data['longitude']}';
    final link = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': coordinates,
    });
    return Container(
      padding: const EdgeInsets.all(14),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: V2.of(context).surface,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            time == null
                ? tr(
                    'در انتظار موقعیت پیک',
                    'د ځای تازه معلوماتو ته انتظار',
                    'Waiting for a location update',
                  )
                : data['stale'] != false
                ? tr(
                    'آخرین موقعیت گزارش‌شده',
                    'وروستی راپور شوی ځای',
                    'Last reported location',
                  )
                : tr('موقعیت پیک', 'د لېږدوونکي ځای', 'Courier location'),
            style: V2.of(context).text(14, weight: FontWeight.w700),
          ),
          if (time != null) ...[
            Text(
              '${MaterialLocalizations.of(context).formatShortDate(time)} · ${TimeOfDay.fromDateTime(time).format(context)}',
            ),
            Text(
              '$coordinates  ±${data['accuracy']} m',
              textDirection: TextDirection.ltr,
              style: V2.of(context).text(12),
            ),
            TextButton(
              onPressed: () async {
                try {
                  if (await launchUrl(
                    link,
                    mode: LaunchMode.externalApplication,
                  )) {
                    return;
                  }
                } catch (_) {
                  // Coordinates are also readable in the order without a map app.
                }
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        tr(
                          'نقشه باز نشد',
                          'نقشه خلاصه نه شوه',
                          'Could not open the map',
                        ),
                      ),
                    ),
                  );
                }
              },
              child: Text(
                tr(
                  'مشاهده در نقشه گوگل',
                  'په ګوګل نقشه کې وګورئ',
                  'Open in Google Maps',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
