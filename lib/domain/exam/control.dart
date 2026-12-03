// Pro exam controls (DECISIONS D-039): pure, no Flutter, no clock of its own.
// The SQL twin is svc_session_control; both are pinned by
// content/fixtures/control-golden.json (test/domain/control_golden_test.dart).
//
// The rule stays "the exam is a function of the clock": pausing freezes the
// clock, jumping moves startedAt, changing minutes rewrites the session's own
// timeline (never the catalog).
import 'timeline.dart';

/// The shortest speaking window the leader may set.
const minSpeakMs = 10 * 1000;

/// The longest speaking window the leader may set.
const maxSpeakMs = 15 * 60 * 1000;

/// The longest the feedback may be stretched to.
const maxFeedbackMs = 20 * 60 * 1000;

/// Lead before the new exam starts once both phones have its material.
const switchLeadMs = 3000;

/// The only steps [Extend] accepts (the server checks the same list).
const allowedExtendMs = {-30000, 30000, 60000, 120000};

/// The feedback may never be shortened to end sooner than this from now.
const _minFeedbackLeftMs = 5000;

/// A shrunk running window must still last at least this long from now.
const _minRunningWindowLeftMs = 1000;

/// `pause_reason` while the leader has paused the exam.
const pausedByLeader = 'leader';

/// `pause_reason` while both phones load the exam the leader switched to.
const pausedForSwitch = 'switching';

/// A control the rules refuse; [code] matches the server's error code.
class ControlError implements Exception {
  /// A refusal with the server's [code].
  const ControlError(this.code);

  /// The error code (`not_paused`, `out_of_range`…), mapped to i18n by the UI.
  final String code;
  @override
  String toString() => 'ControlError($code)';
}

/// The part of a session that the Pro controls change: the clock, the pause
/// and the session's own timeline.
class ControlState {
  /// The controlled part of a session.
  const ControlState({
    required this.examId,
    required this.timeline,
    required this.startedAtMs,
    required this.feedbackEndsAtMs,
    this.pausedAtMs,
    this.pauseReason,
    this.version = 0,
  });

  /// A fresh exam starting at [startedAtMs] with the default 5 min feedback.
  factory ControlState.start(String examId, Timeline timeline, int startedAtMs) => ControlState(
        examId: examId,
        timeline: timeline,
        startedAtMs: startedAtMs,
        feedbackEndsAtMs: startedAtMs + timeline.totalMs + feedbackMs,
      );

  /// The exam being taken.
  final String examId;

  /// The session's own timeline (the leader may have resized it).
  final Timeline timeline;

  /// When Part 1 started (moved by jumps and pauses), epoch ms.
  final int startedAtMs;

  /// When the feedback ends, epoch ms.
  final int feedbackEndsAtMs;

  /// When the clock was frozen; null while it runs.
  final int? pausedAtMs;

  /// [pausedByLeader] or [pausedForSwitch]; null while running.
  final String? pauseReason;

  /// Bumped by every op; the server refuses an op sent with an older one.
  final int version;

  /// Milliseconds of exam elapsed at [nowMs]; frozen while paused.
  int elapsedAt(int nowMs) => (pausedAtMs ?? nowMs) - startedAtMs;
  /// How long the feedback lasts (5 min unless the leader stretched it).
  int get feedbackLenMs => feedbackEndsAtMs - startedAtMs - timeline.totalMs;

  /// The state after an op: the given fields changed, the pause set as given
  /// (both are required, so no op forgets to clear or keep it) and [version]
  /// bumped.
  ControlState _next({
    String? examId,
    Timeline? timeline,
    int? startedAtMs,
    int? feedbackEndsAtMs,
    required int? pausedAtMs,
    required String? pauseReason,
  }) =>
      ControlState(
        examId: examId ?? this.examId,
        timeline: timeline ?? this.timeline,
        startedAtMs: startedAtMs ?? this.startedAtMs,
        feedbackEndsAtMs: feedbackEndsAtMs ?? this.feedbackEndsAtMs,
        pausedAtMs: pausedAtMs,
        pauseReason: pauseReason,
        version: version + 1,
      );
}

