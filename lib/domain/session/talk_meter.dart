// Speaking time per stretch of a live session (D-051, moderation evidence,
// phase 1). The input is LiveKit's active speakers, computed by the media
// server from the published audio, so both phones should report the same
// figures. Only numbers leave the phone: never audio, never words.
import 'dart:math' as math;

/// Where the session was and who the server let speak.
class TalkStretch {
  /// A stretch of the session.
  const TalkStretch({
    required this.seg,
    required this.state,
    required this.phase,
    required this.paused,
    required this.micA,
    required this.micB,
  });

  /// Segment of the timeline; -1 in the lobby and the feedback.
  final int seg;

  /// lobby, part1..part4 or feedback.
  final String state;

  /// reader or speak (null outside the exam's segments).
  final String? phase;

  /// Whether the leader had paused the clock.
  final bool paused;

  /// Whether the server let A speak.
  final bool micA;

  /// Whether the server let B speak.
  final bool micB;

  /// Whether [other] is the same stretch (nothing about who may speak changed).
  bool sameAs(TalkStretch other) =>
      seg == other.seg &&
      state == other.state &&
      phase == other.phase &&
      paused == other.paused &&
      micA == other.micA &&
      micB == other.micB;
}

/// One measured stretch, as session-actions `talk_stats` expects it.
class TalkWindow {
  /// A finished, measured stretch.
  const TalkWindow({
    required this.stretch,
    required this.startedAtMs,
    required this.windowMs,
    required this.speechAMs,
    required this.speechBMs,
    required this.overlapMs,
  });

  /// Where the session was.
  final TalkStretch stretch;

  /// When the stretch started, epoch ms.
  final int startedAtMs;

  /// How long it lasted (at most [TalkMeter.maxWindowMs]).
  final int windowMs;

  /// How long A spoke in it.
  final int speechAMs;

  /// How long B spoke in it.
  final int speechBMs;

  /// How long both spoke at once.
  final int overlapMs;

  /// The window as `session-actions` `talk_stats` expects it.
  Map<String, Object?> toJson() => {
        'seg': stretch.seg,
        'startedAtMs': startedAtMs,
        'state': stretch.state,
        'phase': stretch.phase,
        'paused': stretch.paused,
        'micA': stretch.micA,
        'micB': stretch.micB,
        'windowMs': windowMs,
        'speechAMs': speechAMs,
        'speechBMs': speechBMs,
        'overlapMs': overlapMs,
      };
}

/// Measures speaking time per stretch from LiveKit's active speakers and hands
/// out the finished windows (see the file header).
class TalkMeter {
  /// Shorter stretches carry no evidence (a jump, a double tick).
  static const minWindowMs = 1000;

  /// The server's cap: the longest stretch is a 20 min feedback.
  static const maxWindowMs = 1200000;

  /// Identity of candidate A (LiveKit identity = user id).
  String? userA;

  /// Identity of candidate B.
  String? userB;

  TalkStretch? _current;
  int _startedAt = 0;
  int _since = 0;
  bool _aSpeaking = false;
  bool _bSpeaking = false;
  int _speechA = 0;
  int _speechB = 0;
  int _overlap = 0;

  /// Records who is talking from [nowMs] on ([ids] = LiveKit's active speakers).
  void speakers(Set<String> ids, int nowMs) {
    _account(nowMs);
    _aSpeaking = userA != null && ids.contains(userA);
    _bSpeaking = userB != null && ids.contains(userB);
  }

  /// Moves to [next] (null = stop measuring). Returns the stretch just closed,
  /// or null when it did not change or was too short to count.
  TalkWindow? enter(TalkStretch? next, int nowMs) {
    final current = _current;
    if (current != null && next != null && current.sameAs(next)) return null;
    _account(nowMs);
    TalkWindow? done;
    if (current != null) {
      final window = math.min(nowMs - _startedAt, maxWindowMs);
      if (window >= minWindowMs) {
        final speechA = math.min(_speechA, window), speechB = math.min(_speechB, window);
        done = TalkWindow(
          stretch: current,
          startedAtMs: _startedAt,
          windowMs: window,
          speechAMs: speechA,
          speechBMs: speechB,
          overlapMs: math.min(_overlap, math.min(speechA, speechB)),
        );
      }
    }
    _current = next;
    _startedAt = _since = nowMs;
    _speechA = _speechB = _overlap = 0;
    return done;
  }

  /// Adds the time since the last call to whoever was speaking.
  void _account(int nowMs) {
    if (_current == null) return;
    final elapsed = math.max(0, nowMs - _since);
    if (_aSpeaking) _speechA += elapsed;
    if (_bSpeaking) _speechB += elapsed;
    if (_aSpeaking && _bSpeaking) _overlap += elapsed;
    _since = nowMs;
  }
}
