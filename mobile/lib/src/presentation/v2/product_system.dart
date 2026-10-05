import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';
import '../../core/widgets.dart' show MedicineImage;
import 'tokens.dart';
import 'motion.dart';
import 'bidi.dart';

/// Uses only server family membership; no name matching or dosage inference.
String familyMetadata(Medicine m) => m.variants.length > 1
    ? '${DariStrings.t('${m.variants.length.toString().split('').map((d) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(d)]).join()} گزینه', '${m.variants.length} variants')} · ${isolateMetadata(m.manufacturer)}'
    : productMetadata(m.strength, m.packSize);

class V2ProductImage extends StatelessWidget {
  const V2ProductImage({required this.medicine, super.key});
  final Medicine medicine;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: V2.cardRadius,
    child: MedicineImage(
      medicine: medicine,
      backgroundColor: const Color(0xFFF5F5F2),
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
      color: const Color(0xFFF9EAD9),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          const WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(
              Icons.description_outlined,
              size: 13,
              color: Color(0xFF87551F),
            ),
          ),
          TextSpan(
            text: ' ${DariStrings.t('نیاز به نسخه', 'Prescription required')}',
          ),
        ],
      ),
      style: V2.text(11, color: const Color(0xFF87551F), height: 1.3),
    ),
  );
}

class V2FavoriteButton extends ConsumerWidget {
  const V2FavoriteButton({
    required this.medicine,
    this.compact = false,
    super.key,
  });
  final bool compact;
  final Medicine medicine;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(favoritesProvider);
    final ids = medicine.variants.map((m) => m.id).toSet()..add(medicine.id);
    final active = saved.value?.any(ids.contains) ?? false;
    return IconButton(
      key: ValueKey('favorite-${medicine.id}'),
      tooltip: DariStrings.t(
        active ? 'حذف از علاقه‌مندی‌ها' : 'افزودن به علاقه‌مندی‌ها',
        active ? 'Remove from favorites' : 'Add to favorites',
      ),
      onPressed: saved.hasValue
          ? () async {
              try {
                await ref
                    .read(favoritesProvider.notifier)
                    .toggleFamily(medicine);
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
      icon: compact
          ? AnimatedSwitcher(
              duration: V2Motion.of(context, V2Motion.quick),
              child: Container(
                key: ValueKey(active),
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .84),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  active
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: active ? V2.favorite : V2.muted,
                  size: 20,
                ),
              ),
            )
          : AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              child: Icon(
                active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(active),
                color: active ? V2.action : V2.muted,
                size: 21,
              ),
            ),
      style: compact
          ? IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
            )
          : IconButton.styleFrom(
              backgroundColor: Colors.white.withValues(alpha: .9),
            ),
    );
  }
}