/// One Pro control the leader can send (D-039).
sealed class ControlOp {
  const ControlOp();

  /// Wire name, shared with the Edge Function and SQL.
  String get name;
  /// The op's arguments as sent to the server; empty for most.
  Map<String, Object?> get args => const {};
}

/// Freezes the clock; both mics open (a pause is free conversation).
class Pause extends ControlOp {
  const Pause();
  @override
  String get name => 'pause';
}

/// Restarts the clock where it stopped.
class Resume extends ControlOp {
  const Resume();
  @override
  String get name => 'resume';
}

/// Ends the reader's turn now and goes to the speaking window.
class SkipReader extends ControlOp {
  const SkipReader();
  @override
  String get name => 'skip_reader';
}

/// Goes to the next question.
class NextStep extends ControlOp {
  const NextStep();
  @override
  String get name => 'next_step';
}

/// Goes to the start of the next part (from Part 4: the feedback).
class NextPart extends ControlOp {
  const NextPart();
  @override
  String get name => 'next_part';
}

/// Back to the previous question (from the feedback: the last one).
class PrevStep extends ControlOp {
  const PrevStep();
  @override
  String get name => 'prev_step';
}

/// Jumps to the feedback.
class EndExam extends ControlOp {
  const EndExam();
  @override
  String get name => 'end_exam';
}

/// Starts the current question again, reader included.
class RepeatStep extends ControlOp {
  const RepeatStep();
  @override
  String get name => 'repeat_step';
}

/// Goes to the start of [part] (1-4).
class GoToPart extends ControlOp {
  /// Goes to [part].
  const GoToPart(this.part);

  /// The part to go to (1-4).
  final int part;
  @override
  String get name => 'go_to_part';
  @override
  Map<String, Object?> get args => {'part': part};
}

/// Adds (or, with -30 s, removes) [deltaMs] to the current speaking window or
/// to the feedback. Only the values in [allowedExtendMs].
class Extend extends ControlOp {
  /// Adds [deltaMs].
  const Extend(this.deltaMs);

  /// How much to add; negative to remove.
  final int deltaMs;
  @override
  String get name => 'extend';
  @override
  Map<String, Object?> get args => {'deltaMs': deltaMs};
}

/// Duration of the current speaking window and of the later ones of the same
/// part with the same kind and the same duration (e.g. "Part 2 long turns").
class SetPartSpeak extends ControlOp {
  /// Sets those windows to [ms].
  const SetPartSpeak(this.ms);

  /// The new duration ([minSpeakMs]..[maxSpeakMs]).
  final int ms;
  @override
  String get name => 'set_part_speak';
  @override
  Map<String, Object?> get args => {'ms': ms};
}

/// Switches to another exam of the same level; the clock waits (paused as
/// `switching`) until both phones have its material.
class SwitchExam extends ControlOp {
  /// Switches to [examId], laid out as [timeline].
  const SwitchExam(this.examId, this.timeline);

  /// The new exam.
  final String examId;

  /// Its timeline (from the catalog).
  final Timeline timeline;
  @override
  String get name => 'switch_exam';
  @override
  Map<String, Object?> get args => {'examId': examId};
}

/// Not sent by the leader: the server (or the practice controller) starts the
/// new exam once both phones have its material.
class FinishSwitch extends ControlOp {
  const FinishSwitch();
  @override
  String get name => 'finish_switch';
}

