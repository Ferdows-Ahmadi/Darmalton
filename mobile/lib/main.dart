import 'src/core/review_timings.dart';
import 'dart:async';
import 'src/features/home/hero_preload.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  ReviewTimings.start();
  unawaited(warmHomeHero());
  runApp(const ProviderScope(child: PharmacyApp()));
}
