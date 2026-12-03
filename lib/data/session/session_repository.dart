// Live exam session: the server is the authority (CLAUDE.md §6). The app reads
// the row through RLS + Realtime and acts through `session-actions`.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/exam/models.dart';
import '../../domain/exam/timeline.dart';
import '../../domain/feedback/peer_rating.dart';
import '../profile/public_profiles.dart';
import '../realtime/private_watch.dart';
import '../remote/server_calls.dart';

/// One `exam_sessions` row, as the participants may read it.
class SessionRow {
  /// A session row; the flags default to off.
  const SessionRow({
    required this.id,
    required this.level,
    required this.examId,
    required this.userA,
    required this.userB,
    required this.state,
    this.lobbyDeadline,
    this.readyA = false,
    this.readyB = false,
    this.preloadedA = false,
    this.preloadedB = false,
    this.recordingA = false,
    this.recordingB = false,
    this.examStartedAt,
    this.abortedBy,
    this.abortReason,
    this.schedule,
    this.feedbackEndsAt,
    this.leaderId,
    this.proA = false,
    this.proB = false,
    this.pausedAt,
    this.pauseReason,
    this.controlVersion = 0,
    this.lastControl,
  });

  /// The session id.
  final String id;

  /// The exam level.
  final Level level;

  /// The exam the server picked.
  final String examId;

  /// Candidate A; null when the seat is empty (account deleted).
  final String? userA;

  /// Candidate B; null when the seat is empty (account deleted).
  final String? userB;

  /// Where the session is in its state machine.
  final SessionState state;

  /// When the lobby starts part 1 on its own.
  final DateTime? lobbyDeadline;

  /// Each candidate's lobby flags: "Ready", content preloaded, recording switch on.
  final bool readyA, readyB, preloadedA, preloadedB, recordingA, recordingB;

  /// When part 1 started (the zero of the timeline).
  final DateTime? examStartedAt;

  /// Who left, when the session was aborted by a participant.
  final String? abortedBy;

  /// Why it was aborted (`left`, `content_missing`…).
  final String? abortReason;

  /// The session's own timeline: the leader may have changed durations (D-039).
  final Map<String, Object?>? schedule;

  /// When the feedback call ends.
  final DateTime? feedbackEndsAt;

  /// Pro exam control (D-038): who leads.
  final String? leaderId;

  /// Whether each candidate has the Pro plan.
  final bool proA, proB;

  /// When the leader paused the exam; null while it runs.
  final DateTime? pausedAt;

  /// Why it is paused, as the server recorded it.
  final String? pauseReason;

  /// Bumped by every control op; a stale one is refused (`stale_control`).
  final int controlVersion;

  /// {op, by, at, args}: the last thing the leader did (for the toast).
  final Map<String, Object?>? lastControl;

  /// Whether candidate [role] has the Pro plan (exam control, D-039).
  bool proOf(Role role) => role == Role.a ? proA : proB;

  /// The role of [userId] in this session, or null when they are not in it.
  Role? roleOf(String userId) => userId == userA ? Role.a : (userId == userB ? Role.b : null);
  /// The user in role [role]; null when that seat is empty (account deleted).
  String? userOf(Role role) => role == Role.a ? userA : userB;
  /// Whether candidate [role] pressed "Ready" in the lobby.
  bool readyOf(Role role) => role == Role.a ? readyA : readyB;
  /// Whether candidate [role] turned the recording switch on.
  bool recordingOf(Role role) => role == Role.a ? recordingA : recordingB;

