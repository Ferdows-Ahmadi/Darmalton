import 'package:flutter/material.dart';
import '../core/models.dart';
import '../presentation/v2/product_card.dart';

class CompletionProductGrid extends StatelessWidget {
  const CompletionProductGrid({
    required this.items,
    required this.onOpen,
    super.key,
  });
  final List<Medicine> items;
  final ValueChanged<Medicine> onOpen;

  @override
  Widget build(BuildContext context) =>
      V2MedicineGrid(items: items, onOpen: onOpen);
}
