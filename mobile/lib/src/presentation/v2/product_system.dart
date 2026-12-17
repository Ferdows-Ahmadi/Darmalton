import 'package:flutter/material.dart';
import 'stitch_symbols.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MedicineImage;
import 'tokens.dart';
import 'motion.dart';

class V2ProductImage extends StatelessWidget {
  const V2ProductImage({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: V2.cardRadius,
    child: MedicineImage(
      medicine: medicine,
      backgroundColor: V2.of(context).ice,
      compactFallback: true,
      padding: const EdgeInsets.all(3),
    ),
  );
}

class V2PrescriptionBadge extends StatelessWidget {
  const V2PrescriptionBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    decoration: BoxDecoration(
      color: V2.of(context).adapt(const Color(0xfff1f2f3), V2.of(context).tint),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              Icons.description_outlined,
              size: 13,
              color: V2.of(context).deepTintInk,
            ),
          ),
          TextSpan(
            text: ' ${DariStrings.t('نیاز به نسخه', 'Prescription required')}',
          ),
        ],
      ),
      style: V2.text(
        11,
        color: V2
            .of(context)
            .adapt(const Color(0xff424b50), V2.of(context).deepTintInk),
        height: 1.3,
      ),
    ),
  );
}

class V2FavoriteButton extends ConsumerWidget {
  const V2FavoriteButton({
    required this.medicine,
    this.stitchHome = false,
    super.key,
  });
  final bool stitchHome;
  final Medicine medicine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (ready, active) = ref.watch(
      favoritesProvider.select(
        (saved) =>
            (saved.hasValue, saved.value?.contains(medicine.id) ?? false),
      ),
    );
    return IconButton(
      key: ValueKey('favorite-${medicine.id}'),
      tooltip: DariStrings.t(
        active ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
        active ? 'Remove from favorites' : 'Add to favorites',
      ),
      onPressed: ready
          ? () async {
              try {
                await ref.read(favoritesProvider.notifier).toggleSku(medicine);
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        DariStrings.t(
                          'ذخیره نشد. دوباره تلاش کنید.',
                          'Could not save. Please retry.',
                        ),
                      ),
                    ),
                  );
                }
              }
            }
          : null,
      icon: AnimatedSwitcher(
        duration: V2Motion.of(context, V2Motion.quick),
        child: Container(
          key: ValueKey(active),
          width: stitchHome ? 24 : 26,
          height: stitchHome ? 24 : 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: V2
                .of(context)
                .panel
                .withValues(alpha: stitchHome ? .90 : .84),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            StitchSymbols.favorite,
            fill: active ? 1 : 0,
            color: active ? V2.of(context).favorite : V2.of(context).muted,
            size: stitchHome ? 14 : 16,
          ),
        ),
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: stitchHome
            ? const EdgeInsetsDirectional.only(top: 6, end: 6)
            : EdgeInsets.zero,
        alignment: stitchHome ? AlignmentDirectional.topEnd : null,
      ),
    );
  }
}
