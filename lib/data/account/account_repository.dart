// Profile tab and account settings: stats, recordings, entitlement, profile
// edits (RLS + column grants) and account deletion (`account-delete`).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../../domain/feedback/peer_rating.dart';
import '../auth/auth_repository.dart';
import '../auth/oauth_sign_in.dart';
import '../profile/public_profiles.dart';
import '../remote/server_calls.dart';

/// One of my exam recordings, listenable until [expiresAt] (30 days, CLAUDE.md §6).
class RecordingItem {
  /// A recording as the Profile tab lists it.
  const RecordingItem({
    required this.sessionId,
    required this.level,
    required this.partnerId,
    this.partnerName,
    required this.startedAt,
    required this.duration,
    required this.expiresAt,
  });
  /// The recorded session.
  final String sessionId;

  /// The exam level.
  final Level level;

  /// The partner; null when their seat is empty (deleted account).
  final String? partnerId;

  /// The partner's public username; null when unknown (deleted account).
  final String? partnerName;

  /// When part 1 started.
  final DateTime startedAt;

  /// How long the exam lasted (zero while the end is unknown).
  final Duration duration;

  /// When R2 deletes it.
  final DateTime expiresAt;

  /// "28 days": whole days left, rounded up so the last day still shows 1.
  int daysLeft(DateTime now) => (expiresAt.difference(now).inMinutes / Duration.minutesPerDay).ceil().clamp(0, recordingRetentionDays);
}

/// My access as RevenueCat last reported it (the `entitlements` row).
class Entitlement {
  /// An `entitlements` row.
  const Entitlement({required this.status, this.periodEnd, this.trialUsedAt, this.plan = 'standard'});

  /// The RevenueCat status (`active`, `cancelled`…); null = never subscribed.
  final String? status;

  /// When the paid period ends; null when it does not expire.
  final DateTime? periodEnd;

  /// When the free trial exam was used; null while it is still available.
  final DateTime? trialUsedAt;

  /// 'standard' (8 €) or 'pro' (10 €, exam control, D-037).
  final String plan;
  /// Whether the subscription gives access at [now]: active and not past its
  /// period end (a missing end means it does not expire).
  bool active(DateTime now) => status == 'active' && (periodEnd == null || periodEnd!.isAfter(now));
  /// Whether [now] falls in an active Pro subscription (exam control, D-037).
  bool isPro(DateTime now) => active(now) && plan == 'pro';
}

/// How long a recording can be listened to (CLAUDE.md §6).
const recordingRetentionDays = 30;

/// Recordings kept 30 days: far fewer than this in practice; the cap only
/// bounds the read.
const maxRecordingsListed = 50;

/// The Profile tab and the account settings. Every method acts on the signed-in
/// user; RLS and the column grants enforce it on the server.
abstract class AccountRepository {
  /// How many exams I have finished (reached the feedback).
  Future<int> examsDone();
  /// When the exams I finished since [since] started (the daily streak, D-099).
  Future<List<DateTime>> finishedExamTimes({required DateTime since});
  /// My recordings still available, newest first, at most [maxRecordingsListed].
  /// The partner names are best effort: without them the list still loads.
  Future<List<RecordingItem>> recordings();
  /// My entitlement row, or null when there is none yet.
  Future<Entitlement?> entitlement();
  /// Saves my public profile. Throws an [AppFailure] `username_taken` when the
  /// name already belongs to someone else.
  Future<void> updateProfile({required String username, required List<String> languages, required Level targetLevel});
  /// A signed URL to listen to the recording of [sessionId] (valid for an hour).
  /// Throws an [AppFailure] `expired` once it is past its 30 days.
  Future<String> recordingUrl(String sessionId);

  /// What partners said about me in the rubric (D-042), averaged.
  Future<FeedbackSummary> feedbackReceived();

  /// "Share usage statistics" off (D-064). Stored on the server so it also
  /// silences the server-side analytics.
  Future<void> setAnalyticsOptOut(bool optOut);

  /// Re-authenticates with the account's own method (fresh session, the server
  /// wants < 5 min): the password for email accounts, the provider's sheet for
  /// Google and Apple (D-062). Then deletes.
  Future<void> deleteAccount({String? password, required String phrase});

  /// "Download my data" (D-093): the server emails a copy of everything it
  /// keeps about me to my account's address. Throws an [AppFailure]
  /// (`rate_limited` after 3 a day, `email_unavailable`, `no_email`).
  Future<void> requestDataExport();
}

/// [AccountRepository] on Supabase.
class SupabaseAccountRepository implements AccountRepository {
  /// The repository on [_client], with [_oauth] to re-authenticate before deleting.
  SupabaseAccountRepository(this._client, this._oauth);
  final sb.SupabaseClient _client;
  final OAuthSignIn _oauth;

  /// The signed-in user's id.
  String get _me => _client.auth.currentUser!.id;

  /// Calls the Edge Function [fn]; throws an [AppFailure] with its code.
  Future<Map<String, dynamic>> _invoke(String fn, Map<String, Object?> body) => invokeFunction(_client, fn, body);

  @override
  Future<FeedbackSummary> feedbackReceived() async {
    final rows = await _client
        .from('peer_ratings')
        .select('grammar, discourse, pronunciation, interaction')
        .eq('ratee_id', _me)
        .order('created_at', ascending: false)
        .limit(50);
    return FeedbackSummary.of([for (final row in rows) PeerRating.fromRow(row)]);
  }

