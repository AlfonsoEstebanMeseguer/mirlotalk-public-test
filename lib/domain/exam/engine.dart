// What the exam screen shows at a given instant. Pure: no Flutter, no timers.
// `nowMs` must be SERVER time (local clock + measured offset) in a live session;
// in offline practice it is the local clock. No independent local stopwatch.
import 'control.dart';
import 'models.dart';
import 'timeline.dart';

/// What the exam screen shows at one instant (see the file header).
class ExamSnapshot {
  /// The exam at one instant.
  const ExamSnapshot({
    required this.phase,
    required this.myRole,
    required this.startsInMs,
    required this.elapsedMs,
    this.part,
    this.step,
    this.pauseReason,
  });

  /// The state, segment and time left.
  final PhaseAt phase;

  /// My seat.
  final Role myRole;

  /// > 0 during the short lead before Part 1.
  final int startsInMs;

  /// Time since Part 1 started (negative during the lead).
  final int elapsedMs;

  /// The current part; null outside Parts 1-4.
  final Part? part;

  /// The current step; null outside Parts 1-4.
  final ExamStep? step;

  /// [pausedByLeader] or [pausedForSwitch] (loading another exam); null = running.
  final String? pauseReason;
  /// Whether the clock is stopped (by the leader or while switching exam).
  bool get paused => pauseReason != null;

  /// The session state at this instant.
  SessionState get state => phase.state;
  /// The current segment; null outside the parts.
  Segment? get segment => phase.segment;
  /// Whether the examiner's audio is playing (not the silent thinking time after it).
  bool get readerSpeaking => segment?.phase == Phase.reader && !thinking;

  /// Silent thinking time at the end of a reader window (e.g. 15 s in Part 3).
  bool get thinking {
    final currentSegment = segment, currentStep = step;
    if (currentSegment == null || currentStep == null || currentSegment.phase != Phase.reader || currentStep.prepSec <= 0) {
      return false;
    }
    return currentSegment.endMs - elapsedMs <= currentStep.prepSec * Duration.millisecondsPerSecond;
  }
  /// While paused both mics are open: a pause is free conversation (D-039).
  bool get myMicOn => paused || phase.mic.forRole(myRole);
  /// Whether my partner's mic is open. Open for both while paused.
  bool get partnerMicOn => paused || phase.mic.forRole(myRole.other);

  /// Turn steps (Parts 1-2) in their speaking window: whose turn it is.
  Role? get turnOwner {
    final current = segment;
    if (current == null || current.kind != StepKind.turn || current.phase != Phase.speak) return null;
    return current.target == Target.a ? Role.a : Role.b;
  }
}

/// Turns the server clock into an [ExamSnapshot]: no timers, no state of its own.
class ExamEngine {
  /// [timeline] is the session's copy when the leader may have changed it
  /// (live: exam_sessions.schedule); by default the exam's own. While
  /// [pausedAtMs] is set the clock stands still at that instant (D-039).
  ExamEngine({
    required this.exam,
    required this.myRole,
    required this.examStartedAtMs,
    Timeline? timeline,
    this.pausedAtMs,
    this.pauseReason,
    this._feedbackEndsAtMs,
  }) : timeline = timeline ?? buildTimeline(exam);

  /// The exam content.
  final Exam exam;

  /// My seat.
  final Role myRole;

  /// When Part 1 started (server time), epoch ms.
  final int examStartedAtMs;

  /// The timeline the clock runs on.
  final Timeline timeline;

  /// When the clock was frozen; null while it runs.
  final int? pausedAtMs;

  /// Why it is frozen ([pausedByLeader] when unknown).
  final String? pauseReason;
  final int? _feedbackEndsAtMs;

  /// When the feedback ends: the session's value if known, otherwise 5 min
  /// after the parts.
  int get feedbackEndsAtMs => _feedbackEndsAtMs ?? examStartedAtMs + timeline.totalMs + feedbackMs;

  /// The snapshot at [nowMs] (server time in a live session).
  ExamSnapshot at(int nowMs) {
    final paused = pausedAtMs != null;
    final elapsed = (pausedAtMs ?? nowMs) - examStartedAtMs;
    final phase = phaseAt(timeline, elapsed, feedbackEndMs: feedbackEndsAtMs - examStartedAtMs);
    final segment = phase.segment;
    return ExamSnapshot(
      phase: phase,
      myRole: myRole,
      startsInMs: elapsed < 0 && !paused ? -elapsed : 0,
      elapsedMs: elapsed,
      part: segment == null ? null : exam.parts[segment.part - 1],
      step: segment == null ? null : exam.step(segment.stepId),
      pauseReason: paused ? (pauseReason ?? pausedByLeader) : null,
    );
  }

  /// Reader audio to start when entering a reader segment, with the offset a
  /// late client must skip so both devices hear the same word at the same time.
  /// Null if there is nothing (left) to play.
  ({ExamStep step, int offsetMs})? readerCue(ExamSnapshot snap) {
    final segment = snap.segment;
    if (segment == null || segment.phase != Phase.reader || snap.startsInMs > 0 || snap.paused) return null;
    final offset = snap.elapsedMs - segment.startMs;
    final step = snap.step!;
    if (offset >= step.audioMs) return null;
    return (step: step, offsetMs: offset < 0 ? 0 : offset);
  }

  /// The Part 2 step whose photos are on screen: the current turn, or the last
  /// turn that had them (the partner's follow-up question keeps showing them).
  /// Null outside Part 2 and before the first photo.
  ExamStep? photoStep(ExamSnapshot snap) {
    final part = snap.part;
    if (part == null || part.index != 2) return null;
    final idx = part.steps.indexWhere((step) => step.id == snap.step!.id);
    for (var i = idx; i >= 0; i--) {
      if (part.steps[i].assets.isNotEmpty) return part.steps[i];
    }
    return null;
  }

  /// Photos visible in Part 2 (those of [photoStep]); empty when there are none.
  List<String> visibleAssets(ExamSnapshot snap) => photoStep(snap)?.assets ?? const [];

  /// Part 3 diagram: the first open step of the part that declares one.
  String? diagramId(ExamSnapshot snap) {
    final part = snap.part;
    if (part == null || part.index != 3) return null;
    return part.steps.map((step) => step.diagram).whereType<String>().firstOrNull;
  }
}
