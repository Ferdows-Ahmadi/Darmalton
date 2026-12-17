import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_android/google_sign_in_android.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

enum GoogleIdentityFailure {
  cancelled,
  configuration,
  unsupported,
  network,
  failed,
}

class GoogleIdentityException implements Exception {
  const GoogleIdentityException(
    this.message, {
    this.kind = GoogleIdentityFailure.failed,
  });
  final String message;
  final GoogleIdentityFailure kind;
  bool get isCancelled => kind == GoogleIdentityFailure.cancelled;
  @override
  String toString() => message;
}

abstract interface class GoogleIdentityService {
  bool get isConfigured;
  Future<String> authenticate();
  Future<void> signOut();
}

abstract interface class NonceGoogleIdentityService
    implements GoogleIdentityService {
  bool get supportsNonce;
  Future<String> authenticateWithNonce(String nonce);
}

class PlatformGoogleIdentityService implements NonceGoogleIdentityService {
  PlatformGoogleIdentityService({
    String? clientId,
    GoogleSignIn? googleSignIn,
    GoogleSignInPlatform Function()? androidFactory,
  }) : _clientId =
           clientId ?? const String.fromEnvironment('GOOGLE_CLIENT_ID').trim(),
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _androidFactory = androidFactory ?? GoogleSignInAndroid.new;

  final String _clientId;
  final GoogleSignIn _googleSignIn;
  final GoogleSignInPlatform Function() _androidFactory;
  GoogleSignInPlatform? _androidDelegate;
  Future<void>? _initialization;
  @override
  bool get isConfigured => _clientId.isNotEmpty;
  @override
  bool get supportsNonce =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _checkConfigured() {
    if (!isConfigured) {
      throw const GoogleIdentityException(
        'Google sign-in is not configured.',
        kind: GoogleIdentityFailure.configuration,
      );
    }
  }

  @override
  Future<String> authenticateWithNonce(String nonce) async {
    _checkConfigured();
    if (!supportsNonce || nonce.isEmpty) {
      throw const GoogleIdentityException(
        'Secure Google sign-in is unavailable.',
        kind: GoogleIdentityFailure.unsupported,
      );
    }
    // A new public Android delegate supplies a fresh nonce for each attempt,
    // retaining the installed Credential Manager SDK and real Google chooser.
    // This avoids reinitializing google_sign_in's once-only singleton.
    final delegate = _androidFactory();
    _androidDelegate = delegate;
    return _guard(() async {
      await delegate.init(
        InitParameters(serverClientId: _clientId, nonce: nonce),
      );
      final result = await delegate.authenticate(
        const AuthenticateParameters(),
      );
      return result.authenticationTokens.idToken;
    });
  }

  @override
  Future<String> authenticate() async {
    _checkConfigured();
    return _guard(() async {
      await (_initialization ??= _googleSignIn.initialize(
        serverClientId: _clientId,
      ));
      if (!_googleSignIn.supportsAuthenticate()) {
        throw const GoogleIdentityException(
          'Google sign-in is unavailable on this device.',
          kind: GoogleIdentityFailure.unsupported,
        );
      }
      final account = await _googleSignIn.authenticate();
      return account.authentication.idToken;
    });
  }

  Future<String> _guard(Future<String?> Function() operation) async {
    try {
      final token = (await operation().timeout(
        const Duration(seconds: 90),
      ))?.trim();
      if (token == null || token.isEmpty) {
        throw const GoogleIdentityException(
          'Google did not return a valid identity.',
        );
      }
      return token;
    } on TimeoutException {
      throw const GoogleIdentityException(
        'Google sign-in timed out. Try again.',
        kind: GoogleIdentityFailure.network,
      );
    } on GoogleSignInException catch (error) {
      final kind = switch (error.code) {
        GoogleSignInExceptionCode.canceled => GoogleIdentityFailure.cancelled,
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          GoogleIdentityFailure.configuration,
        GoogleSignInExceptionCode.uiUnavailable =>
          GoogleIdentityFailure.unsupported,
        _ => GoogleIdentityFailure.failed,
      };
      // Provider diagnostics may contain private account data; never expose them.
      throw GoogleIdentityException(
        'Google sign-in could not complete.',
        kind: kind,
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _androidDelegate
          ?.signOut(const SignOutParams())
          .timeout(const Duration(seconds: 5));
      if (_initialization != null) {
        await _googleSignIn.signOut().timeout(const Duration(seconds: 5));
      }
    } catch (_) {
      // Darmalton credentials and binding cleanup remain authoritative.
    }
  }
}