  @override
  Future<int> examsDone() async {
    final response =
        await _client.from('exam_history').select('session_id').eq('user_id', _me).eq('completed', true).count(sb.CountOption.exact);
    return response.count;
  }

  @override
  Future<List<DateTime>> finishedExamTimes({required DateTime since}) async {
    final rows = await _client
        .from('exam_history')
        .select('started_at')
        .eq('user_id', _me)
        .eq('completed', true)
        .gte('started_at', since.toUtc().toIso8601String());
    return [for (final row in rows) DateTime.parse(row['started_at'] as String)];
  }

  @override
  Future<List<RecordingItem>> recordings() async {
    final rows = [
      for (final row in await _client
          .from('exam_sessions')
          .select('id, level, user_a, user_b, exam_started_at, ended_at, recording_expires_at')
          .gt('recording_expires_at', isoUtc(DateTime.now()))
          .order('recording_expires_at', ascending: false)
          .limit(maxRecordingsListed))
        if (row['exam_started_at'] != null) row,
    ];
    String? partnerOf(Map<String, dynamic> row) => row['user_a'] == _me ? row['user_b'] as String? : row['user_a'] as String?;
    // Every partner's name in one read, not one query per recording. The names
    // are a nicety: if they fail, the recordings still show ("a partner").
    var people = const <String, PublicProfile>{};
    try {
      people = await fetchPublicProfiles(_client, rows.map(partnerOf));
    } catch (_) {}
    return [
      for (final row in rows)
        RecordingItem(
          sessionId: row['id'] as String,
          level: LevelCode.parse(row['level'] as String),
          partnerId: partnerOf(row),
          partnerName: people[partnerOf(row)]?.username,
          startedAt: DateTime.parse(row['exam_started_at'] as String),
          duration: rowDate(row, 'ended_at')?.difference(DateTime.parse(row['exam_started_at'] as String)) ?? Duration.zero,
          expiresAt: DateTime.parse(row['recording_expires_at'] as String),
        ),
    ];
  }

  @override
  Future<Entitlement?> entitlement() async {
    final row =
        await _client.from('entitlements').select('subscription_status, current_period_end, trial_used_at, plan').eq('user_id', _me).maybeSingle();
    if (row == null) return null;
    return Entitlement(
      status: row['subscription_status'] as String?,
      periodEnd: rowDate(row, 'current_period_end'),
      trialUsedAt: rowDate(row, 'trial_used_at'),
      plan: row['plan'] as String? ?? 'standard',
    );
  }

  @override
  Future<void> updateProfile({required String username, required List<String> languages, required Level targetLevel}) async {
    try {
      await _client.from('profiles').update({'username': username, 'languages': languages, 'target_level': targetLevel.code}).eq('id', _me);
      publicProfileCache.forget(_me);
    } on sb.PostgrestException catch (e) {
      throw AppFailure(e.code == pgUniqueViolation ? 'username_taken' : serverErrorCode);
    }
  }

  @override
  Future<void> setAnalyticsOptOut(bool optOut) async {
    await _client.from('profiles_private').update({'analytics_opt_out': optOut}).eq('id', _me);
  }

  @override
  Future<String> recordingUrl(String sessionId) async =>
      (await _invoke('media-view-url', {'kind': 'recording', 'sessionId': sessionId}))['url'] as String;

  @override
  Future<void> requestDataExport() => _invoke('account-export', const {});

  @override
  Future<void> deleteAccount({String? password, required String phrase}) async {
    final me = SupabaseAuthRepository.map(_client.auth.currentUser);
    if (me == null) throw const AppFailure(serverErrorCode);
    final appleCode = await _reauthenticate(me, password);
    // The provider sheet may sign in ANOTHER account (a second Google account
    // on the phone): never delete whoever happens to be signed in now.
    if (_client.auth.currentUser?.id != me.id) throw const AppFailure('reauth_mismatch');
    await _invoke('account-delete', {'confirmation': phrase, 'appleAuthorizationCode': ?appleCode});
    // The user no longer exists: a failing remote sign-out still clears the local session.
    try {
      await _client.auth.signOut();
    } catch (_) {}
  }

  /// Signs [me] in again with their own method, so the session is fresh.
  ///
  /// Returns Apple's one-time authorization code for an Apple account (the
  /// server revokes the Apple token with it), `null` otherwise.
  ///
  /// Throws an [AppFailure]: `invalid_credentials` for a missing or wrong
  /// [password], `reauth_unavailable` when this build lacks the provider, or
  /// the provider's own code (`sign_in_cancelled`…).
  Future<String?> _reauthenticate(AuthUser me, String? password) async {
    switch (me.method) {
      case SignInMethod.email:
        if (me.email == null || password == null || password.isEmpty) throw const AppFailure('invalid_credentials');
        try {
          await _client.auth.signInWithPassword(email: me.email!, password: password);
        } on sb.AuthException {
          throw const AppFailure('invalid_credentials');
        }
        return null;
      case SignInMethod.google:
        if (!_oauth.googleAvailable) throw const AppFailure('reauth_unavailable');
        await _oauth.google();
        return null;
      case SignInMethod.apple:
        if (!_oauth.appleAvailable) throw const AppFailure('reauth_unavailable');
        return _oauth.apple();
    }
  }
}

/// The account repository; null in offline mode (no backend configured).
final accountRepositoryProvider = Provider<AccountRepository?>((ref) {
  final oauth = ref.watch(oauthSignInProvider);
  return oauth != null ? SupabaseAccountRepository(sb.Supabase.instance.client, oauth) : null;
});
