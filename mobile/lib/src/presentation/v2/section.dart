import 'package:flutter/material.dart';
import '../../core/strings.dart';
import 'tokens.dart';
import '../../core/models.dart';
import 'product_card.dart';

class V2SectionHeading extends StatelessWidget {
  const V2SectionHeading(this.title, {this.onAll, super.key});
  final String title;
  final VoidCallback? onAll;
  @override
  Widget build(BuildContext context) => Padding(
    padding: V2.gutter,
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: V2.text(18, weight: FontWeight.w700, color: V2.ink),
          ),
        ),
        if (onAll != null)
          TextButton(
            onPressed: onAll,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(DariStrings.seeAll, style: V2.text(12, color: V2.action)),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_ios, size: 12),
              ],
            ),
          ),
      ],
    ),
  );
}

class V2Message extends StatelessWidget {
  const V2Message({this.empty = false, this.onRetry, super.key});
  final bool empty;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      children: [
        Icon(
          empty ? Icons.inventory_2_outlined : Icons.cloud_off_outlined,
          color: V2.muted,
          size: 28,
        ),
        const SizedBox(height: 8),
        Text(
          empty
              ? DariStrings.t(
                  'هنوز محصولی برای نمایش نیست.',
                  'No products to show yet.',
                )
              : DariStrings.t(
                  'دریافت معلومات ممکن نشد. دوباره تلاش کنید.',
                  'We could not load this content. Please try again.',
                ),
          style: V2.text(14),
          textAlign: TextAlign.center,
        ),
        if (onRetry != null)
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: Text(DariStrings.retry),
          ),
      ],
    ),
  );
}

class V2ProductSkeleton extends StatelessWidget {
  const V2ProductSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: DariStrings.t('در حال دریافت محصولات', 'Loading products'),
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = (constraints.maxWidth - 42) / 2;
          final sample = Medicine.fromJson({
            'id': 'skeleton',
            'brand_name': 'Product\nname',
            'strength': '500mg',
            'pack_size': '20 tablets',
            'price': '100.00',
            'available_quantity': 1,
          });
          return SizedBox(
            height: v2ProductHeight(context, width, [sample]),
            child: ListView.separated(
              physics: const NeverScrollableScrollPhysics(),
              scrollDirection: Axis.horizontal,
              padding: V2.gutter,
              itemCount: 2,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, _) => Container(
                width: width,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: V2.cardRadius,
                  border: Border.all(color: V2.line),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const AspectRatio(
                      aspectRatio: 1.5,
                      child: _SkeletonBlock(),
                    ),
                    const SizedBox(height: 8),
                    const _SkeletonBlock(height: 14),
                    const SizedBox(height: 5),
                    const FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: .7,
                      child: _SkeletonBlock(height: 12),
                    ),
                    const SizedBox(height: 5),
                    const FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: .6,
                      child: _SkeletonBlock(height: 10),
                    ),
                    const SizedBox(height: 6),
                    const Row(
                      children: [
                        Expanded(child: _SkeletonBlock(height: 16)),
                        SizedBox(width: 20),
                        SizedBox(width: 30, child: _SkeletonBlock(height: 30)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const FractionallySizedBox(
                      alignment: AlignmentDirectional.centerStart,
                      widthFactor: .55,
                      child: _SkeletonBlock(height: 10),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({this.height});
  final double? height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: V2.surface,
      borderRadius: BorderRadius.circular(6),
    ),
  );
}
