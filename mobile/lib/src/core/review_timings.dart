import 'dart:ui' show FrameTiming;
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Local acceptance only. Never report identifiers, route arguments or content.
abstract final class ReviewTimings {
  static const enabled =
      bool.fromEnvironment('DARMALTON_FIELD_REVIEW') &&
      bool.fromEnvironment('DARMALTON_EMULATOR_REVIEW');
  static final _clock = Stopwatch();
  static final _seen = <String>{};

  static void start() {
    if (!enabled) return;
    _clock.start();
    WidgetsBinding.instance.addTimingsCallback(_frames);
    mark('first-frame');
  }

  static void mark(String name) {
    if (!enabled || !_seen.add(name)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrintSynchronously(
        'DARMALTON_QA marker=$name ms=${_clock.elapsedMilliseconds}',
      );
    });
  }

  static void _frames(List<FrameTiming> frames) {
    for (final frame in frames) {
      debugPrintSynchronously(
        'DARMALTON_QA build_us=${frame.buildDuration.inMicroseconds} raster_us=${frame.rasterDuration.inMicroseconds}',
      );
    }
  }
}
