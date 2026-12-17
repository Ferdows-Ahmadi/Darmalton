import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api_client.dart';

const pushChannel = MethodChannel('darmalton/push');
final pushSessionProvider = Provider((ref) => PushSession());

class PushSession {
  bool paused = false;
  Future<void> clear(ApiClient api, {bool pause = true}) async {
    if (pause) paused = true;
    if (kIsWeb || !Platform.isAndroid) return;
    // Disable local display first, even while offline. Logout retains its
    // cleanup if remote unregistration cannot be completed.
    try {
      await pushChannel.invokeMethod<void>('clear');
      final identity = await pushChannel.invokeMapMethod<String, dynamic>(
        'identity',
      );
      if (identity != null) {
        try {
          await api
              .post(
                '/push/unregister/',
                data: {
                  'installation_id': identity['installation_id'],
                  'secret': identity['secret'],
                },
              )
              .timeout(const Duration(seconds: 3));
        } catch (_) {
          /* Binding checks reject late messages. */
        }
      }
      await pushChannel
          .invokeMethod<void>('deleteToken')
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      /* Unsupported platforms keep the inbox usable. */
    }
  }
}
