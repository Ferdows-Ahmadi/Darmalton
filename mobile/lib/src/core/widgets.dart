import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'app_settings.dart';
import 'design_system.dart';
import 'customer_navigation.dart';
export 'customer_navigation.dart';
import 'localized_text.dart';
import 'models.dart';
import 'providers.dart';
import 'strings.dart';
import '../presentation/v2/navigation.dart';
import '../features/home/home_feed.dart';

class AsyncMessage extends StatelessWidget {
  const AsyncMessage({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(DarmaltonSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              color: DarmaltonColors.mint,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Icon(
                Icons.cloud_off_outlined,
                size: 42,
                color: DarmaltonColors.teal,
              ),
            ),
          ),
          const SizedBox(height: DarmaltonSpace.md),
          const Text(
            'ارتباط با درملتون برقرار نشد',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          const SizedBox(height: DarmaltonSpace.xs),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: DarmaltonSpace.md),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(DariStrings.retry),
          ),
        ],
      ),
    ),
  );
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(
    this.title,
    this.message, {
    this.icon = Icons.medication_outlined,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String title;
  final String message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(DarmaltonSpace.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 86,
            height: 86,
            decoration: const BoxDecoration(
              color: DarmaltonColors.mint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: DarmaltonColors.teal),
          ),
          const SizedBox(height: DarmaltonSpace.md),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: DarmaltonSpace.xs),
          Text(message, textAlign: TextAlign.center),
          if (actionLabel != null) ...[
            const SizedBox(height: DarmaltonSpace.md),
            FilledButton(onPressed: onAction, child: Text(actionLabel!)),
          ],
        ],
      ),
    ),
  );
}

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({
    required this.child,
    required this.destination,
    this.fallbackPath,
    this.onOfflineRetry,
    this.hasUsableContent = true,
    super.key,
  });

  final Widget child;
  final CustomerDestination destination;
  final String? fallbackPath;
  final VoidCallback? onOfflineRetry;
  final bool hasUsableContent;

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  DateTime? _lastBackPress;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _offlineNotice;

  @override
  void didUpdateWidget(covariant MainScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.hasUsableContent && _offlineNotice != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _offlineNotice?.close();
        _offlineNotice = null;
      });
    }
  }

  bool _noticeQueued = false;

  void _queueOfflineNotice() {
    if (_noticeQueued) return;
    _noticeQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _noticeQueued = false;
      if (!mounted ||
          !widget.hasUsableContent ||
          ModalRoute.of(context)?.isCurrent == false ||
          !ref.read(offlineBannerVisibleProvider) ||
          !ref.read(offlineProvider)) {
        return;
      }
      // Consume the notification, not offline state: cached cards remain safe.
      ref.read(offlineBannerVisibleProvider.notifier).dismiss();
      _offlineNotice = ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFFF7F8F9),
          closeIconColor: const Color(0xFF536273),
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 8),
          persist: false,
          showCloseIcon: true,
          actionOverflowThreshold: .45,
          content: Row(
            children: [
              const Icon(
                Icons.wifi_off_outlined,
                size: 20,
                color: Color(0xFF536273),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  DariStrings.t(
                    'اتصال اینترنت قطع است. قیمت و موجودی زنده در دسترس نیست.',
                    'You’re offline. Live price and stock are unavailable.',
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: Color(0xFF243446),
                  ),
                ),
              ),
            ],
          ),
          action: SnackBarAction(
            label: DariStrings.t('تلاش دوباره', 'Retry'),
            textColor: const Color(0xFF006E78),
            onPressed: _retryConnection,
          ),
        ),
      );
    });
  }

  Future<void> _retryConnection() async {
    await ref.read(apiEndpointManagerProvider).retryAndDiscover();
    if (!mounted) return;
    if (widget.onOfflineRetry != null) {
      widget.onOfflineRetry!();
      return;
    }
    ref.invalidate(categoriesProvider);
    ref.invalidate(promotionalBannersProvider);
    ref.invalidate(manufacturersProvider);
    ref.invalidate(healthArticlesProvider);
    ref.invalidate(
      medicinesProvider(const CatalogueQuery(category: 'dietary-supplement')),
    );
    ref.invalidate(
      medicinesProvider(const CatalogueQuery(prescriptionRequired: false)),
    );
    await ref.read(homeFeedProvider.notifier).refresh();
    if (!mounted) return;
    ref.invalidate(medicinesProvider(const CatalogueQuery()));
  }

  void _handleBack(bool didPop, Object? result) {
    if (didPop) return;
    if (context.canPop()) {
      context.pop();
      return;
    }
    if (widget.fallbackPath != null) {
      context.go(widget.fallbackPath!);
      return;
    }
    if (widget.destination != CustomerDestination.home) {
      context.go('/catalogue');
      return;
    }
    final now = DateTime.now();
    if (_lastBackPress != null &&
        now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPress = now;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('برای خروج، دکمه برگشت را دوباره فشار دهید.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final languageCode =
        ref.watch(appSettingsProvider).value?.languageCode ?? 'fa';
    ref.listen(offlineBannerVisibleProvider, (_, visible) {
      if (visible) _queueOfflineNotice();
    });
    if (ref.read(offlineBannerVisibleProvider)) _queueOfflineNotice();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBack,
      child: Scaffold(
        body: widget.child,
        bottomNavigationBar: V2Navigation(
          destination: widget.destination,
          languageCode: languageCode,
          cartCount:
              ref
                  .watch(cartProvider)
                  .value
                  ?.items
                  .fold<int>(0, (total, item) => total + item.quantity) ??
              0,
        ),
      ),
    );
  }
}

