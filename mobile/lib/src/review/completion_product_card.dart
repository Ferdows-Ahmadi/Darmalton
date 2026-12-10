import 'package:flutter/material.dart';
import '../core/models.dart';
import '../presentation/v2/product_card.dart';

class CompletionProductGrid extends StatelessWidget {
  const CompletionProductGrid({
    required this.items,
    required this.onOpen,
    required this.onAction,
    super.key,
  });
  final List<Medicine> items;
  final ValueChanged<Medicine> onOpen, onAction;

  @override
  Widget build(BuildContext context) =>
      V2MedicineGrid(items: items, onOpen: onOpen, onAction: onAction);
}
