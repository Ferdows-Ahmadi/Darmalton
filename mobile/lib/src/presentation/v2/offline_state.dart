import 'package:flutter/material.dart';
import '../../core/strings.dart';
import 'tokens.dart';

/// Replaces route content when authoritative live catalogue data is unavailable.
class V2OfflineState extends StatelessWidget {
  const V2OfflineState({required this.onRetry, super.key});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: V2.of(context).surface,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.cloud_off_outlined,
              size: 34,
              color: V2.of(context).muted,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            DariStrings.t('شما به اینترنت وصل نیستید', 'You’re not connected'),
            textAlign: TextAlign.center,
            style: V2.text(
              19,
              weight: FontWeight.w700,
              color: V2.of(context).ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            DariStrings.t(
              'برای جستجو و دیدن قیمت و موجودی زنده دوباره وصل شوید.',
              'Reconnect to search and view live prices and availability.',
            ),
            textAlign: TextAlign.center,
            style: V2.of(context).text(13),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(DariStrings.t('تلاش دوباره', 'Retry')),
          ),
        ],
      ),
    ),
  );
}
