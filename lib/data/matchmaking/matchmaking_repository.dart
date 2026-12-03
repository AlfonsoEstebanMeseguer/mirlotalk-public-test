import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/exam/models.dart';
import '../remote/server_calls.dart';

/// The answer to joining the live queue.
class EnqueueResult {
  /// What the server answered.
  const EnqueueResult({required this.matchedSessionId, required this.hasOpenMeeting});

  /// The new session when a partner was found; null while still queued.
  final String? matchedSessionId;

  /// Whether I already have a meeting booked (the 15 s prompt is then not shown).
  final bool hasOpenMeeting;
}

/// The live queue (CLAUDE.md §7). The server pairs atomically, FIFO by exact level.
abstract class MatchmakingRepository {
  /// Joins the queue at [level]. [contentVersion] keeps the server from picking an
  /// exam this build lacks. Throws an [AppFailure] (`not_eligible`, `banned`, …).
  Future<EnqueueResult> enqueue(Level level, int contentVersion);
  /// Leaves the queue. Leaving when not queued is not an error.
  Future<void> cancel();
}

/// [MatchmakingRepository] on the `matchmaking` Edge Function.
class SupabaseMatchmakingRepository implements MatchmakingRepository {
  /// The repository on [_client].
  SupabaseMatchmakingRepository(this._client);
  final sb.SupabaseClient _client;

  /// Calls `matchmaking` with [body]; throws an [AppFailure] with its code.
  Future<Map<String, dynamic>> _call(Map<String, Object?> body) => invokeFunction(_client, 'matchmaking', body);

  @override
  Future<EnqueueResult> enqueue(Level level, int contentVersion) async {
    final answer = await _call({'action': 'enqueue', 'level': level.code, 'contentVersion': contentVersion});
    return EnqueueResult(
      matchedSessionId: answer['status'] == 'matched' ? answer['session_id'] as String? : null,
      hasOpenMeeting: answer['hasOpenMeeting'] as bool? ?? false,
    );
  }

  @override
  Future<void> cancel() => _call({'action': 'cancel'});
}

/// The matchmaking repository; null in offline mode.
final matchmakingRepositoryProvider = Provider<MatchmakingRepository?>((ref) => withBackend(SupabaseMatchmakingRepository.new));