class FallbackBackScope extends StatelessWidget {
  const FallbackBackScope({
    required this.fallbackPath,
    required this.child,
    super.key,
  });

  final String fallbackPath;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) context.go(fallbackPath);
    },
    child: child,
  );
}

class DarmaltonWordmark extends StatelessWidget {
  const DarmaltonWordmark({this.height = 34, super.key});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/darmalton-wordmark.png',
    height: height,
    fit: BoxFit.contain,
    filterQuality: FilterQuality.high,
    semanticLabel: DariStrings.appName,
  );
}

class GoogleAuthButton extends StatelessWidget {
  const GoogleAuthButton({
    required this.label,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    super.key,
  });

  final String label;
  final VoidCallback onPressed;
  final bool enabled;
  final bool loading;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 52,
    child: OutlinedButton(
      key: const Key('google-auth-button'),
      onPressed: enabled && !loading ? onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF1F1F1F),
        backgroundColor: Colors.white,
        disabledForegroundColor: DarmaltonColors.muted,
        side: const BorderSide(color: Color(0xFF747775)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(
          fontFamily: 'Vazirmatn',
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
      ),
      child: loading
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  'assets/branding/google-g.png',
                  width: 20,
                  height: 20,
                  semanticLabel: 'Google',
                ),
                const SizedBox(width: 12),
                Text(label),
              ],
            ),
    ),
  );
}

class MedicineImage extends StatelessWidget {
  const MedicineImage({
    required this.medicine,
    this.fit = BoxFit.contain,
    this.backgroundColor = DarmaltonColors.mint,
    this.compactFallback = false,
    this.padding = const EdgeInsets.all(12),
    super.key,
  });

  final Medicine medicine;
  final BoxFit fit;
  final Color backgroundColor;
  final bool compactFallback;
  final EdgeInsetsGeometry padding;

  bool get _usesFallback {
    if (medicine.imageUrl.isEmpty) return true;
    final uri = Uri.tryParse(medicine.imageUrl);
    return uri?.path.endsWith('/static/medicine-fallback.svg') ?? false;
  }

  Widget _fallback() => compactFallback
      ? Semantics(
          image: true,
          label: DariStrings.t('تصویر عمومی دوا', 'Generic medicine image'),
          child: const Icon(
            Icons.medication_outlined,
            size: 48,
            color: DarmaltonColors.teal,
          ),
        )
      : const _MedicineFallback();

  Widget _buildImage(bool cacheThumbnails) => Container(
    color: backgroundColor,
    padding: padding,
    alignment: Alignment.center,
    child: _usesFallback
        ? _fallback()
        : cacheThumbnails
        ? CachedNetworkImage(
            imageUrl: medicine.imageUrl,
            width: double.infinity,
            height: double.infinity,
            fit: fit,
            fadeInDuration: Duration.zero,
            memCacheWidth: 800,
            maxWidthDiskCache: 1600,
            placeholder: (_, _) => const SkeletonBox(),
            errorWidget: (_, _, _) => _fallback(),
          )
        : Image.network(
            medicine.imageUrl,
            width: double.infinity,
            height: double.infinity,
            fit: fit,
            cacheWidth: 800,
            loadingBuilder: (context, child, progress) =>
                progress == null ? child : const SkeletonBox(),
            errorBuilder: (_, _, _) => _fallback(),
          ),
  );

  @override
  Widget build(BuildContext context) {
    try {
      ProviderScope.containerOf(context, listen: false);
    } on StateError {
      return _buildImage(true);
    }
    return Consumer(
      builder: (context, ref, _) => _buildImage(
        ref.watch(appSettingsProvider).value?.cacheThumbnails ?? true,
      ),
    );
  }
}

