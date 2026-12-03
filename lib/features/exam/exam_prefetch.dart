// Downloads the exams the server is about to pick for me, before any match
// (D-080), so the lobby finds the reader audio and the photos already on disk.
//
// It works because the pick is predictable: private.pick_exam takes the exam
// neither partner has done, or else the one used longest ago, and breaks ties
// on the catalog order; the voice comes from the exam id (voiceForExam). The
// partner's history is unknown here, so the guess can miss: then the lobby
// downloads as before. Files already on disk cost nothing (R2ReaderAudio).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/exam/models.dart';
import 'reader_player.dart';
import '../../data/remote/server_calls.dart';
import '../../data/content/content_repository.dart';

/// How many upcoming exams to keep on the phone (~0.7 MB each with photos).
const prefetchExamCount = 2;

/// The exams of [level] that pick_exam would give me with a partner who has
/// done none of them, best guess first: never done by me ([lastUsed] has no
/// entry), then the one I used longest ago, then catalog order (exam id).
List<ContentIndexEntry> nextExamsFor(
  ContentIndex index,
  Level level,
  Map<String, DateTime> lastUsed, {
  int count = prefetchExamCount,
}) {
  final ofLevel = index.exams.where((entry) => entry.level == level).toList()
    ..sort((a, b) {
      final usedA = lastUsed[a.id];
      final usedB = lastUsed[b.id];
      if (usedA != usedB) {
        if (usedA == null) return -1;
        if (usedB == null) return 1;
        final byUse = usedA.compareTo(usedB);
        if (byUse != 0) return byUse;
      }
      return a.id.compareTo(b.id);
    });
  return ofLevel.take(count).toList();
}

/// When I last started each exam (my rows of `exam_history`, RLS: own only).
Future<Map<String, DateTime>> myExamHistory(sb.SupabaseClient client, String me) async {
  final rows = await client.from('exam_history').select('exam_id, started_at').eq('user_id', me);
  final out = <String, DateTime>{};
  for (final row in rows) {
    final id = row['exam_id'] as String;
    final at = DateTime.parse(row['started_at'] as String);
    final known = out[id];
    if (known == null || at.isAfter(known)) out[id] = at;
  }
  return out;
}

/// Downloads my next exams at [level] in the background. Watched by Home, so it
/// runs again each time Home comes back (after a session the next exam
/// changes). Never throws: a failed prefetch only means the lobby downloads.
final examPrefetchProvider = FutureProvider.autoDispose.family<void, Level>((ref, level) async {
  final audio = ref.watch(readerAudioProvider);
  final client = withBackend((client) => client);
  final me = client?.auth.currentUser?.id;
  if (audio == null || client == null || me == null) return;
  try {
    final repo = ref.read(contentRepositoryProvider);
    final index = await ref.read(contentIndexProvider.future);
    if (index.voices.isEmpty) return;
    final history = await myExamHistory(client, me);
    for (final entry in nextExamsFor(index, level, history)) {
      final exam = await repo.exam(level, entry.id);
      if (exam != null) await audio.prepare(exam, voiceForExam(exam.id, index.voices));
    }
  } catch (_) {
    // Offline or a server hiccup: the lobby still downloads what it needs.
  }
});
