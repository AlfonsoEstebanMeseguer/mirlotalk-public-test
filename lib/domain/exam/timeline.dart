// Dart mirror of _shared/exam/timeline.ts. Both implementations are pinned by
// content/fixtures/timeline-golden.json (test/domain/timeline_golden_test.dart):
// change one without the other and CI goes red.
import 'models.dart';

/// Silence after the reader audio before the speaking window opens.
const readerGapMs = 600;

/// The free call after Part 4, unless the leader stretches it (CLAUDE.md §6).
const feedbackMs = 5 * 60 * 1000;

/// The longest a lobby lasts before Part 1 starts on its own (CLAUDE.md §6).
const lobbyMs = 5 * 60 * 1000;

/// Who has the floor inside a step: the reader first, then the candidates.
enum Phase { reader, speak }

/// Which microphones the server allows: [a] for candidate A, [b] for B.
class Mic {
  /// A rule with candidate A's and B's microphone.
  const Mic(this.a, this.b);

  /// Whether candidate A may speak.
  final bool a;

  /// Whether candidate B may speak.
  final bool b;

  /// Both closed (the reader is talking).
  static const muted = Mic(false, false);

  /// Both open (Parts 3-4, lobby, feedback, a pause).
  static const open = Mic(true, true);

  /// Whether candidate [role]'s mic is open.
  bool forRole(Role role) => role == Role.a ? a : b;

  @override
  bool operator ==(Object other) => other is Mic && other.a == a && other.b == b;
  @override
  int get hashCode => Object.hash(a, b);
  @override
  String toString() => 'Mic(A: $a, B: $b)';
}

/// One stretch of the timeline: a reader or speaking window of one step, with
/// its mic rule.
class Segment {
  /// A segment of the timeline.
  const Segment({
    required this.index,
    required this.part,
    required this.stepId,
    required this.kind,
    required this.phase,
    required this.target,
    required this.startMs,
    required this.endMs,
    required this.mic,
  });

  /// Its position in the timeline, from 0.
  final int index;

  /// The part it belongs to (1-4).
  final int part;

  /// The step it belongs to.
  final String stepId;

  /// The step's kind.
  final StepKind kind;

  /// The reader's window or the candidates'.
  final Phase phase;

  /// Who the step addresses; null for a narration.
  final Target? target;

  /// When it starts, in ms since Part 1 started.
  final int startMs;

  /// When it ends (exclusive), in ms since Part 1 started.
  final int endMs;

  /// Who may speak during it.
  final Mic mic;

  /// How long this segment lasts.
  int get durationMs => endMs - startMs;

  /// The same segment moved to [start]..[end].
  Segment withRange(int start, int end) => Segment(
        index: index, part: part, stepId: stepId, kind: kind, phase: phase,
        target: target, startMs: start, endMs: end, mic: mic,
      );

  /// The segment as stored in `exam_sessions.schedule`.
  Map<String, Object?> toJson() => {
        'index': index,
        'part': part,
        'stepId': stepId,
        'kind': kind.name,
        'phase': phase.name,
        'target': switch (target) { Target.a => 'A', Target.b => 'B', Target.both => 'both', null => null },
        'startMs': startMs,
        'endMs': endMs,
        'mic': {'A': mic.a, 'B': mic.b},
      };

  /// Parses a segment as [toJson] writes it. Throws on a missing or mistyped field.
  factory Segment.fromJson(Map<String, Object?> json) {
    final mic = json['mic']! as Map<String, Object?>;
    return Segment(
      index: json['index']! as int,
      part: json['part']! as int,
      stepId: json['stepId']! as String,
      kind: StepKind.values.byName(json['kind']! as String),
      phase: Phase.values.byName(json['phase']! as String),
      target: switch (json['target']) { 'A' => Target.a, 'B' => Target.b, 'both' => Target.both, _ => null },
      startMs: json['startMs']! as int,
      endMs: json['endMs']! as int,
      mic: Mic(mic['A']! as bool, mic['B']! as bool),
    );
  }
}

/// An exam laid out in time: its segments back to back, [totalMs] long.
class Timeline {
  /// A timeline of [segments] lasting [totalMs].
  const Timeline(this.segments, this.totalMs);

  /// Every segment, contiguous and in order.
  final List<Segment> segments;

  /// When the last segment ends (the feedback starts there).
  final int totalMs;

  /// The shape of exam_catalog.timeline / exam_sessions.schedule. A live
  /// session reads the server copy: the leader may have changed durations (D-039).
  Map<String, Object?> toJson() => {'segments': [for (final segment in segments) segment.toJson()], 'totalMs': totalMs};

