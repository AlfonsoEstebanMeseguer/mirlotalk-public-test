// Authentication: Google and Apple (native, D-062) plus email + password
// (D-022; public since D-079, with a 6-digit email code to confirm the
// account and another to reset the password). The rest of the app only sees
// AuthRepository.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/account/account.dart';
import '../remote/server_calls.dart';
import 'oauth_sign_in.dart';

/// What happens after signing up with email: signed in at once, or a
/// confirmation email to open first.
enum SignUpOutcome { signedIn, confirmEmail }

/// Sign-in, sign-up and sign-out. The rest of the app never sees the provider SDKs.
abstract class AuthRepository {
  /// The signed-in user, or null.
  AuthUser? get currentUser;
  /// The signed-in user, emitted on every sign-in, sign-out and token refresh.
  Stream<AuthUser?> changes();
  /// Signs in with email and password. Throws an [AppFailure] with the reason.
  Future<void> signIn(String email, String password);
  /// Creates an email account. Throws an [AppFailure] with the reason.
  Future<SignUpOutcome> signUp(String email, String password);
  /// Confirms a new email account with the [code] from the email, which signs
  /// the user in. Throws an [AppFailure] (`invalid_code` when wrong or expired).
  Future<void> confirmSignUp(String email, String code);
  /// Sends the sign-up code again (also for an account that never confirmed).
  Future<void> resendSignUpCode(String email);
  /// Emails a code to reset the password. Says nothing about whether an
  /// account with [email] exists.
  Future<void> sendPasswordReset(String email);
  /// Checks the reset [code] and sets [newPassword]. The code signs the user
  /// in first, so even if setting the password fails they end up signed in
  /// (the code already proved they own the email).
  Future<void> resetPassword(String email, String code, String newPassword);
  /// Changes the signed-in email account's password: [currentPassword] is
  /// checked first with a fresh sign-in (which also satisfies Supabase's
  /// "secure password change"), then [newPassword] is set. `wrong_password`
  /// when the current one is wrong; Supabase emails a "password changed" notice.
  Future<void> changePassword(String currentPassword, String newPassword);

  /// Whether the build has the provider configured (client IDs / capability).
  bool get googleAvailable;
  /// Whether Sign in with Apple is available in this build (iOS only, D-062).
  bool get appleAvailable;

  /// Sign in or sign up in one step: a new user lands in the onboarding.
  Future<void> signInWithGoogle();
  /// Sign in with Apple, or sign up in the same step.
  Future<void> signInWithApple();
  /// Signs out on this device.
  Future<void> signOut();
}

/// [AuthRepository] on Supabase Auth plus the native Google/Apple sheets.
class SupabaseAuthRepository implements AuthRepository {
  /// The repository on [_client], with [_oauth] for the provider sheets.
  SupabaseAuthRepository(this._client, this._oauth);
  final sb.SupabaseClient _client;
  final OAuthSignIn _oauth;

  /// The app's [AuthUser] for a Supabase user; null for null.
  static AuthUser? map(sb.User? user) => user == null
      ? null
      : AuthUser(id: user.id, email: user.email, method: SignInMethod.fromProvider(user.appMetadata['provider'] as String?));

  @override
  AuthUser? get currentUser => map(_client.auth.currentUser);

