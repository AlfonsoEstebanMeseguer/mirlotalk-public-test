// Live search, app-wide: it keeps searching while the user looks at the Agenda
// ("We'll keep searching meanwhile"). Heartbeat every 10 s (D-009);
// the 15 s prompt appears only if the user has no open meeting (CLAUDE.md §7).
// During the exam hour (D-089) the prompt waits 60 s: a partner is likely to come.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/content/content_repository.dart';
import '../../data/matchmaking/matchmaking_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../../core/telemetry/telemetry.dart';
import '../exam_hour/exam_hour.dart';

/// The state of the live search.
class MatchState {
  const MatchState({
    this.searching = false,
    this.level,
    this.startedAt,
    this.matchedSessionId,
    this.showPrompt = false,
    this.promptDismissed = false,
    this.hasOpenMeeting = false,
    this.inExamHour = false,
    this.error,
  });

  final bool searching;
  final Level? level;
  final DateTime? startedAt;
  final String? matchedSessionId;
  final bool showPrompt;
  final bool promptDismissed;
  final bool hasOpenMeeting;

  /// The search started during the exam hour (D-089).
  final bool inExamHour;
  final String? error;

  /// A copy with the given fields changed.
  MatchState copyWith({
    bool? searching,
    Level? level,
    DateTime? startedAt,
    String? matchedSessionId,
    bool? showPrompt,
    bool? promptDismissed,
    bool? hasOpenMeeting,
    String? error,
  }) =>
      MatchState(
        searching: searching ?? this.searching,
        level: level ?? this.level,
        startedAt: startedAt ?? this.startedAt,
        matchedSessionId: matchedSessionId ?? this.matchedSessionId,
        showPrompt: showPrompt ?? this.showPrompt,
        promptDismissed: promptDismissed ?? this.promptDismissed,
        hasOpenMeeting: hasOpenMeeting ?? this.hasOpenMeeting,
        inExamHour: inExamHour,
        error: error,
      );
}

/// The live search (see the file header). One per app, so it survives leaving
/// the search screen.
class MatchmakingController extends Notifier<MatchState> {
  static const heartbeat = Duration(seconds: 10);
  static const promptAfter = Duration(seconds: 15);

  Timer? _beat;
  Timer? _prompt;
  /// The clock; tests replace it.
  DateTime Function() now = DateTime.now;

  @override
  MatchState build() {
    ref.onDispose(_stopTimers);
    return const MatchState();
  }

  MatchmakingRepository? get _repo => ref.read(matchmakingRepositoryProvider);

  /// Starts searching at [level]: joins the queue now and again every
  /// [heartbeat] until matched or cancelled. Does nothing if already searching.
  Future<void> start(Level level) async {
    if (state.searching) return;
    final inExamHour = examHourOpen(ref);
    state = MatchState(searching: true, level: level, startedAt: now(), inExamHour: inExamHour);
    Telemetry.instance.track(AppEvent.matchmakingStarted, properties: {'level': level.code, 'in_exam_hour': inExamHour});
    _beat = Timer.periodic(heartbeat, (_) => _enqueue());
    _prompt = Timer(inExamHour ? examHourPromptAfter : promptAfter, _maybePrompt);
    await _enqueue();
  }

  /// One heartbeat: joins (or stays in) the queue. A match stops the search; a
  /// business error stops it with the code; a network blip waits for the next beat.
  Future<void> _enqueue() async {
    final repo = _repo;
    final level = state.level;
    if (repo == null || level == null || !state.searching) return;
    try {
      final version = (await ref.read(contentIndexProvider.future)).version;
      final result = await repo.enqueue(level, version);
      if (!state.searching) return;
      if (result.matchedSessionId != null) {
        _stopTimers();
        state = state.copyWith(searching: false, matchedSessionId: result.matchedSessionId, showPrompt: false);
      } else {
        state = state.copyWith(hasOpenMeeting: result.hasOpenMeeting);
      }
    } on AppFailure catch (e) {
      _stopTimers();
      state = state.copyWith(searching: false, error: e.code);
    } catch (_) {
      // Network blip: the next heartbeat retries; the server forgets us after 25 s.
    }
  }

  /// After 15 s (60 s in the exam hour) without a match: offers to book a meeting, unless I already
  /// have one or said no (CLAUDE.md §7).
  void _maybePrompt() {
    if (state.searching && !state.hasOpenMeeting && !state.promptDismissed) {
      state = state.copyWith(showPrompt: true);
      Telemetry.instance.track(AppEvent.matchmakingPromptShown);
    }
  }

  /// Hides the 15 s prompt for the rest of this search.
  void dismissPrompt() => state = state.copyWith(showPrompt: false, promptDismissed: true);

  /// Stops searching and leaves the queue. A failure to leave is ignored: the
  /// server drops a queue entry without heartbeats anyway.
  Future<void> cancel() async {
    _stopTimers();
    state = const MatchState();
    await _repo?.cancel().catchError((Object _) {});
  }

  /// The session screen took over.
  void consumeMatch() => state = const MatchState();

  void _stopTimers() {
    _beat?.cancel();
    _prompt?.cancel();
  }
}

/// The app-wide live search.
final matchmakingProvider = NotifierProvider<MatchmakingController, MatchState>(MatchmakingController.new);