/// Applies [op] to [state] at [nowMs] and returns the new state.
///
/// Pure and deterministic: the SQL `svc_session_control` must give the same
/// result (both are pinned by the golden fixture). Throws a [ControlError] when
/// the op is not allowed now (`switching`, `not_paused`, `out_of_range`, …).
ControlState applyControl(ControlState state, ControlOp op, int nowMs) {
  final switching = state.pauseReason == pausedForSwitch;
  if (op is FinishSwitch) {
    if (!switching) throw const ControlError('not_switching');
    final start = nowMs + switchLeadMs;
    return state._next(
        startedAtMs: start, feedbackEndsAtMs: start + state.timeline.totalMs + feedbackMs, pausedAtMs: null, pauseReason: null);
  }
  if (switching) throw const ControlError('switching');

  final elapsed = state.elapsedAt(nowMs);
  final total = state.timeline.totalMs;
  final feedbackEndElapsed = state.feedbackEndsAtMs - state.startedAtMs;
  if (elapsed >= feedbackEndElapsed) throw const ControlError('not_in_exam');
  final inFeedback = elapsed >= total;
  final idx = inFeedback ? -1 : _segmentAt(state.timeline, elapsed);
  final current = idx < 0 ? null : state.timeline.segments[idx];

  // Ops that only make sense inside Parts 1-4.
  void requirePart() {
    if (current == null) throw const ControlError('not_in_part');
  }

  // Moves the clock so that [targetMs] of the exam is now, and resumes it.
  ControlState jump(int targetMs) {
    final start = nowMs - targetMs;
    return state._next(startedAtMs: start, feedbackEndsAtMs: start + total + state.feedbackLenMs, pausedAtMs: null, pauseReason: null);
  }

  final segments = state.timeline.segments;
  switch (op) {
    case Pause():
      requirePart();
      if (state.pausedAtMs != null) throw const ControlError('already_paused');
      if (elapsed < 0) throw const ControlError('not_started');
      return state._next(pausedAtMs: nowMs, pauseReason: pausedByLeader);
    case Resume():
      if (state.pauseReason != pausedByLeader) throw const ControlError('not_paused');
      final shift = nowMs - state.pausedAtMs!;
      return state._next(
          startedAtMs: state.startedAtMs + shift, feedbackEndsAtMs: state.feedbackEndsAtMs + shift, pausedAtMs: null, pauseReason: null);
    case SkipReader():
      requirePart();
      if (current!.phase != Phase.reader) throw const ControlError('not_reader');
      return jump(current.endMs);
    case NextStep():
      requirePart();
      final next = segments.skip(idx + 1).where((segment) => segment.stepId != current!.stepId).firstOrNull;
      return jump(next?.startMs ?? total);
    case NextPart():
      requirePart();
      final next = segments.skip(idx + 1).where((segment) => segment.part > current!.part).firstOrNull;
      return jump(next?.startMs ?? total);
    case PrevStep():
      final String previousStepId;
      if (current == null) {
        previousStepId = segments.last.stepId;
      } else {
        final firstOfStep = segments.firstWhere((segment) => segment.stepId == current.stepId).index;
        if (firstOfStep == 0) throw const ControlError('out_of_range');
        previousStepId = segments[firstOfStep - 1].stepId;
      }
      return jump(segments.firstWhere((segment) => segment.stepId == previousStepId).startMs);
    case EndExam():
      requirePart();
      return jump(total);
    case RepeatStep():
      requirePart();
      return jump(segments.firstWhere((segment) => segment.stepId == current!.stepId).startMs);
    case GoToPart(:final part):
      final first = segments.where((segment) => segment.part == part).firstOrNull;
      if (first == null) throw const ControlError('out_of_range');
      return jump(first.startMs);
    case Extend(:final deltaMs):
      if (!allowedExtendMs.contains(deltaMs)) throw const ControlError('bad_delta');
      if (inFeedback) return _extendFeedback(state, deltaMs, nowMs);
      final speakIdx = _speakTarget(state.timeline, idx);
      return _resize(state, {speakIdx: segments[speakIdx].durationMs + deltaMs}, elapsed, idx);
    case SetPartSpeak(:final ms):
      requirePart();
      final speakIdx = _speakTarget(state.timeline, idx);
      final model = segments[speakIdx];
      final sizes = <int, int>{
        for (final segment in segments.skip(speakIdx))
          if (segment.part == model.part &&
              segment.phase == Phase.speak &&
              segment.kind == model.kind &&
              segment.durationMs == model.durationMs)
            segment.index: ms,
      };
      return _resize(state, sizes, elapsed, idx);
    case SwitchExam(:final examId, :final timeline):
      if (elapsed < 0) throw const ControlError('not_started');
      return state._next(
        examId: examId,
        timeline: timeline,
        startedAtMs: nowMs,
        feedbackEndsAtMs: nowMs + timeline.totalMs + feedbackMs,
        pausedAtMs: nowMs,
        pauseReason: pausedForSwitch,
      );
    case FinishSwitch():
      throw StateError('handled above');
  }
}

