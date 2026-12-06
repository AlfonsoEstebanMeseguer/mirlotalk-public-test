// Drives one live exam session on the device.
//  * Reads the row (Realtime) and acts through SessionRepository.
//  * Keeps a server-aligned clock: every client derives the exam from
//    (serverNow - exam_started_at), never from its own stopwatch (CLAUDE.md §6).
//  * Ticks the server at every segment boundary so the mic policy is applied
//    on time (the cron is only a backstop, D-003).
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/voice/voice_service.dart';
import '../../data/content/content_repository.dart';
import '../../data/profile/public_profiles.dart';
import '../../data/session/session_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/control.dart';
import '../../domain/exam/engine.dart';
import '../../domain/exam/models.dart';
import '../../domain/exam/timeline.dart';
import '../../domain/session/talk_meter.dart';
import '../exam/control/exam_control.dart';
import '../exam/reader_player.dart';

/// The server clock as seen from this phone: local time plus a measured offset.
class ServerClock {
  ServerClock([int Function()? localNow]) : _local = localNow ?? (() => DateTime.now().millisecondsSinceEpoch);
  final int Function() _local;
  int _offsetMs = 0;
  /// Server time minus local time, in milliseconds.
  int get offsetMs => _offsetMs;

  /// NTP-style: the server instant corresponds to the middle of the round trip.
  void sync(DateTime serverNow, int sentAtLocalMs, int receivedAtLocalMs) {
    final mid = (sentAtLocalMs + receivedAtLocalMs) ~/ 2;
    _offsetMs = serverNow.millisecondsSinceEpoch - mid;
  }

  /// The server's current time, in milliseconds since the epoch.
  int nowMs() => _local() + _offsetMs;
}

/// Where a live session finds its exam content.
abstract class ExamSource {
  /// The exam [id] of [level], or null when this build does not ship it.
  Future<Exam?> exam(Level level, String id);
}

/// [ExamSource] over the bundled content.
class BundleExamSource implements ExamSource {
  BundleExamSource(this._repo);
  final ContentRepository _repo;
  @override
  Future<Exam?> exam(Level level, String id) => _repo.exam(level, id);
}

/// One live session on this phone (see the file header). Notifies on every change.
class LiveSession extends ChangeNotifier implements ExamControlHandle {
  LiveSession({
    required this.sessionId,
    required this.myUserId,
    required this._repo,
    required this._voice,
    required this._content,
    this._readerAudio,
    this._voices = const [],
    ServerClock? clock,
    this._tickEvery = const Duration(milliseconds: 500),
    this._contentVersion,
  }) : clock = clock ?? ServerClock();

  final String sessionId;
  final String myUserId;
  final SessionRepository _repo;
  final VoiceService _voice;
  final ExamSource _content;
  final ReaderAudio? _readerAudio;
  final List<String> _voices;
  final ServerClock clock;
  final Duration _tickEvery;
  final int? _contentVersion;

  /// The session row as last read; null until the first one arrives.
  SessionRow? row;

  /// My seat; from the join answer, or the row.
  Role? myRole;

  /// The partner's public profile; null until read (or for a deleted account).
  PublicProfile? partner;

  /// The exam content; null until loaded.
  Exam? exam;

  /// The clock of the exam; null in the lobby.
  ExamEngine? engine;

  /// Whether the server lets my microphone publish now.
  bool canSpeak = false;

  /// Whether I muted myself.
  bool selfMuted = false;

  /// Whether this phone has downloaded the exam's material.
  bool preloaded = false;
  bool _preparing = false;

  /// Examiner audio of this exam on disk (stepId -> file, D-033).
  Map<String, String> readerFiles = const {};

  /// Part 2 photo id -> downloaded image (D-036).
  Map<String, String> photoFiles = const {};

  /// What made the session fail (join, content); null while it works.
  Object? error;

  /// Who is talking now (LiveKit identities = user ids).
  Set<String> speakers = const {};