  /// Parses an `exam_sessions` row read with the participant's columns.
  factory SessionRow.fromJson(Map<String, dynamic> row) => SessionRow(
        id: row['id'] as String,
        level: LevelCode.parse(row['level'] as String),
        examId: row['exam_id'] as String,
        userA: row['user_a'] as String?,
        userB: row['user_b'] as String?,
        state: SessionState.values.byName(row['state'] as String),
        lobbyDeadline: rowDate(row, 'lobby_deadline'),
        readyA: row['ready_a'] as bool? ?? false,
        readyB: row['ready_b'] as bool? ?? false,
        preloadedA: row['preloaded_a'] as bool? ?? false,
        preloadedB: row['preloaded_b'] as bool? ?? false,
        recordingA: row['recording_consent_a'] as bool? ?? false,
        recordingB: row['recording_consent_b'] as bool? ?? false,
        examStartedAt: rowDate(row, 'exam_started_at'),
        abortedBy: row['aborted_by'] as String?,
        abortReason: row['abort_reason'] as String?,
        schedule: (row['schedule'] as Map?)?.cast<String, Object?>(),
        feedbackEndsAt: rowDate(row, 'feedback_ends_at'),
        leaderId: row['leader_id'] as String?,
        proA: row['pro_a'] as bool? ?? false,
        proB: row['pro_b'] as bool? ?? false,
        pausedAt: rowDate(row, 'paused_at'),
        pauseReason: row['pause_reason'] as String?,
        controlVersion: row['control_version'] as int? ?? 0,
        lastControl: (row['last_control'] as Map?)?.cast<String, Object?>(),
      );
}

/// What joining a session returns: the LiveKit [token] and [url], my [role]
/// and the server clock at that moment.
class JoinResult {
  /// What `session-actions` `join` answered.
  const JoinResult({required this.token, required this.url, required this.role, required this.serverNow});

  /// The LiveKit participant token (2 h).
  final String token;

  /// The LiveKit server (wss://).
  final String url;

  /// My seat in the session.
  final Role role;

  /// The server clock when it answered.
  final DateTime serverNow;
}

/// A live exam session (CLAUDE.md §6): the server decides, the app reads the row
/// and asks through `session-actions`. Failures are thrown as [AppFailure].
abstract class SessionRepository {
  /// The session row, live.
  Stream<SessionRow> watch(String sessionId);
  /// [contentVersion] = this build's content, so the leader never switches
  /// to an exam this phone does not have (D-040).
  Future<JoinResult> join(String sessionId, {int? contentVersion});
  /// The caller's exam still running (lobby to feedback), if any.
  Future<String?> activeSession();
  /// Asks the server to advance the session; returns the server clock.
  Future<DateTime> tick(String sessionId);
  /// Sets one of my lobby flags (`ready`, `preloaded`, `recording`).
  Future<void> setFlag(String sessionId, String flag, bool value);
  /// Leaves the session; it ends as aborted for both. [reason] is `left` or
  /// `content_missing`.
  Future<void> abort(String sessionId, {String reason = 'left'});

  /// Debug builds only: jump to the next boundary of the exam (D-031).
  Future<void> skip(String sessionId);

  /// "Done" (D-083): ends my own speaking window in [segment] (the index this
  /// phone saw) and moves the exam to the next question.
  Future<void> finishTurn(String sessionId, int segment);

  /// Pro exam control (D-039). [expectedVersion] = the control_version this
  /// phone saw; the server refuses a stale one (`stale_control`).
  Future<void> control(String sessionId, {required String op, Map<String, Object?> args, required int expectedVersion});
  /// The partner's public profile, or null when the account is gone.
  Future<PublicProfile?> publicProfile(String userId);

  /// The private feedback rubric for the partner (D-042); upserts.
  Future<void> rate(String sessionId, PeerRating rating);

  /// Moderation evidence (D-051): speaking time per stretch (1-20 windows,
  /// `TalkWindow.toJson`) and the user's own mute. Stored, never acted on yet.
  Future<void> talkStats(String sessionId, List<Map<String, Object?>> windows);
  /// Logs that I muted or unmuted myself (moderation evidence, D-051).
  Future<void> logSelfMute(String sessionId, bool muted);
}

/// [SessionRepository] on Supabase.
class SupabaseSessionRepository implements SessionRepository {
  /// The repository on [_client].
  SupabaseSessionRepository(this._client);
  final sb.SupabaseClient _client;

  /// No exam lasts longer (lobby + parts + feedback, as the 2 h LiveKit token).
  static const _activeSessionWindow = Duration(hours: 2);

  /// Calls `session-actions` with [body]; throws an [AppFailure] with its code.
  Future<Map<String, dynamic>> _call(Map<String, Object?> body) => invokeFunction(_client, 'session-actions', body);

  /// The server clock carried by the `tick` of an answer.
  static DateTime _serverNow(Map<String, dynamic> body) =>
      DateTime.parse(((body['tick'] as Map)['server_now']) as String);