/// Moves the end of the feedback by [deltaMs], keeping the pause as it is.
///
/// Throws a [ControlError] `out_of_range` when the feedback would last more
/// than [maxFeedbackMs] or end within [_minFeedbackLeftMs] of now.
ControlState _extendFeedback(ControlState state, int deltaMs, int nowMs) {
  final length = state.feedbackLenMs + deltaMs;
  final leftMs = state.feedbackEndsAtMs + deltaMs - (state.pausedAtMs ?? nowMs);
  if (length > maxFeedbackMs || leftMs < _minFeedbackLeftMs) throw const ControlError('out_of_range');
  return state._next(feedbackEndsAtMs: state.feedbackEndsAtMs + deltaMs, pausedAtMs: state.pausedAtMs, pauseReason: state.pauseReason);
}

/// The last segment of [timeline] whose start is <= [elapsed] (lead time counts as segment 0).
int _segmentAt(Timeline timeline, int elapsed) {
  var found = 0;
  for (final segment in timeline.segments) {
    if (segment.startMs <= (elapsed < 0 ? 0 : elapsed)) found = segment.index;
  }
  return found;
}

/// The speaking window the time controls act on: the current one ([idx]), or
/// the one that follows the reader of the same step.
///
/// Throws a [ControlError]: `not_in_part` outside the parts, `out_of_range`
/// for a narration (it has no speaking window).
int _speakTarget(Timeline timeline, int idx) {
  if (idx < 0) throw const ControlError('not_in_part');
  final segment = timeline.segments[idx];
  if (segment.phase == Phase.speak) return idx;
  if (idx + 1 < timeline.segments.length && timeline.segments[idx + 1].stepId == segment.stepId) return idx + 1;
  throw const ControlError('out_of_range');
}

/// Gives the segments in [sizes] (index -> new duration) their new length and
/// shifts the feedback end by the change in total length.
///
/// [elapsed] and [idx] locate the running segment, which may shrink but not
/// end in the past. Throws a [ControlError] `out_of_range` for a duration
/// outside [minSpeakMs]..[maxSpeakMs] or a running window that would end now.
ControlState _resize(ControlState state, Map<int, int> sizes, int elapsed, int idx) {
  final durations = [for (final segment in state.timeline.segments) sizes[segment.index] ?? segment.durationMs];
  for (final MapEntry(key: segmentIdx, value: durationMs) in sizes.entries) {
    if (durationMs < minSpeakMs || durationMs > maxSpeakMs) throw const ControlError('out_of_range');
    // The running window may shrink, but must not end in the past.
    final runningEnd = state.timeline.segments[segmentIdx].startMs + durationMs;
    if (segmentIdx == idx && runningEnd <= elapsed + _minRunningWindowLeftMs) throw const ControlError('out_of_range');
  }
  final timeline = state.timeline.withDurations(durations);
  final delta = timeline.totalMs - state.timeline.totalMs;
  return state._next(
      timeline: timeline, feedbackEndsAtMs: state.feedbackEndsAtMs + delta, pausedAtMs: state.pausedAtMs, pauseReason: state.pauseReason);
}