  /// How loud each of us is, many times a second: a notifier of its own so
  /// the levels repaint the rings without rebuilding the whole exam.
  final levels = ValueNotifier<VoiceLevels>((me: 0, partner: 0));

  /// Why my open microphone cannot be heard; null while it works.
  MicIssue? micIssue;

  StreamSubscription<SessionRow>? _rowSub;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _ticker;
  Object? _lastTicked;
  int _lastLobbyTickMs = 0;
  bool _disposed = false;

  ControlNotice? _notice;
  String? _lastControlSeen;
  bool _seededControl = false;
  String? _engineKey;

  /// Speaking time per stretch, sent as moderation evidence (D-051).
  final _talk = TalkMeter();

  @override
  bool get hasLeader => row?.leaderId != null;
  @override
  bool get iAmLeader => row?.leaderId == myUserId;
  @override
  String get partnerName => partner?.username ?? '…';
  @override
  bool get partnerIsPro => myRole != null && (row?.proOf(myRole!.other) ?? false);
  @override
  bool get canChangeTime => true;
  @override
  ControlNotice? get notice => _notice;

  /// Whether the partner left (the session aborted by them).
  bool get partnerLeft => row?.state == SessionState.aborted && row?.abortedBy != null && row?.abortedBy != myUserId;
  /// Whether the session is over (ended or aborted).
  bool get closed => row?.state == SessionState.ended || row?.state == SessionState.aborted;

  /// Starts following the session: the row, the call and the clock.
  Future<void> start() async {
    _rowSub = _repo.watch(sessionId).listen(_onRow, onError: (Object e) => _fail(e));
    _subs.add(_voice.canSpeak.listen((allowed) => _set(() => canSpeak = allowed)));
    _subs.add(_voice.activeSpeakers.listen((ids) {
      _talk.speakers(ids, clock.nowMs());
      _set(() => speakers = ids);
    }));
    _subs.add(_voice.audioLevels.listen((byId) {
      if (_disposed) return;
      final partnerId = myRole == null ? null : row?.userOf(myRole!.other);
      levels.value = (me: byId[myUserId] ?? 0, partner: partnerId == null ? 0 : byId[partnerId] ?? 0);
    }));
    _subs.add(_voice.micIssue.listen((issue) => _set(() => micIssue = issue)));
    try {
      final sent = clock.nowMs() - clock.offsetMs;
      final join = await _repo.join(sessionId, contentVersion: _contentVersion);
      clock.sync(join.serverNow, sent, clock.nowMs() - clock.offsetMs);
      myRole = join.role;
      await _voice.join(url: join.url, token: join.token);
    } catch (e, st) {
      _fail(e, st);
      return;
    }
    _ticker = Timer.periodic(_tickEvery, (_) => tickNow());
    notifyListeners();
  }

  /// Applies a new version of the session row: who is who, the partner's
  /// profile, the leader's toast, the exam content and its material, and the
  /// engine. Hangs up once the session is over.
  Future<void> _onRow(SessionRow next) async {
    row = next;
    myRole ??= next.roleOf(myUserId);
    _talk
      ..userA = next.userA
      ..userB = next.userB;
    final partnerId = myRole == null ? null : next.userOf(myRole!.other);
    if (partner == null && partnerId != null) {
      unawaited(_repo.publicProfile(partnerId).then((profile) => _set(() => partner = profile)).catchError((Object _) {}));
    }
    _noticeFrom(next);
    if (!await _loadExam(next)) return;
    if (!_preparing) {
      _preparing = true;
      unawaited(_prepareReader(loaded: exam!, inLobby: next.state == SessionState.lobby || next.pauseReason == pausedForSwitch));
    }
    _syncEngine(next);
    if (closed) {
      _ticker?.cancel();
      _measure(null);
      unawaited(_voice.leave());
    }
    notifyListeners();
  }

