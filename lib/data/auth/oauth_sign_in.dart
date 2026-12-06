// Native Google / Apple sign-in -> Supabase session with signInWithIdToken
// (D-062). No browser redirect: the provider's SDK returns an ID token and
// Supabase verifies its audience and nonce. Shared by the login and by the
// re-authentication before deleting the account.
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/env.dart';
import '../../core/telemetry/telemetry.dart';
import '../../domain/account/account.dart';

/// Random nonce: the raw value goes to Supabase, its SHA-256 to the provider,
/// which embeds it in the ID token. Supabase hashes the raw one and compares.
///
/// [random] defaults to [Random.secure]; tests pass a seeded one.
String randomNonce([Random? random]) {
  final source = random ?? Random.secure();
  return base64Url.encode(List<int>.generate(32, (_) => source.nextInt(256))).replaceAll('=', ''); // 256 bits
}

/// SHA-256 of [text] in lowercase hex (the nonce the provider receives).
String sha256Hex(String text) => sha256.convert(utf8.encode(text)).toString();

/// Native Google and Apple sign-in, ending in a Supabase session (see the file header).
class OAuthSignIn {
  /// Sign-in on [_client]; [env] and [platform] default to this build's and
  /// this device's (tests override them).
  OAuthSignIn(this._client, {Env? env, TargetPlatform? platform})
      : _env = env ?? Env.fromDefines,
        _ios = (platform ?? defaultTargetPlatform) == TargetPlatform.iOS;

  final sb.SupabaseClient _client;
  final Env _env;
  final bool _ios;

  /// Whether this build has Google configured for this platform.
  bool get googleAvailable => _env.googleConfigured(ios: _ios);
  /// Whether this build has Apple configured (iOS only).
  bool get appleAvailable => _env.appleConfigured(ios: _ios);

  // google_sign_in 7 must be initialised exactly once per process, and the
  // nonce is fixed there, so it lives for the whole process.
  static Future<void>? _googleInit;
  static String? _googleNonce;

  /// Initialises google_sign_in once per process with a fresh nonce; a failed
  /// initialisation is forgotten so the next tap retries it.
  Future<void> _ensureGoogle() => _googleInit ??= () async {
        final nonce = randomNonce();
        try {
          await GoogleSignIn.instance.initialize(
            serverClientId: _env.googleWebClientId,
            clientId: _ios ? _env.googleIosClientId : null,
            nonce: sha256Hex(nonce),
          );
          _googleNonce = nonce;
        } catch (_) {
          _googleInit = null; // a failed init may be retried on the next tap
          rethrow;
        }
      }();

  /// Throws AppFailure: `sign_in_cancelled` (silent in the UI), `provider_unavailable`,
  /// `provider_failed` (SDK/config) or `auth_failed` (Supabase rejected the token).
  Future<void> google() async {
    if (!googleAvailable) throw const AppFailure('provider_unavailable');
    if (kIsWeb) return _googleWeb();
    try {
      await _ensureGoogle();
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AppFailure('provider_failed');
      // Only if already granted (no extra consent screen). Supabase uses it to
      // check the token's at_hash when present.
      final authz = await account.authorizationClient.authorizationForScopes(const ['email', 'profile']).catchError((_) => null);
      await _client.auth.signInWithIdToken(
        provider: sb.OAuthProvider.google,
        idToken: idToken,
        accessToken: authz?.accessToken,
        nonce: _googleNonce,
      );
    } on GoogleSignInException catch (e, st) {
      if (e.code == GoogleSignInExceptionCode.canceled || e.code == GoogleSignInExceptionCode.interrupted) {
        throw const AppFailure('sign_in_cancelled');
      }
      // A setup problem (SHA-1, client id, consent screen) looks like this:
      // report it and show its code instead of a bare "could not sign in".
      Telemetry.instance.captureError(e, st, hint: 'google_sign_in');
      throw AppFailure('provider_failed', detail: e.code.name);
    } on sb.AuthException catch (e, st) {
      Telemetry.instance.captureError(e, st, hint: 'google_id_token');
      throw AppFailure('auth_failed', detail: e.code ?? e.statusCode);
    }
  }

  /// On the web google_sign_in cannot hand out an ID token from a button of
  /// ours, so Supabase runs Google's OAuth redirect and brings the user back
  /// to this origin (it must be in Auth > URL Configuration > Redirect URLs).
  Future<void> _googleWeb() async {
    try {
      await _client.auth.signInWithOAuth(sb.OAuthProvider.google, redirectTo: Uri.base.origin);
    } on sb.AuthException catch (e, st) {
      Telemetry.instance.captureError(e, st, hint: 'google_web');
      throw AppFailure('auth_failed', detail: e.code ?? e.statusCode);
    }
  }

  /// Returns Apple's one-time `authorizationCode`: the server needs it to
  /// revoke the Apple token when the account is deleted (guideline 5.1.1(v)).
  Future<String> apple() async {
    if (!appleAvailable) throw const AppFailure('provider_unavailable');
    final raw = randomNonce();
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [AppleIDAuthorizationScopes.email],
        nonce: sha256Hex(raw),
      );
      final idToken = credential.identityToken;
      if (idToken == null) throw const AppFailure('provider_failed');
      await _client.auth.signInWithIdToken(provider: sb.OAuthProvider.apple, idToken: idToken, nonce: raw);
      return credential.authorizationCode;
    } on SignInWithAppleAuthorizationException catch (e) {
      throw AppFailure(e.code == AuthorizationErrorCode.canceled ? 'sign_in_cancelled' : 'provider_failed');
    } on sb.AuthException {
      throw const AppFailure('auth_failed');
    }
  }

  /// Forget the Google account picked, so the next login offers the chooser.
  Future<void> signOutProviders() async {
    if (_googleInit == null) return;
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }
}