class _MedicineFallback extends StatelessWidget {
  const _MedicineFallback();

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: DariStrings.t('تصویر عمومی دوا', 'Generic medicine image'),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: DarmaltonColors.line),
            boxShadow: const [
              BoxShadow(
                color: Color(0x12008F8A),
                blurRadius: 18,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: const Stack(
            alignment: Alignment.center,
            children: [
              Icon(
                Icons.medication_liquid_outlined,
                size: 48,
                color: DarmaltonColors.teal,
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: Icon(
                  Icons.medication_rounded,
                  size: 26,
                  color: Color(0xFF53C9C4),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Text(
          DariStrings.t('دوای درملتون', 'Darmalton medicine'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: DarmaltonColors.teal,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class CompactMedicineCard extends StatelessWidget {
  const CompactMedicineCard({
    required this.medicine,
    required this.onAdd,
    this.width = 188,
    super.key,
  });

  final Medicine medicine;
  final VoidCallback? onAdd;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: DarmaltonCard(
      padding: EdgeInsets.zero,
      onTap: () => context.push('/medicines/${medicine.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(DarmaltonRadius.medium),
                    ),
                    child: MedicineImage(medicine: medicine),
                  ),
                ),
                if (medicine.prescriptionRequired)
                  PositionedDirectional(
                    top: 9,
                    start: 9,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: DarmaltonColors.mintStrong),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.receipt_long_outlined,
                            size: 15,
                            color: DarmaltonColors.tealDark,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            DariStrings.t('نسخه‌ای', 'Rx'),
                            style: const TextStyle(
                              color: DarmaltonColors.tealDark,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  medicine.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                LtrText(
                  [
                    medicine.genericName,
                    medicine.strength,
                  ].where((value) => value.isNotEmpty).join(' · '),
                  maxLines: 1,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (medicine.manufacturer.isNotEmpty &&
                    medicine.manufacturer != 'Not listed') ...[
                  const SizedBox(height: 2),
                  LtrText(
                    medicine.manufacturer,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: DarmaltonColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        medicine.price == null
                            ? DariStrings.unavailable
                            : '${medicine.price} ${DariStrings.afn}',
                        maxLines: 1,
                        style: TextStyle(
                          color: medicine.inStock
                              ? DarmaltonColors.teal
                              : DarmaltonColors.danger,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      tooltip: medicine.prescriptionRequired
                          ? DariStrings.t(
                              'ارسال نسخه برای بررسی',
                              'Submit prescription for review',
                            )
                          : DariStrings.addToCart,
                      onPressed: medicine.inStock ? onAdd : null,
                      icon: Icon(
                        medicine.prescriptionRequired
                            ? Icons.receipt_long_outlined
                            : Icons.add_shopping_cart_rounded,
                        size: 20,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

IconData categoryIcon(String slug) {
  if (slug.contains('vitamin')) return Icons.health_and_safety_outlined;
  if (slug.contains('skin')) return Icons.spa_outlined;
  if (slug.contains('digestive')) return Icons.water_drop_outlined;
  if (slug.contains('respiratory')) return Icons.air_rounded;
  if (slug.contains('heart')) return Icons.favorite_outline;
  if (slug.contains('diabetes')) return Icons.bloodtype_outlined;
  if (slug.contains('allergy')) return Icons.coronavirus_outlined;
  if (slug.contains('antibiotic')) return Icons.medication_liquid_outlined;
  return Icons.medication_outlined;
}

class CategoryTile extends StatelessWidget {
  const CategoryTile({
    required this.category,
    required this.onTap,
    this.compact = false,
    super.key,
  });

  final Category category;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => DarmaltonCard(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 12 : 16,
      vertical: compact ? 12 : 20,
    ),
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: compact ? 48 : 62,
          height: compact ? 48 : 62,
          padding: EdgeInsets.all(category.imageUrl.isEmpty ? 0 : 6),
          decoration: BoxDecoration(
            color: DarmaltonColors.mint,
            borderRadius: BorderRadius.circular(compact ? 15 : 18),
          ),
          child: category.imageUrl.isEmpty
              ? Icon(
                  categoryIcon(category.slug),
                  color: DarmaltonColors.teal,
                  size: compact ? 26 : 32,
                )
              : ClipRRect(
                  borderRadius: BorderRadius.circular(compact ? 10 : 12),
                  child: CachedNetworkImage(
                    imageUrl: category.imageUrl,
                    width: double.infinity,
                    height: double.infinity,
                    fit: BoxFit.contain,
                    fadeInDuration: Duration.zero,
                    placeholder: (_, _) => const SkeletonBox(),
                    errorWidget: (_, _, _) => Icon(
                      categoryIcon(category.slug),
                      color: DarmaltonColors.teal,
                      size: compact ? 26 : 32,
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 10),
        Text(
          category.displayName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class SkeletonBox extends StatefulWidget {
  const SkeletonBox({this.height = 120, this.width, super.key});

  final double height;
  final double? width;

  @override
  State<SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<SkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (_, _) => Container(
      height: widget.height,
      width: widget.width,
      decoration: BoxDecoration(
        color: Color.lerp(
          const Color(0xFFF1F4F6),
          DarmaltonColors.mint,
          _controller.value,
        ),
        borderRadius: BorderRadius.circular(DarmaltonRadius.medium),
      ),
    ),
  );
}
