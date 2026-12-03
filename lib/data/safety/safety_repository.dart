// Reporting and blocking (D-044): what both stores require in an app where
// strangers talk. Everything goes through SQL functions that check the caller.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../remote/server_calls.dart';

/// Why someone is reported. The last five are only valid with a session (D-051).
enum ReportReason {
  harassment, sexual, hate, spam, minorSafety, noShow, other,
  // Sabotaging the exam (D-051): only with a session, which the server checks.
  silent, mocking, noise, quit, controlAbuse,
}

/// Where the report was made from.
enum ReportContext { chat, lobby, exam, feedback, offer, profile }

/// The value the server stores for each [ReportReason].
extension ReportReasonWire on ReportReason {
  /// The snake_case code of this reason.
  String get wire => switch (this) {
        ReportReason.minorSafety => 'minor_safety',
        ReportReason.noShow => 'no_show',
        ReportReason.controlAbuse => 'control_abuse',
        _ => name,
      };
}

/// Reporting and blocking (D-044). The server checks the caller in every call.
abstract class SafetyRepository {
  /// Reports [userId]. [sessionId] or [chatId] say what it is about. Throws an
  /// [AppFailure] `rate_limited` or `bad_user`.
  Future<void> report(String userId, ReportReason reason, {String? details, required ReportContext context, String? sessionId, String? chatId});
  /// Blocks [userId]: we no longer see each other's offers nor get matched.
  Future<void> block(String userId);
  /// Unblocks [userId].
  Future<void> unblock(String userId);

  /// The people I have blocked, newest first.
  Future<List<String>> blocked();
}

/// [SafetyRepository] on the SQL functions report_user, block_user and unblock_user.
class SupabaseSafetyRepository implements SafetyRepository {
  /// The repository on [_client].
  SupabaseSafetyRepository(this._client);
  final sb.SupabaseClient _client;

  /// Calls the SQL function [fn]; throws an [AppFailure] with its code.
  Future<void> _rpc(String fn, Map<String, Object?> params) => callRpc(_client, fn, params);

  @override
  Future<void> report(String userId, ReportReason reason, {String? details, required ReportContext context, String? sessionId, String? chatId}) =>
      _rpc('report_user', {
        'p_user': userId,
        'p_reason': reason.wire,
        'p_details': details,
        'p_context': context.name,
        'p_session': sessionId,
        'p_chat': chatId,
      });

  @override
  Future<void> block(String userId) => _rpc('block_user', {'p_user': userId});

  @override
  Future<void> unblock(String userId) => _rpc('unblock_user', {'p_user': userId});

  @override
  Future<List<String>> blocked() async {
    final rows = await _client.from('user_blocks').select('blocked_id, created_at').order('created_at', ascending: false);
    return [for (final row in rows) row['blocked_id'] as String];
  }
}

/// The safety repository; null in offline mode.
final safetyRepositoryProvider = Provider<SafetyRepository?>((ref) => withBackend(SupabaseSafetyRepository.new));

/// The people I have blocked (empty offline).
final blockedUsersProvider = FutureProvider.autoDispose<List<String>>((ref) async => await ref.watch(safetyRepositoryProvider)?.blocked() ?? const []);