  /// Loads the exam of [next] on the first row, or when the leader switched
  /// exams (D-040), dropping the old exam's material.
  ///
  /// Returns false when this build does not ship that exam (an older app):
  /// the session is then aborted with `content_missing` and the error shown.
  Future<bool> _loadExam(SessionRow next) async {
    if (exam != null && exam!.id == next.examId) return true;
    final loaded = await _content.exam(next.level, next.examId);
    if (loaded == null) {
      await _repo.abort(sessionId, reason: 'content_missing').catchError((Object _) {});
      _fail(const AppFailure('content_missing'));
      return false;
    }
    if (exam != null) {
      _preparing = false;
      engine = null;
      // The step ids repeat across exams (p1-intro…): never play the old
      // exam's audio in the new one while its own downloads (D-057).
      readerFiles = const {};
      photoFiles = const {};
    }
    exam = loaded;
    return true;
  }

  /// Rebuilds the engine when a control (or a debug skip) moved the clock,
  /// froze it or rewrote the timeline on the server; builds it once Part 1
  /// has started and the exam is loaded.
  void _syncEngine(SessionRow next) {
    final key = '${next.examId}|${next.examStartedAt?.millisecondsSinceEpoch}|${next.pausedAt?.millisecondsSinceEpoch}|${next.controlVersion}';
    if (engine != null && key != _engineKey) engine = null;
    if (engine != null || next.examStartedAt == null || exam == null || myRole == null || exam!.id != next.examId) return;
    _engineKey = key;
    engine = ExamEngine(
      exam: exam!,
      myRole: myRole!,
      examStartedAtMs: next.examStartedAt!.millisecondsSinceEpoch,
      timeline: next.schedule == null ? null : Timeline.fromJson(next.schedule!),
      pausedAtMs: next.pausedAt?.millisecondsSinceEpoch,
      pauseReason: next.pauseReason,
      feedbackEndsAtMs: next.feedbackEndsAt?.millisecondsSinceEpoch,
    );
  }

  /// A toast per new last_control, never for the one already there on entry.
  void _noticeFrom(SessionRow next) {
    final lastControl = next.lastControl;
    final id = lastControl == null ? null : '${lastControl['op']}|${lastControl['at']}|${lastControl['by']}';
    if (!_seededControl) {
      _seededControl = true;
      _lastControlSeen = id;
      return;
    }
    if (lastControl == null || id == _lastControlSeen) return;
    _lastControlSeen = id;
    final byMe = lastControl['by'] == myUserId;
    _notice = ControlNotice(
        id: (_notice?.id ?? 0) + 1, op: lastControl['op'] as String? ?? '', actorName: byMe ? '' : partnerName, byMe: byMe);
  }

  @override
  Future<void> control(ControlOp op) =>
      _repo.control(sessionId, op: op.name, args: op.args, expectedVersion: row?.controlVersion ?? 0);

  /// "Done" (D-083): ends my speaking window in [segment] early.
  Future<void> finishTurn(int segment) => _repo.finishTurn(sessionId, segment);

  @override
  Future<void> switchExam(String? examId) => _repo.control(sessionId,
      op: 'switch_exam', args: {'examId': ?examId}, expectedVersion: row?.controlVersion ?? 0);

  @override
  Future<void> transfer() => _repo.control(sessionId, op: 'transfer', expectedVersion: row?.controlVersion ?? 0);

  /// Lobby preload (CLAUDE.md §5): the reader audio in this exam's voice
  /// and the Part 2 photos.
  /// "preloaded" is reported even when the download fails: a silent reader
  /// with the text on screen beats a stuck lobby.
  Future<void> _prepareReader({required Exam loaded, required bool inLobby}) async {
    var media = const ExamMedia();
    final audio = _readerAudio;
    if (audio != null && _voices.isNotEmpty) {
      try {
        media = await audio.prepare(loaded, voiceForExam(loaded.id, _voices));
      } catch (err) {
        debugPrint('reader audio unavailable: $err');
      }
    }
    _set(() {
      readerFiles = media.audio;
      photoFiles = media.photos;
      preloaded = true;
    });
    if (inLobby && !_disposed) {
      unawaited(_repo.setFlag(sessionId, 'preloaded', true).catchError((Object _) {}));
    }
  }

