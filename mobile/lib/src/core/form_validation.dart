import 'package:flutter/material.dart';

/// Validate in visual field order and reveal the first error after layout.
bool validateAndReveal(FormState form) {
  final invalid = form.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) Scrollable.ensureVisible(first.context, alignment: 0.2);
  });
  return false;
}