  /// Parses a timeline as [toJson] writes it. Throws on a missing or mistyped field.
  factory Timeline.fromJson(Map<String, Object?> json) => Timeline(
        List.unmodifiable([
          for (final segment in (json['segments']! as List<Object?>)) Segment.fromJson(segment! as Map<String, Object?>),
        ]),
        json['totalMs']! as int,
      );

  /// Same segments with new durations, laid out back to back from 0.
  Timeline withDurations(List<int> durations) {
    var cursorMs = 0;
    final resized = <Segment>[];
    for (var i = 0; i < segments.length; i++) {
      resized.add(segments[i].withRange(cursorMs, cursorMs + durations[i]));
      cursorMs += durations[i];
    }
    return Timeline(List.unmodifiable(resized), cursorMs);
  }
}

/// The mic rule of [step] in [phase] (CLAUDE.md §4): muted while the reader
/// speaks, only the target in a turn, both in an open step.
Mic micFor(ExamStep step, Phase phase) {
  if (phase == Phase.reader || step.kind == StepKind.narration) return Mic.muted;
  if (step.kind == StepKind.turn) return Mic(step.target == Target.a, step.target == Target.b);
  return Mic.open;
}

/// Lays [exam] out in time. Same result as `_shared/exam/timeline.ts`.
Timeline buildTimeline(Exam exam) {
  final segments = <Segment>[];
  var cursorMs = 0;
  // Appends the next segment (an empty one is left out).
  void push(int part, ExamStep step, Phase phase, int durationMs) {
    if (durationMs <= 0) return;
    segments.add(Segment(
      index: segments.length,
      part: part,
      stepId: step.id,
      kind: step.kind,
      phase: phase,
      target: step.target,
      startMs: cursorMs,
      endMs: cursorMs + durationMs,
      mic: micFor(step, phase),
    ));
    cursorMs += durationMs;
  }

  for (final part in exam.parts) {
    for (final step in part.steps) {
      // Thinking time is silence at the end of the reader window (mics closed).
      push(part.index, step, Phase.reader, step.audioMs + readerGapMs + step.prepSec * Duration.millisecondsPerSecond);
      if (step.kind != StepKind.narration) push(part.index, step, Phase.speak, step.durationSec * Duration.millisecondsPerSecond);
    }
  }
  return Timeline(List.unmodifiable(segments), cursorMs);
}

/// The states of a session (CLAUDE.md §6).
enum SessionState { lobby, part1, part2, part3, part4, feedback, ended, aborted }

/// Where an elapsed instant falls: the state, the segment and what is left.
class PhaseAt {
  const PhaseAt._(this.state, this.segment, this.remainingMs);

  /// The session state at that instant.
  final SessionState state;

  /// Null in feedback / ended.
  final Segment? segment;

  /// Remaining of the whole STEP (reader + speaking window) in parts, of the
  /// feedback in feedback, 0 when ended.
  final int remainingMs;

  /// The mic rule at this instant: open in the lobby and the feedback, muted
  /// once over, otherwise the segment's.
  Mic get mic => switch (state) {
        SessionState.feedback || SessionState.lobby => Mic.open,
        SessionState.ended || SessionState.aborted => Mic.muted,
        _ => segment!.mic,
      };
}

/// What is happening [elapsedMs] after Part 1 started. Same result as the
/// server's `phaseAt` (`_shared/exam/timeline.ts`).
///
/// A negative [elapsedMs] (a clock slightly behind the server) counts as 0.
/// [feedbackEndMs] is the elapsed instant at which the feedback ends; by
/// default 5 min after the parts, but the leader can stretch it (D-039).
PhaseAt phaseAt(Timeline timeline, int elapsedMs, {int? feedbackEndMs}) {
  final elapsed = elapsedMs < 0 ? 0 : elapsedMs;
  final feedbackEnd = feedbackEndMs ?? timeline.totalMs + feedbackMs;
  if (elapsed >= feedbackEnd) return const PhaseAt._(SessionState.ended, null, 0);
  if (elapsed >= timeline.totalMs) {
    return PhaseAt._(SessionState.feedback, null, feedbackEnd - elapsed);
  }
  // Segments are sorted and contiguous: binary search.
  var lo = 0, hi = timeline.segments.length - 1;
  while (lo < hi) {
    final mid = (lo + hi + 1) >> 1;
    if (timeline.segments[mid].startMs <= elapsed) {
      lo = mid;
    } else {
      hi = mid - 1;
    }
  }
  final segment = timeline.segments[lo];
  // The visible timer counts down the whole step (reader + speaking window).
  var stepEnd = segment.endMs;
  if (lo + 1 < timeline.segments.length && timeline.segments[lo + 1].stepId == segment.stepId) {
    stepEnd = timeline.segments[lo + 1].endMs;
  }
  return PhaseAt._(SessionState.values[segment.part], segment, stepEnd - elapsed);
}
