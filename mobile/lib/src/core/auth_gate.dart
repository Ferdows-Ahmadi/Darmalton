import '../presentation/v2/tokens.dart';
import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'design_system.dart';
import 'localized_text.dart';
import 'providers.dart';
import 'widgets.dart';

String safeReturnLocation(String? value) {
  if (value == null || value.isEmpty || !value.startsWith('/')) {
    return '/catalogue';
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      value.startsWith('//') ||
      uri.path == '/login' ||
      uri.path == '/register' ||
      uri.path == '/splash' ||
      uri.path == '/welcome' ||
      uri.fragment.isNotEmpty ||
      !RegExp(
        r'^/(catalogue|collections/[A-Za-z0-9-]+|categories|favorites|cart|checkout|prescription|profile|search|notifications(?:/[A-Za-z0-9-]+)?|orders(?:/[A-Za-z0-9-]+(?:/(?:confirmation|receipt|returns))?)?|addresses(?:/new|/[A-Za-z0-9-]+/edit)?|medicines/[A-Za-z0-9-]+|settings(?:/(profile|security|about|terms|privacy|help|contact))?)$',
      ).hasMatch(uri.path)) {
    return '/catalogue';
  }
  return value;
}

/// Pop contextual authentication layers before using the standalone fallback.
/// This retains a mounted Checkout/address picker and its unsaved context.
void completeAuthentication(BuildContext context, String? returnTo) {
  final router = GoRouter.of(context);
  final destination = safeReturnLocation(returnTo);
  bool isAuth(String path) =>
      {'/login', '/register', '/welcome'}.contains(path);
  if (!isAuth(router.state.uri.path)) return;
  while (router.canPop() && isAuth(router.state.uri.path)) {
    router.pop();
  }
  if (router.state.uri.toString() != destination) router.go(destination);
}

void cancelAuthentication(BuildContext context) {
  unawaited(
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(authProvider.notifier).cancelAuthentication(),
  );
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/catalogue');
  }
}

/// Guest browsing exits stacked Auth modes while retaining the browsing route.
void continueAsGuest(BuildContext context) {
  final router = GoRouter.of(context);
  unawaited(
    ProviderScope.containerOf(
      context,
      listen: false,
    ).read(authProvider.notifier).cancelAuthentication(),
  );
  bool isAuth() =>
      {'/login', '/register', '/welcome'}.contains(router.state.uri.path);
  while (router.canPop() && isAuth()) {
    router.pop();
  }
  if (isAuth()) router.go('/catalogue');
}

/// System Back must supersede an unfinished request just like the visible icon.
class AuthenticationBackScope extends ConsumerWidget {
  const AuthenticationBackScope({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PopScope(
    canPop: context.canPop(),
    onPopInvokedWithResult: (didPop, _) {
      unawaited(ref.read(authProvider.notifier).cancelAuthentication());
      if (!didPop) context.go('/catalogue');
    },
    child: child,
  );
}

String authenticationLocation(String mode, String destination) {
  final safe = safeReturnLocation(destination);
  return Uri(
    path: mode == 'register' ? '/register' : '/login',
    queryParameters: {'returnTo': safe},
  ).toString();
}

class ProtectedRoute extends ConsumerWidget {
  const ProtectedRoute({
    required this.destination,
    required this.child,
    super.key,
  });

  final String destination;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final content = auth.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (_, _) => _AuthenticationRequired(destination: destination),
      data: (user) => user == null
          ? _AuthenticationRequired(destination: destination)
          : child,
    );
    if (auth.value != null) return content;
    return MainScaffold(
      destination: CustomerDestination.forPath(destination),
      child: content,
    );
  }
}

class _AuthenticationRequired extends StatelessWidget {
  const _AuthenticationRequired({required this.destination});

  final String destination;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ورود به حساب')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: V2.of(context).ice,
              borderRadius: BorderRadius.circular(DarmaltonRadius.large),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: V2.of(context).panel,
                  foregroundColor: V2.of(context).action,
                  child: Icon(Icons.lock_person_outlined, size: 36),
                ),
                const SizedBox(height: 18),
                Text(
                  'برای ادامه وارد حساب شوید',
                  style: Theme.of(context).textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'مرور محصولات آزاد است؛ این بخش به معلومات شخصی حساب شما نیاز دارد.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => context.push(
                    authenticationLocation('login', destination),
                  ),
                  icon: const Icon(Icons.login_rounded),
                  label: const Text('ورود'),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    authenticationLocation('register', destination),
                  ),
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('ایجاد حساب'),
                ),
                TextButton(
                  onPressed: () => context.go('/catalogue'),
                  child: const Text('بازگشت به خانه'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
