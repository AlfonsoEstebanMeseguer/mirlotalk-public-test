import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../auth/auth_repository.dart';
import '../remote/server_calls.dart';

/// My own profile and the onboarding (CLAUDE.md §3).
abstract class ProfileRepository {
  /// Null = signed in but onboarding not completed yet.
  Future<MyProfile?> loadMine(String userId);
  /// Whether nobody has [username] yet. A hint for the form only: the server
  /// decides when the onboarding is completed.
  Future<bool> isUsernameAvailable(String username);
  /// Completes the onboarding in one atomic call (`onboarding-complete`). Throws
  /// an [AppFailure] (`username_taken`, `underage`, `banned`, …).
  Future<void> completeOnboarding(OnboardingData data);

  /// Re-acceptance of newer Terms + Privacy Policy; the server dates it.
  Future<void> acceptTerms(String version);
}

/// [ProfileRepository] on Supabase.
class SupabaseProfileRepository implements ProfileRepository {
  /// The repository on [_client].
  SupabaseProfileRepository(this._client);
  final sb.SupabaseClient _client;

  @override
  Future<MyProfile?> loadMine(String userId) async {
    final row = await _client.from('profiles').select('id, username, languages, target_level, avatar_key').eq('id', userId).maybeSingle();
    if (row == null) return null;
    final private = await _client.from('profiles_private').select('terms_version').eq('id', userId).maybeSingle();
    return MyProfile(
      id: row['id'] as String,
      username: row['username'] as String,
      languages: (row['languages'] as List<dynamic>).cast<String>(),
      targetLevel: LevelCode.parse(row['target_level'] as String),
      avatarKey: row['avatar_key'] as String?,
      acceptedTermsVersion: private?['terms_version'] as String?,
    );
  }

  @override
  Future<bool> isUsernameAvailable(String username) async {
    final row = await _client.from('public_profiles').select('id').eq('username', username).maybeSingle();
    return row == null;
  }

  @override
  Future<void> completeOnboarding(OnboardingData data) async {
    await invokeFunction(_client, 'onboarding-complete', data.toJson());
  }

  @override
  Future<void> acceptTerms(String version) async {
    await callRpc(_client, 'accept_terms', {'p_version': version});
  }
}

/// The profile repository; null in offline mode.
final profileRepositoryProvider = Provider<ProfileRepository?>((ref) => withBackend(SupabaseProfileRepository.new));

/// The signed-in user's profile; rebuilt when the user changes.
final myProfileProvider = FutureProvider<MyProfile?>((ref) async {
  final user = ref.watch(authUserProvider).value;
  final repo = ref.watch(profileRepositoryProvider);
  if (user == null || repo == null) return null;
  return repo.loadMine(user.id);
});