  /// Only the columns `authenticated` may read (column grants, vault ADR 0038).
  /// `.stream()` selects `*` and is refused because recording_key stays private.
  static const _columns = 'id, level, exam_id, user_a, user_b, state, lobby_deadline, ready_a, ready_b, '
      'preloaded_a, preloaded_b, recording_consent_a, recording_consent_b, exam_started_at, aborted_by, abort_reason, '
      'schedule, feedback_ends_at, leader_id, pro_a, pro_b, paused_at, pause_reason, control_version, last_control';

  /// Reads the session row, or null when RLS does not show it to me.
  Future<SessionRow?> _fetch(String sessionId) async {
    final row = await _client.from('exam_sessions').select(_columns).eq('id', sessionId).maybeSingle();
    return row == null ? null : SessionRow.fromJson(row);
  }

  /// Realtime only says "this row changed"; the row is re-read by columns, so
  /// the change payload is never trusted for content.
  @override
  Stream<SessionRow> watch(String sessionId) => watchPrivate(
        _client,
        topic: 'exam_session:$sessionId',
        table: 'exam_sessions',
        column: 'id',
        value: sessionId,
        event: sb.PostgresChangeEvent.update,
        fetch: () => _fetch(sessionId),
      );

  @override
  Future<JoinResult> join(String sessionId, {int? contentVersion}) async {
    final answer = await _call({'action': 'join', 'sessionId': sessionId, 'contentVersion': ?contentVersion});
    return JoinResult(
      token: answer['token'] as String,
      url: answer['url'] as String,
      role: answer['role'] == 'A' ? Role.a : Role.b,
      serverNow: _serverNow(answer),
    );
  }

  @override
  Future<String?> activeSession() async {
    // RLS only shows the caller's sessions; a recent bound skips any row a
    // missed abort could have left open.
    final since = isoUtc(DateTime.now().subtract(_activeSessionWindow));
    final row = await _client
        .from('exam_sessions')
        .select('id')
        .not('state', 'in', '(ended,aborted)')
        .gte('created_at', since)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row?['id'] as String?;
  }

  @override
  Future<DateTime> tick(String sessionId) async => _serverNow(await _call({'action': 'tick', 'sessionId': sessionId}));

  @override
  Future<void> setFlag(String sessionId, String flag, bool value) =>
      _call({'action': 'flag', 'sessionId': sessionId, 'flag': flag, 'value': value});

  @override
  Future<void> abort(String sessionId, {String reason = 'left'}) =>
      _call({'action': 'abort', 'sessionId': sessionId, 'reason': reason});

  @override
  Future<void> skip(String sessionId) => _call({'action': 'skip', 'sessionId': sessionId});

  @override
  Future<void> finishTurn(String sessionId, int segment) =>
      _call({'action': 'finish_turn', 'sessionId': sessionId, 'segment': segment});

  @override
  Future<void> talkStats(String sessionId, List<Map<String, Object?>> windows) =>
      _call({'action': 'talk_stats', 'sessionId': sessionId, 'windows': windows});

  @override
  Future<void> logSelfMute(String sessionId, bool muted) =>
      _call({'action': 'self_mute', 'sessionId': sessionId, 'muted': muted});

  @override
  Future<void> control(String sessionId, {required String op, Map<String, Object?> args = const {}, required int expectedVersion}) =>
      _call({
        'action': 'control',
        'sessionId': sessionId,
        'expectedVersion': expectedVersion,
        'control': {'op': op, if (args.isNotEmpty) 'args': args},
      });

  @override
  Future<void> rate(String sessionId, PeerRating rating) async {
    await callRpc(_client, 'rate_partner', {
      'p_session': sessionId,
      for (final MapEntry(:key, :value) in rating.toRow().entries) 'p_$key': value,
    });
  }

  @override
  Future<PublicProfile?> publicProfile(String userId) async {
    return (await fetchPublicProfiles(_client, [userId]))[userId];
  }
}

/// The session repository; null in offline mode.
final sessionRepositoryProvider = Provider<SessionRepository?>((ref) => withBackend(SupabaseSessionRepository.new));

/// Checked when the home screen opens: a failure only means no resume.
final activeSessionProvider = FutureProvider.autoDispose<String?>((ref) async {
  final repo = ref.watch(sessionRepositoryProvider);
  if (repo == null) return null;
  try {
    return await repo.activeSession();
  } catch (_) {
    return null;
  }
});
