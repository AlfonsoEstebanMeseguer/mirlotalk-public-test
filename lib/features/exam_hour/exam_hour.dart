// The daily exam hour (D-089, docs/plans/2026-11-29-hora-del-examen.md): one
// window a day when everyone is invited to search at once, so live matching
// finds a partner. The server owns the window (app_config.exam_hour) and hands
// out instants through exam_hour(); how many are searching comes from
// live_activity(). Both are PostgREST calls, not Edge Functions (D-088).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/features.dart';
import '../../data/remote/server_calls.dart';
import '../../domain/exam/models.dart';

/// Inside the hour the search prompt waits longer: a partner is likely to come.
const examHourPromptAfter = Duration(seconds: 60);

/// How often the live count is read while someone looks at it.
const liveCountEvery = Duration(seconds: 15);

/// "N people taking the exam now" is shown only from this many: a "0" puts
/// people off.
const liveCountMin = 2;

/// The current or next exam hour, as the server computed it.
class ExamHour {
  /// A window from [startsAt] to [endsAt]; [upcoming] are the next starts.
  const ExamHour({required this.startsAt, required this.endsAt, this.upcoming = const [], this.clockOffset = Duration.zero});

  /// The `exam_hour()` answer read at [deviceNow]; null when it is switched off
  /// or malformed.
  static ExamHour? fromJson(Map<String, dynamic>? json, DateTime deviceNow) {
    if (json == null || json['enabled'] != true) return null;
    final starts = DateTime.tryParse(json['starts_at'] as String? ?? '');
    final ends = DateTime.tryParse(json['ends_at'] as String? ?? '');
    final server = DateTime.tryParse(json['server_now'] as String? ?? '');
    if (starts == null || ends == null) return null;
    return ExamHour(
      startsAt: starts.toUtc(),
      endsAt: ends.toUtc(),
      upcoming: [
        for (final value in (json['upcoming'] as List<dynamic>? ?? const []))
          if (DateTime.tryParse(value as String) case final DateTime at) at.toUtc(),
      ],
      clockOffset: server == null ? Duration.zero : server.difference(deviceNow),
    );
  }

  /// The current window's start, or the next one's.
  final DateTime startsAt;

  /// When that window closes.
  final DateTime endsAt;

  /// The next starts after now (up to 7), for the phone's reminders.
  final List<DateTime> upcoming;

  /// Server clock minus the phone's, so a phone set wrong does not open the
  /// hour early.
  final Duration clockOffset;

  /// The server's time when the phone reads [deviceNow].
  DateTime serverNow(DateTime deviceNow) => deviceNow.add(clockOffset);

  /// Whether the window is open at [deviceNow].
  bool activeAt(DateTime deviceNow) {
    final now = serverNow(deviceNow);
    return !now.isBefore(startsAt) && now.isBefore(endsAt);
  }

  /// Time until the window opens (zero once open).
  Duration untilStart(DateTime deviceNow) => _positive(startsAt.difference(serverNow(deviceNow)));

  /// Time until the window closes.
  Duration untilEnd(DateTime deviceNow) => _positive(endsAt.difference(serverNow(deviceNow)));

  /// The next instant this answer goes stale: the start, or the end once open.
  DateTime nextChange(DateTime deviceNow) => activeAt(deviceNow) || !serverNow(deviceNow).isBefore(startsAt) ? endsAt : startsAt;

  static Duration _positive(Duration d) => d.isNegative ? Duration.zero : d;
}

/// The clock of the exam hour; tests replace it.
final examHourClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// Reads `exam_hour()`; null without backend. Tests replace it.
final examHourFetchProvider = Provider<Future<Map<String, dynamic>?> Function()?>(
  (_) => withBackend((client) => () async => ((await client.rpc('exam_hour')) as Map).cast<String, dynamic>()),
);

/// Reads `live_activity()`; null without backend. Tests replace it.
final liveActivityFetchProvider = Provider<Future<Map<String, dynamic>> Function()?>(
  (_) => withBackend((client) => () async => ((await client.rpc('live_activity')) as Map).cast<String, dynamic>()),
);

/// The exam hour: read once, then again when it opens and when it closes.
/// Null when switched off (here or on the server), offline, or on error.
class ExamHourController extends AsyncNotifier<ExamHour?> {
  Timer? _refresh;

  @override
  Future<ExamHour?> build() async {
    ref.onDispose(() => _refresh?.cancel());
    final fetch = ref.watch(examHourFetchProvider);
    if (!Features.examHour || fetch == null) return null;
    final clock = ref.read(examHourClockProvider);
    ExamHour? hour;
    try {
      hour = ExamHour.fromJson(await fetch(), clock());
    } catch (_) {
      return null; // no card is better than a wrong one
    }
    if (hour != null) {
      final wait = hour.nextChange(clock()).difference(hour.serverNow(clock())) + const Duration(seconds: 1);
      _refresh?.cancel();
      _refresh = Timer(wait.isNegative ? const Duration(seconds: 1) : wait, ref.invalidateSelf);
    }
    return hour;
  }
}

/// The app-wide exam hour.
final examHourProvider = AsyncNotifierProvider<ExamHourController, ExamHour?>(ExamHourController.new);

/// Whether the exam hour is open right now (false while loading).
bool examHourOpen(Ref ref) {
  final hour = ref.read(examHourProvider).value;
  return hour != null && hour.activeAt(ref.read(examHourClockProvider)());
}

/// What is going on right now, from `live_activity()` (aggregate counts only,
/// D-032). Two people of the same level are matched at once, so the queue of a
/// level holds 0 or 1: [waiting] says whether someone is waiting right now
/// (joining means an instant partner). [inExam] is how many people are taking
/// an exam.
class LiveActivity {
  const LiveActivity({required this.waiting, required this.inExam});

  /// The `live_activity()` answer for [level].
  factory LiveActivity.fromJson(Map<String, dynamic> json, Level level) => LiveActivity(
        waiting: ((json['searching'] as Map?)?[level.code] as num?)?.toInt() ?? 0,
        inExam: 2 * ((json['in_exam'] as num?)?.toInt() ?? 0), // sessions -> people
      );

  /// Searching at this level right now (heartbeat in the last 25 s).
  final int waiting;

  /// People in an exam session now (two per session).
  final int inExam;
}

/// [LiveActivity] for [Level], read every [liveCountEvery] while someone
/// listens (Mirlo and the search screen, during the hour only). Null when unknown.
final liveActivityProvider = StreamProvider.autoDispose.family<LiveActivity?, Level>((ref, level) {
  final fetch = ref.watch(liveActivityFetchProvider);
  if (fetch == null) return Stream.value(null);
  final out = StreamController<LiveActivity?>();
  Future<void> read() async {
    try {
      final live = LiveActivity.fromJson(await fetch(), level);
      if (!out.isClosed) out.add(live);
    } catch (_) {
      // A blip: keep the last value until the next read.
    }
  }

  read();
  final timer = Timer.periodic(liveCountEvery, (_) => read());
  ref.onDispose(() {
    timer.cancel();
    out.close();
  });
  return out.stream;
});
