import 'product_photos.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as material show Text;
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
import 'pricing_session.dart';
import 'strings.dart';
import '../presentation/v2/navigation.dart';
import '../presentation/v2/tokens.dart';
import '../presentation/v2/dosage_form_art.dart';
export '../presentation/v2/dosage_form_art.dart' show PackFormIllustration;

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
          DecoratedBox(
            decoration: BoxDecoration(
              color: V2.of(context).ice,
              shape: BoxShape.circle,
            ),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Icon(
                Icons.cloud_off_outlined,
                size: 42,
                color: V2.of(context).action,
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
            decoration: BoxDecoration(
              color: V2.of(context).ice,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: V2.of(context).action),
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
    this.showBottomNavigation = true,
    this.animateCartBadge = false,
    this.stitchHomeNavigation = false,
    super.key,
  });

  final Widget child;
  final CustomerDestination destination;
  final String? fallbackPath;
  final VoidCallback? onOfflineRetry;
  final bool hasUsableContent;
  final bool showBottomNavigation;
  final bool animateCartBadge;
  final bool stitchHomeNavigation;

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold> {
  DateTime? _lastBackPress;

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
    ref.watch(pricingRefreshProvider);
    final languageCode =
        ref.watch(appSettingsProvider).value?.languageCode ?? 'fa';
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handleBack,
      child: Scaffold(
        body: widget.child,
        bottomNavigationBar: widget.showBottomNavigation
            ? V2Navigation(
                destination: widget.destination,
                stitchHome: widget.stitchHomeNavigation,
                languageCode: languageCode,
                animateCartBadge: widget.animateCartBadge,
                cartCount: widget.animateCartBadge
                    ? ref.watch(
                        cartProvider.select(
                          (cart) => cart.value?.items.length ?? 0,
                        ),
                      )
                    : 0,
              )
            : null,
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
    'assets/stitch/wordmark.webp',
    color: V2.of(context).dark ? V2.of(context).ink : null,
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
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48),
    child: OutlinedButton(
      key: const Key('google-auth-button'),
      onPressed: enabled && !loading ? onPressed : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: V2.of(context).ink,
        backgroundColor: V2.of(context).panel,
        disabledForegroundColor: V2.of(context).muted,
        side: BorderSide(color: V2.of(context).line),
        shape: const RoundedRectangleBorder(borderRadius: V2.cardRadius),
        textStyle: V2.text(
          13,
          weight: FontWeight.w600,
          color: V2.of(context).ink,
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
                  width: 16,
                  height: 16,
                  semanticLabel: 'Google',
                ),
                const SizedBox(width: 10),
                // AuthCopy has already selected the customer's language.
                Flexible(
                  child: material.Text(label, textAlign: TextAlign.center),
                ),
              ],
            ),
    ),
  );
}

class MedicineImage extends StatelessWidget {
  const MedicineImage({
    required this.medicine,
    this.fit = BoxFit.contain,
    this.backgroundColor,
    this.compactFallback = false,
    this.padding = const EdgeInsets.all(12),
    super.key,
  });

  final Medicine medicine;
  final BoxFit fit;
  final Color? backgroundColor;
  final bool compactFallback;
  final EdgeInsetsGeometry padding;

  bool get _usesFallback {
    if (medicine.retailImage.isEmpty) return true;
    final uri = Uri.tryParse(medicine.retailImage);
    return uri?.path.endsWith('/static/medicine-fallback.svg') ?? false;
  }

  Widget _fallback() => compactFallback
      ? Semantics(
          image: true,
          label: DariStrings.t('تصویر عمومی دوا', 'Generic medicine image'),
          child: PackFormIllustration(form: medicine.dosageForm),
        )
      : _MedicineFallback(medicine.dosageForm);

  Widget _buildImage(BuildContext context, bool cacheThumbnails, int pixels) =>
      Container(
        color: backgroundColor ?? V2.of(context).ice,
        padding: padding,
        alignment: Alignment.center,
        child: _usesFallback
            ? _fallback()
            : cacheThumbnails
            ? CachedNetworkImage(
                imageUrl: medicine.retailImage,
                cacheManager: ProductPhotos.shared,
                width: double.infinity,
                height: double.infinity,
                fit: fit,
                fadeInDuration: Duration.zero,
                memCacheWidth: pixels,
                maxWidthDiskCache: 1600,
                placeholder: (_, _) => const SkeletonBox(),
                errorWidget: (_, _, _) => _fallback(),
              )
            : Image.network(
                medicine.retailImage,
                width: double.infinity,
                height: double.infinity,
                fit: fit,
                cacheWidth: pixels,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : const SkeletonBox(),
                errorBuilder: (_, _, _) => _fallback(),
              ),
      );

  @override
  Widget build(BuildContext context) {
    // A missing photo is known before layout and needs no image/cache subscription.
    if (_usesFallback) return _buildImage(context, false, 0);
    return LayoutBuilder(
      builder: (context, box) {
        final physicalWidth =
            box.maxWidth * MediaQuery.devicePixelRatioOf(context);
        // Bucket nearby tile sizes together so carousels and grids reuse decoded images.
        final pixels = !physicalWidth.isFinite
            ? 800
            : ((physicalWidth / 64).ceil() * 64).clamp(64, 800);
        try {
          ProviderScope.containerOf(context, listen: false);
        } on StateError {
          return _buildImage(context, true, pixels);
        }
        return Consumer(
          builder: (context, ref, _) => _buildImage(
            context,
            ref.watch(
              appSettingsProvider.select(
                (settings) => settings.value?.cacheThumbnails ?? true,
              ),
            ),
            pixels,
          ),
        );
      },
    );
  }
}

class _MedicineFallback extends StatelessWidget {
  const _MedicineFallback(this.form);
  final String form;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: DariStrings.t('تصویر عمومی دوا', 'Generic medicine image'),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox.square(
        dimension: 120,
        child: PackFormIllustration(form: form),
      ),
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
                        color: V2.of(context).panel.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: V2.of(context).tint),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.receipt_long_outlined,
                            size: 15,
                            color: V2.of(context).deepTintInk,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            DariStrings.t('نسخه‌ای', 'Rx'),
                            style: TextStyle(
                              color: V2.of(context).deepTintInk,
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
                      color: V2.of(context).muted,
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
                              ? V2.of(context).action
                              : V2.of(context).danger,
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
            color: V2.of(context).ice,
            borderRadius: BorderRadius.circular(compact ? 15 : 18),
          ),
          child: category.imageUrl.isEmpty
              ? Icon(
                  categoryIcon(category.slug),
                  color: V2.of(context).action,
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
                      color: V2.of(context).action,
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
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = V2.of(context);
    if (MediaQuery.disableAnimationsOf(context)) return _surface(palette.ice);
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, _) => _surface(
        Color.lerp(palette.ice, palette.surface, _controller.value)!,
      ),
    );
  }

  Widget _surface(Color color) => Container(
    height: widget.height,
    width: widget.width,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(DarmaltonRadius.medium),
    ),
  );
}
