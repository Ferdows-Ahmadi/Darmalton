import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/strings.dart';

class OrderReorderButton extends ConsumerStatefulWidget {
  const OrderReorderButton({required this.order, super.key});
  final Order order;
  @override
  ConsumerState<OrderReorderButton> createState() => _ReorderState();
}

class _ReorderState extends ConsumerState<OrderReorderButton> {
  bool busy = false;
  Future<void> add() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>('/orders/${widget.order.id}/reorder/');
      if (!mounted) return;
      ref.invalidate(cartProvider);
      context.push('/cart');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            DariStrings.t(
              'سبد خود را بررسی کنید. موجودی دوا و تأییدی نسخه برای سفارش مجدد لازم است.',
              'Check your cart. Reordering requires current stock and any necessary prescription approval.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy ? null : add,
    icon: const Icon(Icons.replay_outlined, size: 16),
    label: Text(DariStrings.t('سفارش مجدد', 'Reorder')),
  );
}
