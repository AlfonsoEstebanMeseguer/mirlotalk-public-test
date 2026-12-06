// Account-level domain types. No Flutter, no Supabase.
import '../exam/models.dart';

/// How the account was created (Supabase `app_metadata.provider`, D-062).
/// Decides how an irreversible action re-authenticates.
enum SignInMethod {
  email,
  google,
  apple;

  /// Unknown or missing providers fall back to email (the password path).
  static SignInMethod fromProvider(String? provider) => switch (provider) {
        'google' => SignInMethod.google,
        'apple' => SignInMethod.apple,
        _ => SignInMethod.email,
      };

  /// Brand name shown in the UI (not translated).
  String get label => switch (this) { email => 'email', google => 'Google', apple => 'Apple' };
}

/// The signed-in user as the app needs them: id, email (if any) and how they signed in.
class AuthUser {
  /// The user with their sign-in [method].
  const AuthUser({required this.id, required this.email, this.method = SignInMethod.email});

  /// The Supabase user id.
  final String id;

  /// Their email; null for an Apple account that hid it.
  final String? email;

  /// How they signed in.
  final SignInMethod method;
}

/// My own profile: the public fields plus the private ones only I can read.
class MyProfile {
  /// My profile as the server stores it.
  const MyProfile({
    required this.id,
    required this.username,
    required this.languages,
    required this.targetLevel,
    this.avatarKey,
    this.acceptedTermsVersion,
  });
  /// My user id.
  final String id;

  /// My public name.
  final String username;

  /// The languages I speak (ISO 639-1 codes).
  final List<String> languages;

  /// The level I practise by default.
  final Level targetLevel;

  /// R2 key of the profile photo (never a URL); null = initial letter.
  final String? avatarKey;

  /// Version of the Terms + Privacy Policy last accepted (profiles_private);
  /// null = unknown, which never blocks.
  final String? acceptedTermsVersion;

  /// The app ships newer documents than the ones accepted (§11 of
  /// docs/legal/ASPECTOS_A_COMPLETAR.md). Versions are ISO dates, so a plain
  /// string comparison orders them; an OLDER app never asks to go back.
  bool get needsTermsUpdate {
    final accepted = acceptedTermsVersion;
    return accepted != null && isIsoVersion(accepted) && accepted.compareTo(termsVersion) < 0;
  }
}

/// Whether [version] looks like a document version (an ISO date, `YYYY-MM-DD`).
bool isIsoVersion(String version) => RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(version);

/// Everything the onboarding collects (CLAUDE.md §3, steps 2-8).
class OnboardingData {
  /// The answers of the onboarding.
  const OnboardingData({
    required this.username,
    required this.languages,
    required this.targetLevel,
    required this.birthDate,
    required this.termsVersion,
  });

  /// The chosen public name.
  final String username;

  /// The languages they speak (ISO 639-1 codes).
  final List<String> languages;

  /// The level they practise by default.
  final Level targetLevel;

  /// Their birth date (only the date part is sent).
  final DateTime birthDate;

  /// The version of the Terms + Privacy Policy they accepted.
  final String termsVersion;

  /// The body of `onboarding-complete`; the birth date as `YYYY-MM-DD`.
  Map<String, Object?> toJson() => {
        'username': username,
        'languages': languages,
        'targetLevel': targetLevel.code,
        'birthDate': '${birthDate.year.toString().padLeft(4, '0')}-'
            '${birthDate.month.toString().padLeft(2, '0')}-${birthDate.day.toString().padLeft(2, '0')}',
        'termsVersion': termsVersion,
      };
}

/// Version of the Terms + Privacy Policy (assets/legal) the user accepts. Bump it
/// when they change: the accepted version and date are stored with the profile.
const termsVersion = '2026-12-01';

/// Business error coming back from the server (stable code -> i18n key).
class AppFailure implements Exception {
  /// A failure with the server's [code].
  const AppFailure(this.code, {this.detail});

  /// The stable code (`username_taken`, `server_error`…) that `errorText` maps to a text.
  final String code;

  /// What the provider said (e.g. Google's `clientConfigurationError`), shown
  /// next to a sign-in failure so a broken setup can be told from bad luck.
  final String? detail;
  @override
  String toString() => detail == null ? 'AppFailure($code)' : 'AppFailure($code: $detail)';
}

/// Validation shared by the form and the tests. Mirrors the DB constraints.
abstract final class Validators {
  /// A valid username: 3-20 of lowercase letters, digits, `_` and `.`.
  static final username = RegExp(r'^[a-z0-9_.]{3,20}$');

  /// The minimum age to sign up (D-066).
  static const minAge = 16;

  /// Whether someone born on [birth] is at least [minAge] on [today]. Turning
  /// 16 today counts.
  static bool isOldEnough(DateTime birth, DateTime today) {
    final limit = DateTime(today.year - minAge, today.month, today.day);
    return !birth.isAfter(limit);
  }

  /// Builds a real date or null (rejects 31/02 instead of rolling over to March).
  static DateTime? date(int? day, int? month, int? year) {
    if (day == null || month == null || year == null || year < 1900 || month < 1 || month > 12 || day < 1) return null;
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }
}
