import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'src/review/completion_app.dart';

/// Separate native preview entrypoint. Uses the same session, locale and
/// network configuration as the customer app.
void main() {
  if (!kDebugMode) throw StateError('The completion preview is debug-only.');
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: CompletionPreviewApp()));
}