  @override
  Stream<AuthUser?> changes() => _client.auth.onAuthStateChange.map((state) => map(state.session?.user));

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(email: email.trim(), password: password);
    } on sb.AuthException catch (e) {
      throw AppFailure(_authCode(e));
    }
  }

  @override
  Future<SignUpOutcome> signUp(String email, String password) async {
    try {
      final response = await _client.auth.signUp(email: email.trim(), password: password);
      return response.session == null ? SignUpOutcome.confirmEmail : SignUpOutcome.signedIn;
    } on sb.AuthException catch (e) {
      throw AppFailure(_authCode(e));
    }
  }

  @override
  Future<void> confirmSignUp(String email, String code) =>
      _guard(() => _client.auth.verifyOTP(email: email.trim(), token: code.trim(), type: sb.OtpType.signup));

  @override
  Future<void> resendSignUpCode(String email) => _guard(() => _client.auth.resend(email: email.trim(), type: sb.OtpType.signup));

  @override
  Future<void> sendPasswordReset(String email) => _guard(() => _client.auth.resetPasswordForEmail(email.trim()));

  @override
  Future<void> resetPassword(String email, String code, String newPassword) => _guard(() async {
        await _client.auth.verifyOTP(email: email.trim(), token: code.trim(), type: sb.OtpType.recovery);
        await _client.auth.updateUser(sb.UserAttributes(password: newPassword));
      });

  @override
  Future<void> changePassword(String currentPassword, String newPassword) => _guard(() async {
        final email = _client.auth.currentUser?.email;
        if (email == null) throw const AppFailure('auth_failed');
        try {
          await _client.auth.signInWithPassword(email: email, password: currentPassword);
        } on sb.AuthException catch (e) {
          if (e.code == 'invalid_credentials') throw const AppFailure('wrong_password');
          rethrow;
        }
        await _client.auth.updateUser(sb.UserAttributes(password: newPassword));
      });

  /// Runs [call], turning a Supabase Auth error into an [AppFailure].
  static Future<void> _guard(Future<void> Function() call) async {
    try {
      await call();
    } on sb.AuthException catch (e) {
      throw AppFailure(_authCode(e));
    }
  }

  @override
  bool get googleAvailable => _oauth.googleAvailable;
  @override
  bool get appleAvailable => _oauth.appleAvailable;

  @override
  Future<void> signInWithGoogle() => _oauth.google();

  @override
  Future<void> signInWithApple() => _oauth.apple();

  @override
  Future<void> signOut() async {
    await _oauth.signOutProviders();
    await _client.auth.signOut();
  }

  /// The app's error code for a Supabase Auth error ([e]'s code mapped to the
  /// handful the UI has texts for; anything else is `auth_failed`).
  static String _authCode(sb.AuthException e) => switch (e.code) {
        'invalid_credentials' => 'invalid_credentials',
        'email_not_confirmed' => 'email_not_confirmed',
        'user_already_exists' || 'email_exists' => 'email_exists',
        'weak_password' => 'weak_password',
        'same_password' => 'same_password',
        'otp_expired' => 'invalid_code',
        'over_email_send_rate_limit' || 'over_request_rate_limit' => 'rate_limited',
        _ => 'auth_failed',
      };
}

/// Without backend configuration the app runs in offline practice mode.
class OfflineAuthRepository implements AuthRepository {
  @override
  AuthUser? get currentUser => null;
  @override
  Stream<AuthUser?> changes() => const Stream.empty();
  @override
  Future<void> signIn(String email, String password) async => throw const AppFailure('offline');
  @override
  Future<SignUpOutcome> signUp(String email, String password) async => throw const AppFailure('offline');
  @override
  Future<void> confirmSignUp(String email, String code) async => throw const AppFailure('offline');
  @override
  Future<void> resendSignUpCode(String email) async => throw const AppFailure('offline');
  @override
  Future<void> sendPasswordReset(String email) async => throw const AppFailure('offline');
  @override
  Future<void> resetPassword(String email, String code, String newPassword) async => throw const AppFailure('offline');
  @override
  Future<void> changePassword(String currentPassword, String newPassword) async => throw const AppFailure('offline');
  @override
  bool get googleAvailable => false;
  @override
  bool get appleAvailable => false;
  @override
  Future<void> signInWithGoogle() async => throw const AppFailure('offline');
  @override
  Future<void> signInWithApple() async => throw const AppFailure('offline');
  @override
  Future<void> signOut() async {}
}

/// The native Google/Apple sign-in; null in offline mode.
final oauthSignInProvider = Provider<OAuthSignIn?>((ref) => withBackend(OAuthSignIn.new));

/// The auth repository: Supabase with a backend, an offline stand-in without.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final oauth = ref.watch(oauthSignInProvider);
  return oauth != null ? SupabaseAuthRepository(sb.Supabase.instance.client, oauth) : OfflineAuthRepository();
});

/// Current user, live. Watched (not read once) so it never freezes on the
/// value before login (vault, flutter-ui point 12).
final authUserProvider = StreamProvider<AuthUser?>((ref) async* {
  final repo = ref.watch(authRepositoryProvider);
  yield repo.currentUser;
  yield* repo.changes();
});
