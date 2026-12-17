import 'dart:async';

import 'package:flutter/widgets.dart';

/// Preload the same decoded image key used by the first PageView child.
final homeHeroImage = ResizeImage.resizeIfNeeded(
  960,
  null,
  const ExactAssetImage('assets/stitch/home-care-board.webp'),
);

Future<void>? _warming;
Future<void> warmHomeHero() => _warming ??= _decodeHero();

Future<void> _decodeHero() async {
  final ready = Completer<void>();
  final stream = homeHeroImage.resolve(ImageConfiguration.empty);
  late final ImageStreamListener listener;
  listener = ImageStreamListener(
    (info, _) {
      info.dispose();
      if (!ready.isCompleted) ready.complete();
    },
    onError: (Object error, StackTrace? stack) {
      if (!ready.isCompleted) ready.completeError(error, stack);
    },
  );
  try {
    stream.addListener(listener);
    await ready.future.timeout(const Duration(seconds: 2));
  } catch (_) {
    // An asset failure must never trap the user on the splash screen.
  } finally {
    stream.removeListener(listener);
    _warming = null;
  }
}
