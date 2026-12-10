// Debug-only entry point for emulator screenshots, never imported by lib/main.dart.
// Calls exercise the production router, locale controller and Django-backed session.
import 'dart:convert';
import 'dart:developer' as developer;
import 'package:darmalton_pharmacy/src/app.dart';
import 'package:darmalton_pharmacy/src/core/app_settings.dart';
import 'package:darmalton_pharmacy/src/core/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  if (!kDebugMode ||
      const String.fromEnvironment('API_BASE_URL') !=
          'http://127.0.0.1:8000/api/v1') {
    throw StateError('This entry point requires the local debug review API.');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final state = ProviderContainer();
  runApp(
    UncontrolledProviderScope(container: state, child: const PharmacyApp()),
  );
  developer.registerExtension('ext.darmalton.review', (method, params) async {
    try {
      final router = state.read(routerProvider);
      switch (params['action']) {
        case 'locale':
          final previous = await state.read(appSettingsProvider.future);
          await state
              .read(appSettingsProvider.notifier)
              .save(
                previous.copyWith(
                  languageCode: params['value'] == 'en' ? 'en' : 'fa',
                ),
              );
        case 'route':
          final uri = Uri.parse(params['value']!);
          if (uri.hasScheme || uri.hasAuthority || !uri.path.startsWith('/')) {
            throw const FormatException();
          }
          router.go(uri.toString(), extra: params['email']);
        case 'login':
          await state.read(authProvider.future);
          await state
              .read(authProvider.notifier)
              .login(params['email']!, params['password']!);
        case 'logout':
          await state.read(authProvider.notifier).logout();
        case 'confirm-order':
          final order = await state.read(
            orderProvider(params['value']!).future,
          );
          router.go('/orders/${order.id}/confirmation', extra: order);
        case 'state':
          break;
        default:
          throw const FormatException();
      }
      return developer.ServiceExtensionResponse.result(
        jsonEncode({
          'ok': true,
          'route': router.routeInformationProvider.value.uri.path,
          'signedIn': state.read(authProvider).value != null,
        }),
      );
    } catch (error) {
      return developer.ServiceExtensionResponse.result(
        jsonEncode({'ok': false, 'error': error.runtimeType.toString()}),
      );
    }
  });
}