  /// Runs one tick now: measures speaking time and, at a boundary, asks the
  /// server to advance. Called by the timer; tests call it directly.
  @visibleForTesting
  void tickNow() {
    if (closed || row == null) return;
    final now = clock.nowMs();
    final current = engine;
    _measure(current == null ? (row!.state == SessionState.lobby ? _lobbyStretch : null) : _stretchOf(current.at(now)));
    if (current == null) {
      // Lobby: let the server start the exam at the deadline even if nobody ticks.
      if (now - _lastLobbyTickMs > 5000) {
        _lastLobbyTickMs = now;
        unawaited(_repo.tick(sessionId).then<void>((_) {}).catchError((Object _) {}));
      }
      return;
    }
    final snap = current.at(now);
    // Every control changes the version: tick once so the server pushes the mics.
    final key = '${row!.controlVersion}:${snap.paused}:${snap.segment?.index ?? snap.state}';
    if (key != _lastTicked) {
      _lastTicked = key;
      unawaited(_repo.tick(sessionId).then<void>((_) {}).catchError((Object _) {}));
    }
    notifyListeners();
  }

  static const _lobbyStretch = TalkStretch(seg: -1, state: 'lobby', phase: null, paused: false, micA: true, micB: true);

  /// Where the exam is and which mics the server opens (a pause opens both, D-039).
  static TalkStretch? _stretchOf(ExamSnapshot snap) {
    final state = snap.state;
    if (state == SessionState.ended || state == SessionState.aborted || state == SessionState.lobby) return null;
    final segment = snap.segment;
    final open = snap.paused || segment == null;
    return TalkStretch(
      seg: segment?.index ?? -1,
      state: state.name,
      phase: segment?.phase.name,
      paused: snap.paused,
      micA: open || segment.mic.a,
      micB: open || segment.mic.b,
    );
  }

  /// Closes the stretch when it changes and sends it. Evidence, not exam state:
  /// a failed upload is not retried and never disturbs the exam.
  void _measure(TalkStretch? next) {
    final done = _talk.enter(next, clock.nowMs());
    if (done == null) return;
    unawaited(_repo.talkStats(sessionId, [done.toJson()]).catchError((Object _) {}));
  }

  /// Presses or releases "I'm ready".
  Future<void> setReady(bool ready) => _repo.setFlag(sessionId, 'ready', ready);
  /// Turns my recording consent on or off.
  Future<void> setRecording(bool consent) => _repo.setFlag(sessionId, 'recording', consent);
  /// Leaves the session; it ends as aborted for both.
  Future<void> abort() => _repo.abort(sessionId);
  /// Debug builds only: jumps to the next boundary (D-031).
  Future<void> skip() => _repo.skip(sessionId);

  /// Mutes or unmutes myself (it can only close my mic, never open it beyond
  /// what the server allows) and logs it as moderation evidence.
  Future<void> toggleMute() async {
    _set(() => selfMuted = !selfMuted);
    unawaited(_repo.logSelfMute(sessionId, selfMuted).catchError((Object _) {}));
    await _voice.setSelfMuted(selfMuted);
  }

  /// Logs [failure] and shows it (the screen offers to leave).
  void _fail(Object failure, [StackTrace? stack]) {
    debugPrint('LiveSession failed: $failure${stack == null ? '' : '\n$stack'}');
    _set(() => error = failure);
  }

  /// Runs [change] and redraws, unless the session was disposed meanwhile.
  void _set(VoidCallback change) {
    if (_disposed) return;
    change();
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _measure(null); // the stretch in progress when the screen closes
    unawaited(_rowSub?.cancel());
    for (final subscription in _subs) {
      unawaited(subscription.cancel());
    }
    unawaited(_voice.leave());
    levels.dispose();
    super.dispose();
  }
}
