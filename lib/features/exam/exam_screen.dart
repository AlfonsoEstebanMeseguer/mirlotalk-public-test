// The exam itself: lobby lead, Parts 1-4 and feedback, rendered from
// ExamEngine snapshots. Online and offline sessions use this same screen; only
// the clock and the callbacks change (see practice_screen.dart for offline).
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show ValueListenable, mapEquals;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/text_scale.dart';
import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../core/ui/ui_sounds.dart';
import '../../core/voice/voice_service.dart';
import '../../data/content/content_repository.dart';
import '../../data/profile/avatar_repository.dart' show AvatarSource;
import '../../domain/exam/control.dart';
import '../../domain/exam/engine.dart';
import '../../domain/exam/models.dart';
import '../../domain/exam/timeline.dart';
import '../../domain/feedback/peer_rating.dart';
import '../../data/safety/safety_repository.dart' show ReportContext;
import '../../domain/agenda/agenda.dart' show CompanionLink;
import 'control/control_panel.dart';
import 'control/exam_control.dart';
import 'cue_player.dart';
import 'reader_player.dart';
import 'widgets/bubble_diagram.dart';
import 'widgets/exam_widgets.dart';
import '../../core/telemetry/telemetry.dart';

/// The exam screen, for live and offline sessions alike (see the file header).
class ExamScreen extends ConsumerStatefulWidget {
  const ExamScreen({
    super.key,
    required this.engine,
    required this.myName,
    required this.partnerName,
    required this.nowMs,
    required this.onAbandon,
    required this.onExit,
    this.partnerLeft = false,
    this.simulatedPartner = false,
    this.selfMuted = false,
    this.onToggleMute,
    this.onFinishTurn,
    this.onDebugSkip,
    this.readerFiles = const {},
    this.inCall = false,
    this.photoFiles = const {},
    this.myAvatar,
    this.partnerAvatar,
    this.control,
    this.onRate,
    this.onReport,
    this.companion,
    this.voiceLevels,
    this.micIssue,
  });

  final ExamEngine engine;
  final String myName;
  final String partnerName;

  /// Profile photos for the candidate cards; null (offline practice) = initials.
  final AvatarSource? myAvatar;
  final AvatarSource? partnerAvatar;

  /// Server-aligned clock in a live session, local clock offline.
  final int Function() nowMs;
  final Future<void> Function() onAbandon;
  final VoidCallback onExit;
  final bool partnerLeft;
  final bool simulatedPartner;

  /// The user's own mute (live sessions only; offline there is no mic).
  final bool selfMuted;
  final VoidCallback? onToggleMute;

  /// "Done" (D-083): ends the speaking window with this segment index early
  /// and goes to the next question. Null = no button.
  final Future<void> Function(int segment)? onFinishTurn;

  /// Debug builds only: jump to the next segment (D-031).
  final VoidCallback? onDebugSkip;

  /// Examiner audio downloaded for this exam (stepId -> file, D-033).
  final Map<String, String> readerFiles;

  /// A live call is running: its voice engine owns the audio session (D-048).
  final bool inCall;

  /// Part 2 photo id -> downloaded image; missing ones show their caption.
  final Map<String, String> photoFiles;

  /// Pro exam controls (D-039); null = nobody leads this exam.
  final ExamControlHandle? control;

  /// Saves the private feedback rubric for the partner (live sessions only).
  final Future<void> Function(PeerRating rating)? onRate;

  /// Report or block the partner (live sessions only, D-044).
  final void Function(ReportContext where)? onReport;

  /// "Add to partners" / "Repeat with…" at the end (live sessions only, D-046).
  final CompanionHandle? companion;

  /// How loud each of us is (live sessions only): the rings and bars on the
  /// candidate cards, and the "we can't hear you" warning.
  final ValueListenable<VoiceLevels>? voiceLevels;

  /// Why my open microphone cannot work (live sessions only); null when fine.
  final MicIssue? micIssue;

  @override
  ConsumerState<ExamScreen> createState() => _ExamScreenState();
}

/// What the end of a live exam can do with the partner (D-046).
class CompanionHandle {
  const CompanionHandle({required this.status, required this.add, required this.repeat});
  final Future<CompanionLink> Function() status;
  final Future<CompanionLink> Function() add;

  /// Leaves the session and opens the invitation to this partner.
  final VoidCallback repeat;
}

class _ExamScreenState extends ConsumerState<ExamScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late ExamSnapshot _snap;

  /// The part on screen and whether the last change went forward (page turn).
  int _shownPart = 0;
  bool _partForward = true;
  /// Segment + whether the start lead is still running. The first segment
  /// (the examiner's greeting) already begins during the 3 s lead, when the
  /// reader must stay silent: keying on the segment alone never cued it once
  /// the lead ended, so the greeting was skipped.
  String? _lastCue;
  Diagram? _diagram;

  ExamEngine get _engine => widget.engine;
  // Created up front: a lazy field first touched in dispose() would use ref
  // after unmount (screen opened and closed in the feedback, never playing).
  // Rebuilt when the exam's audio arrives later (D-057).
  late ReaderPlayer _player;

  /// Start / time-up beeps (D-058), and the speaking window they belong to:
  /// the index of the one running (null outside one). A resume or a time
  /// change keeps it, so only a new window beeps "start"; a control that
  /// moves the exam out of it clears it, so only time running out beeps "end".
  late CuePlayer _cues;
  int? _speakIn;

  int _lastNotice = 0;

  /// The segment a "Done" was sent for, so a double tap sends it once.
  int? _finishing;

  /// The live snapshot for the "More" sheet, which outlives a single build.
  late final ValueNotifier<ExamSnapshot> _snapNotifier = ValueNotifier(_snap);

  /// My level and my partner's, split out of [ExamScreen.voiceLevels] so each
  /// card listens to its own.
  final _myLevel = ValueNotifier<double>(0);
  final _partnerLevel = ValueNotifier<double>(0);

  /// "We can't hear you" (as call apps warn): since when my mic has been open
  /// and when I was last heard, on the exam clock; [_silent] is shown.
  int? _micOpenSinceMs;
  int _heardAtMs = 0;
  bool _silent = false;

  @override
  void initState() {
    super.initState();
    _player = ref.read(readerPlayerFactoryProvider)(widget.readerFiles, inCall: widget.inCall);
    _cues = ref.read(cuePlayerFactoryProvider)(inCall: widget.inCall);
    _snap = _engine.at(widget.nowMs());
    _ticker = createTicker((_) => _onTick())..start();
    _lastNotice = widget.control?.notice?.id ?? 0;
    widget.control?.addListener(_onControl);
    widget.voiceLevels?.addListener(_onLevels);
  }

  void _onLevels() {
    final levels = widget.voiceLevels!.value;
    _myLevel.value = levels.me;
    _partnerLevel.value = levels.partner;
    if (levels.me > micHeardLevel) _heardAtMs = widget.nowMs();
  }

  /// Updates the "we can't hear you" warning; called every frame, cheap.
  void _checkSilence(ExamSnapshot snap) {
    final open = widget.inCall && widget.voiceLevels != null && widget.micIssue == null && !widget.selfMuted && !snap.paused && snap.myMicOn && !snap.readerSpeaking;
    final now = widget.nowMs();
    if (!open) {
      _micOpenSinceMs = null;
    } else {
      _micOpenSinceMs ??= now;
    }
    // On my own turn a few seconds of silence are telling; with both mics
    // open (Parts 3 and 4) the partner may simply be talking, so wait longer.
    final myTurn = snap.turnOwner == _engine.myRole;
    final limit = myTurn ? micSilentMyTurnMs : micSilentOpenMs;
    final since = _micOpenSinceMs;
    final silent = since != null && now - math.max(since, _heardAtMs) > limit;
    if (silent != _silent) setState(() => _silent = silent);
  }

  @override
  void didUpdateWidget(ExamScreen old) {
    super.didUpdateWidget(old);
    if (old.control != widget.control) {
      old.control?.removeListener(_onControl);
      widget.control?.addListener(_onControl);
    }
    if (old.voiceLevels != widget.voiceLevels) {
      old.voiceLevels?.removeListener(_onLevels);
      widget.voiceLevels?.addListener(_onLevels);
    }
    // A control moved the clock or the timeline (or a debug skip): re-cue the
    // reader even if the segment index is the same (repeat question).
    if (old.engine != widget.engine) {
      _lastCue = null;
      _finishing = null;
      _snap = _engine.at(widget.nowMs());
      if (_snap.segment?.index != _speakIn) _speakIn = null;
    }
    // D-057: when switching exam the screen is built before its audio is
    // downloaded. A reader made from the empty (or the previous exam's) files
    // stayed silent for the whole exam: rebuild it and re-cue the current step.
    if (!mapEquals(old.readerFiles, widget.readerFiles) || old.inCall != widget.inCall) {
      final stale = _player;
      unawaited(stale.stop().then((_) => stale.dispose()));
      _player = ref.read(readerPlayerFactoryProvider)(widget.readerFiles, inCall: widget.inCall);
      _lastCue = null;
    }
    if (old.inCall != widget.inCall) {
      unawaited(_cues.dispose());
      _cues = ref.read(cuePlayerFactoryProvider)(inCall: widget.inCall);
    }
  }

  /// Toast for what the leader did, once per notice.
  void _onControl() {
    final notice = widget.control?.notice;
    if (!mounted) return;
    setState(() {});
    if (notice == null || notice.id == _lastNotice) return;
    _lastNotice = notice.id;
    if (notice.byMe && notice.op != 'transfer') return;
    final l10n = context.l10n;
    final text = switch (notice.op) {
      'transfer' => widget.control!.iAmLeader ? l10n.noticeLeaderYou : l10n.noticeLeader(notice.actorName),
      'pause' => l10n.noticePause(notice.actorName),
      'resume' => l10n.noticeResume(notice.actorName),
      'skip_reader' => l10n.noticeSkipReader(notice.actorName),
      'next_step' => l10n.noticeNextStep(notice.actorName),
      'prev_step' => l10n.noticePrevStep(notice.actorName),
      'next_part' => l10n.noticeNextPart(notice.actorName),
      'end_exam' => l10n.noticeEndExam(notice.actorName),
      'repeat_step' => l10n.noticeRepeat(notice.actorName),
      'go_to_part' => l10n.noticeGoToPart(notice.actorName),
      'switch_exam' => l10n.noticeSwitchExam(notice.actorName),
      'finish_turn' => l10n.noticeFinishTurn(notice.actorName),
      _ => l10n.noticeTime(notice.actorName),
    };
    // Queued, not replacing: each leader action is its own notice.
    ScaffoldMessenger.of(context).showSnackBar(feedbackSnackBar(text));
  }

  /// Runs every frame: rebuilds only when something visible changed (segment,
  /// second, state, pause), plays the cues and starts the reader audio of a new
  /// segment at the offset the shared clock says.
  void _onTick() {
    final next = _engine.at(widget.nowMs());
    final cueKey = '${next.segment?.index}|${next.startsInMs > 0}';
    final changedSegment = cueKey != _lastCue;
    // Rebuild on segment change or when the visible second changes; not every frame.
    if (changedSegment ||
        (next.phase.remainingMs ~/ 1000) != (_snap.phase.remainingMs ~/ 1000) ||
        next.state != _snap.state ||
        (next.startsInMs ~/ 1000) != (_snap.startsInMs ~/ 1000) ||
        next.paused != _snap.paused) {
      if (next.paused && !_snap.paused) unawaited(_player.stop());
      if (next.segment?.phase == Phase.speak &&
          next.phase.remainingMs <= 10000 &&
          _snap.phase.remainingMs > 10000 &&
          next.phase.remainingMs > 0) {
        HapticFeedback.lightImpact(); // 10 s left: one soft tap, never a blinking alarm
      }
      setState(() => _snap = next);
      _snapNotifier.value = next;
    }
    _cue(next);
    _checkSilence(next);
    if (changedSegment) {
      _lastCue = cueKey;
      final cue = _engine.readerCue(next);
      final player = _player;
      // A jump may land outside the reader while the previous file still plays.
      unawaited(player.stop());
      if (cue != null) {
        unawaited(player.play(cue.step, Duration(milliseconds: cue.offsetMs)));
      }
      final id = _engine.diagramId(next);
      if (id != null && _diagram?.id != id) {
        unawaited(
          ref.read(contentRepositoryProvider).diagram(id).then((d) {
            if (mounted) setState(() => _diagram = d);
          }),
        );
      }
    }
  }

  /// Beeps when a speaking window opens (its clock starts) and when its time
  /// runs out. Nothing while paused or in the start lead.
  void _cue(ExamSnapshot next) {
    if (next.paused || next.startsInMs > 0) return;
    final seg = next.segment;
    final muted = ref.read(examCuesMutedProvider);
    if (_speakIn != null && seg?.index != _speakIn) {
      _speakIn = null;
      if (!muted) unawaited(_cues.play(Cue.end));
    }
    if (seg != null && seg.phase == Phase.speak && _speakIn != seg.index) {
      _speakIn = seg.index;
      if (!muted) unawaited(_cues.play(Cue.start));
    }
  }

  /// The clock counts the speaking window only (D-058): while the examiner
  /// reads it stands full at the window to come; a narration has none.
  ({int remaining, int total, bool standby})? _clock() {
    final seg = _snap.segment!;
    if (_snap.thinking) return (remaining: seg.endMs - _snap.elapsedMs, total: _snap.step!.prepSec * 1000, standby: false);
    if (seg.phase == Phase.speak) return (remaining: seg.endMs - _snap.elapsedMs, total: seg.durationMs, standby: false);
    final segs = _engine.timeline.segments;
    final next = seg.index + 1 < segs.length ? segs[seg.index + 1] : null;
    if (next == null || next.stepId != seg.stepId || next.phase != Phase.speak) return null;
    return (remaining: next.durationMs, total: next.durationMs, standby: true);
  }

  @override
  void dispose() {
    widget.control?.removeListener(_onControl);
    widget.voiceLevels?.removeListener(_onLevels);
    _ticker.dispose();
    _snapNotifier.dispose();
    _myLevel.dispose();
    _partnerLevel.dispose();
    unawaited(_player.dispose());
    unawaited(_cues.dispose());
    super.dispose();
  }

  /// Asks for confirmation (with the 5 s countdown), then leaves the exam.
  Future<void> _abandon() async {
    if (await showAbandonSheet(context, partnerName: widget.partnerName)) {
      await widget.onAbandon();
    }
  }

  /// The card of candidate [role]: me or my partner.
  ParticipantInfo _info(Role role) => role == _engine.myRole
      ? ParticipantInfo(name: widget.myName, role: role, isMe: true, avatar: widget.myAvatar)
      : ParticipantInfo(name: widget.partnerName, role: role, isMe: false, avatar: widget.partnerAvatar);

  bool get _leader => widget.control?.iAmLeader ?? false;

  /// A UI sound, only outside a call: the call's voice engine owns the audio
  /// session there (D-048), and the exam cues already mark each turn.
  void _sound(UiSound sound) {
    if (!widget.inCall) ref.read(uiSoundsProvider).play(sound);
  }

  /// How far into the current part (for the progress segment), 0..1.
  double _partFraction() {
    final segment = _snap.segment;
    if (segment == null) return 0;
    final partSegments = _engine.timeline.segments.where((other) => other.part == segment.part);
    final start = partSegments.first.startMs, end = partSegments.last.endMs;
    return end <= start ? 0 : (_snap.elapsedMs - start) / (end - start);
  }

  /// Opens the "More" sheet: text, timer, Pro controls, report and leave.
  void _openMore() => showExamMoreSheet(
        context,
        control: widget.control!,
        snap: _snapNotifier,
        exam: _engine.exam,
        onAbandon: _abandon,
        onReport: widget.onReport == null ? null : () => widget.onReport!(ReportContext.exam),
      );

  // The exam keeps the full text size (the rest of the app is smaller).
  @override
  Widget build(BuildContext context) => ExamTextScale(child: _buildExam(context));

  Widget _buildExam(BuildContext context) {
    final l10n = context.l10n;
    final cuesMuted = ref.watch(examCuesMutedProvider);
    final timerVisible = ref.watch(examTimerVisibleProvider);
    if (widget.partnerLeft) return _Message(text: l10n.partnerLeft, action: l10n.backHome, onAction: widget.onExit, mood: PicoMood.listen);
    if (_snap.state == SessionState.ended) {
      return _Message(
        text: l10n.examFinished,
        action: l10n.backHome,
        onAction: widget.onExit,
        mood: PicoMood.celebrate,
        extra: widget.companion == null ? null : _CompanionCard(handle: widget.companion!, partnerName: widget.partnerName),
      );
    }
    if (_snap.state == SessionState.feedback) {
      return _Feedback(
        remainingMs: _snap.phase.remainingMs,
        totalMs: _engine.feedbackEndsAtMs - (_engine.examStartedAtMs + _engine.timeline.totalMs),
        summary: l10n.examSummaryLine(_engine.exam.level.code, _engine.exam.topic, (_engine.timeline.totalMs / 60000).round()),
        partnerName: widget.partnerName,
        partnerRole: _engine.myRole.other,
        onEnd: widget.onExit,
        onRate: widget.onRate,
        onReport: widget.onReport == null ? null : () => widget.onReport!(ReportContext.feedback),
        companion: widget.companion,
        simulatedPartner: widget.simulatedPartner,
      );
    }
    if (_snap.pauseReason == pausedForSwitch) return _Switching(text: l10n.switchingExam);

    final part = _snap.part!;
    // Which way the parts are travelling (the leader can go back a part).
    if (part.index != _shownPart) {
      _partForward = part.index > _shownPart;
      _shownPart = part.index;
    }
    final step = _snap.step!;
    final lead = _snap.startsInMs > 0;
    final clock = lead ? null : _clock();
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppSpace.screen, 12, AppSpace.screen, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExamHeader(
                partIndex: part.index,
                title: part.title,
                remainingMs: lead ? _snap.startsInMs : (clock?.remaining ?? 0),
                totalMs: lead ? 3000 : (clock?.total ?? 0),
                partFraction: _partFraction(),
                paused: _snap.paused,
                standby: clock?.standby ?? false,
                idle: !lead && clock == null,
                timerVisible: timerVisible,
                onToggleTimer: () {
                  _sound(UiSound.toggle);
                  ref.read(examTimerVisibleProvider.notifier).toggle();
                  Telemetry.instance.track(AppEvent.timerToggleUsed, properties: {'visible': !timerVisible});
                },
                cuesMuted: cuesMuted,
                onToggleCues: () => ref.read(examCuesMutedProvider.notifier).toggle(),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (_snap.paused) _pausedBanner(),
                    if (widget.micIssue != null || _silent) _micBanner(),
                    if (lead) _StartCountdown(seconds: (_snap.startsInMs / 1000).ceil()),
                    // "Page turn" between parts, along one path: going forward the new
                    // part comes in from the right and the old one leaves to the left;
                    // the leader's "previous" reverses it. A cross-fade under reduced motion.
                    DirectionalSwitcher(
                      duration: AppMotion.part,
                      forward: _partForward,
                      child: KeyedSubtree(key: ValueKey(part.index), child: _partBody(part, step)),
                    ),
                    const SizedBox(height: 12),
                  ]),
                ),
              ),
              _bottom(),
            ],
          ),
        ),
      ),
    );
  }

  /// The body of [part] at [step]: the candidate cards, then what that part
  /// shows (questions, photos, the diagram, questions left).
  Widget _partBody(Part part, ExamStep step) {
    final l10n = context.l10n;
    final palette = context.palette;
    final me = _engine.myRole;
    final owner = _snap.turnOwner;
    final reader = _snap.readerSpeaking;
    final textVisible = ref.watch(examTextVisibleProvider);
    final children = <Widget>[];
    if (_snap.thinking) {
      children.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Center(child: Overline(l10n.thinkingTime, color: palette.link)),
      ));
    }
    final micA = _snap.paused || _snap.phase.mic.forRole(Role.a);
    final micB = _snap.paused || _snap.phase.mic.forRole(Role.b);

    String? listening(Role role) => owner != null && owner != role ? l10n.statusListening : null;

    if (part.index <= 2) {
      children.add(CandidateStrip(
        a: _info(Role.a),
        b: _info(Role.b),
        activeA: owner == Role.a,
        activeB: owner == Role.b,
        micA: micA,
        micB: micB,
        statusA: listening(Role.a),
        statusB: listening(Role.b),
        levelA: _level(Role.a),
        levelB: _level(Role.b),
      ));
      if (owner == me) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Center(child: TurnChip(key: ValueKey('turn-${_snap.segment?.index}'), text: l10n.yourTurnNow, color: palette.role(me))),
        ));
      } else if (owner != null) {
        children.add(Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Center(
            child: Text(l10n.listeningTo(widget.partnerName),
                style: AppType.subhead.copyWith(color: palette.textSecondary)),
          ),
        ));
      }
    }

    final question = QuestionCard(
      text: step.text,
      visible: textVisible,
      speaking: reader && !_snap.paused,
      onToggle: () {
        _sound(UiSound.toggle);
        ref.read(examTextVisibleProvider.notifier).toggle();
        Telemetry.instance.track(AppEvent.textToggleUsed, properties: {'visible': !textVisible});
      },
      title: part.index == 2 ? l10n.examinerQuestion : null,
      booklet: part.index == 2,
      addressee: part.index == 4 ? _addressee(step) : null,
    );

    if (part.index == 2) {
      // The question first, then the photos it is about.
      children.addAll([const SizedBox(height: 14), question]);
      final assets = _engine.visibleAssets(_snap);
      if (assets.isNotEmpty) {
        final ownerName = _photoOwner() == me ? l10n.you : widget.partnerName;
        // Who marks now: the candidate the step speaks to, in their colour,
        // from the examiner's question to the end of their answer (D-106). With
        // a simulated partner the one person on the device marks for both.
        final turnRole = switch (step.target) { Target.a => Role.a, Target.b => Role.b, _ => null };
        final myTurn = turnRole != null && (turnRole == me || widget.simulatedPartner);
        final caption = switch (assets.length) {
          1 => l10n.describesPhoto(ownerName),
          2 => l10n.comparesPhotos(ownerName),
          _ => l10n.choosesTwoPhotos(ownerName),
        };
        children.addAll([
          const SizedBox(height: 14),
          PhotoGrid(
            // Keyed: the "Your turn" row appears above it when the examiner
            // stops talking, and without a key that shift rebuilt the grid
            // and wiped the rings mid-turn (D-106).
            key: const ValueKey('part2-photos'),
            assets: assets,
            files: widget.photoFiles,
            // Only on the marker's turn (question and answer), in their colour;
            // the rings go when the turn is over (D-086).
            ringColor: myTurn ? palette.role(turnRole) : null,
            turn: step.id,
            maxRings: assets.length < 2 ? assets.length : 2,
            onMark: () => _sound(UiSound.select),
          ),
          const SizedBox(height: 6),
          Text(caption, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textSecondary)),
          if (myTurn) Text(l10n.photoRingsHint, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary)),
        ]);
      }
    }

    if (part.index == 3) {
      final openSteps = part.steps.where((candidate) => candidate.kind == StepKind.open).toList();
      final isDecision = openSteps.length > 1 && step.id == openSteps.last.id;
      if (openSteps.length > 1) {
        children.add(AppSegmented<bool>(
          height: 46,
          items: [
            SegmentItem(false, l10n.discussionPhase((openSteps.first.durationSec / 60).round()), dot: !isDecision ? palette.link : null),
            SegmentItem(true, l10n.decisionPhase((openSteps.last.durationSec / 60).round()), dot: isDecision ? palette.link : null),
          ],
          selected: isDecision,
          onChanged: null,
        ));
        children.add(const SizedBox(height: 12));
      }
      children.add(CandidateStrip(a: _info(Role.a), b: _info(Role.b), activeA: !reader, activeB: !reader, micA: micA, micB: micB, levelA: _level(Role.a), levelB: _level(Role.b)));
      children.add(const SizedBox(height: 14));
      if (_diagram != null) children.add(BubbleDiagram(diagram: _diagram!, showDecision: isDecision));
    }

    if (part.index == 4) {
      children.add(CandidateStrip(a: _info(Role.a), b: _info(Role.b), activeA: !reader, activeB: !reader, micA: micA, micB: micB, levelA: _level(Role.a), levelB: _level(Role.b)));
    }

    if (part.index != 2) children.addAll([const SizedBox(height: 14), question]);
    if (part.index == 4) {
      final idx = part.steps.indexWhere((candidate) => candidate.id == step.id);
      // A hand-over to the partner (D-083) is part of the same question.
      final left = part.steps.skip(idx + 1).where((candidate) => candidate.kind == StepKind.open && !candidate.id.endsWith('-follow')).length;
      children.add(Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text(l10n.questionsLeft(left), textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary)),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }

  /// The live level of [role] in a call; null offline (the rings breathe).
  ValueListenable<double>? _level(Role role) => widget.voiceLevels == null ? null : (role == _engine.myRole ? _myLevel : _partnerLevel);

  /// Whose photos are on screen in Part 2 (A when there are none yet).
  Role _photoOwner() => _engine.photoStep(_snap)?.target == Target.b ? Role.b : Role.a;

  /// Who [step] is addressed to, from my side ("you", the partner, both); null for a narration.
  String? _addressee(ExamStep step) {
    final l10n = context.l10n;
    return switch (step.target) {
      Target.both => l10n.addressedToBoth,
      Target.a => _engine.myRole == Role.a ? l10n.addressedToYou : l10n.addressedTo(widget.partnerName),
      Target.b => _engine.myRole == Role.b ? l10n.addressedToYou : l10n.addressedTo(widget.partnerName),
      null => null,
    };
  }

  /// The microphone warning: no permission, no device, or open but silent.
  Widget _micBanner() {
    final palette = context.palette;
    final l10n = context.l10n;
    final (title, body) = switch (widget.micIssue) {
      MicIssue.noPermission => (l10n.micNoPermissionTitle, l10n.micNoPermissionBody),
      MicIssue.noDevice => (l10n.micNoDeviceTitle, l10n.micNoDeviceBody),
      null => (l10n.micSilentTitle, l10n.micSilentBody),
    };
    return Padding(
      key: Key(widget.micIssue == null ? 'exam-mic-silent' : 'exam-mic-issue'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        liveRegion: true,
        child: Tile(
          color: palette.surfaceMuted,
          border: palette.warn,
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(AppIcons.micOff, color: palette.warn, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: AppType.headline.copyWith(color: palette.textPrimary)),
                const SizedBox(height: 2),
                Text(body, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  /// The banner shown while the leader has paused the exam.
  Widget _pausedBanner() {
    final palette = context.palette;
    final l10n = context.l10n;
    final by = _leader ? l10n.you : (widget.control?.partnerName ?? '');
    return Padding(
      key: const Key('exam-paused'),
      padding: const EdgeInsets.only(bottom: 14),
      child: Tile(
        color: palette.surfaceMuted,
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: palette.overlay, shape: BoxShape.circle),
            child: Icon(AppIcons.pause, color: palette.textPrimary, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(l10n.pausedTitle, style: AppType.headline.copyWith(color: palette.textPrimary)),
              Text(l10n.pausedBy(by), style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
            ]),
          ),
          if (_leader)
            FilledButton(
              key: const Key('exam-resume'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => runControl(context, () => widget.control!.control(const Resume())),
              child: Text(l10n.controlResume),
            ),
        ]),
      ),
    );
  }

  /// Whether "Done" is offered now: in a speaking window, running, and either
  /// my mic is open (my turn, or a conversation part) or the partner is
  /// simulated (then I play both candidates).
  bool get _canFinish {
    final seg = _snap.segment;
    if (widget.onFinishTurn == null || seg == null || seg.phase != Phase.speak) return false;
    if (_snap.paused || _snap.startsInMs > 0) return false;
    return widget.simulatedPartner || _snap.phase.mic.forRole(_engine.myRole);
  }

  /// Sends "Done" for the current speaking window, once.
  Future<void> _finishTurn() async {
    final seg = _snap.segment;
    if (seg == null || _finishing == seg.index) return;
    _finishing = seg.index;
    unawaited(HapticFeedback.mediumImpact());
    try {
      await widget.onFinishTurn!(seg.index);
    } catch (e) {
      _finishing = null;
      if (mounted) showError(context, e);
    }
  }

  /// The "Done" button above the dock (D-083).
  Widget _finishButton() {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Tooltip(
        message: l10n.finishTurnHint,
        child: FilledButton.icon(
          key: const Key('exam-finish'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _finishing == _snap.segment?.index ? null : _finishTurn,
          icon: const Icon(AppIcons.check, size: 18),
          label: Text(l10n.finishTurn),
        ),
      ),
    );
  }

  /// "Done" (when it applies), the mic line and the dock.
  Widget _bottom() => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_canFinish) _finishButton(),
        _dock(),
      ]);

  /// Mic line + the dock: the leader's controls, or (everyone else) mute and leave.
  Widget _dock() {
    final palette = context.palette;
    final l10n = context.l10n;
    final on = _snap.myMicOn && !widget.selfMuted;
    final mic = StatusDot(
      text: widget.selfMuted ? l10n.micOffShort : (on ? l10n.micOnShort : l10n.micListening),
      color: on ? palette.success : palette.textTertiary,
      style: AppType.headline.copyWith(fontSize: 15),
    );
    final control = widget.control;
    final leaderInfo = control != null && control.hasLeader
        ? Row(key: const Key('exam-leader'), mainAxisSize: MainAxisSize.min, children: [
            Icon(AppIcons.crown, size: 15, color: palette.pro),
            const SizedBox(width: 6),
            Flexible(
              child: Text(control.iAmLeader ? l10n.leaderYou : l10n.leaderOther(control.partnerName),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(color: palette.textSecondary)),
            ),
          ])
        : null;
    final mute = widget.onToggleMute == null
        ? null
        : RoundIconButton(
            key: const Key('exam-mute'),
            tooltip: widget.selfMuted ? l10n.unmuteMe : l10n.muteMe,
            icon: widget.selfMuted ? AppIcons.micOff : AppIcons.mic,
            color: widget.selfMuted ? palette.danger : palette.textPrimary,
            onPressed: widget.onToggleMute,
          );
    final debug = widget.onDebugSkip == null
        ? null
        : RoundIconButton(key: const Key('exam-debug-skip'), tooltip: l10n.debugSkip, icon: AppIcons.next, onPressed: widget.onDebugSkip);

    if (_leader) {
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Row(children: [
            Expanded(child: mic),
            Icon(AppIcons.crown, size: 15, color: palette.pro),
            const SizedBox(width: 6),
            Flexible(child: Text(l10n.dockTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(color: palette.textSecondary))),
            if (mute != null) ...[const SizedBox(width: 8), mute],
            if (debug != null) ...[const SizedBox(width: 8), debug],
          ]),
        ),
        LeaderDock(control: control!, snap: _snap, exam: _engine.exam, onMore: _openMore),
      ]);
    }
    return Glass(
      radius: 40,
      padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 8, 8),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            mic,
            if (leaderInfo != null) Padding(padding: const EdgeInsets.only(top: 2), child: leaderInfo),
          ]),
        ),
        if (mute != null) ...[const SizedBox(width: 8), mute],
        if (debug != null) ...[const SizedBox(width: 8), debug],
        if (widget.onReport != null) ...[
          const SizedBox(width: 8),
          RoundIconButton(
            key: const Key('exam-report'),
            tooltip: l10n.reportOrBlock,
            icon: AppIcons.report,
            onPressed: () => widget.onReport!(ReportContext.exam),
          ),
        ],
        const SizedBox(width: 8),
        RoundIconButton(key: const Key('exam-abandon'), tooltip: l10n.abandon, icon: AppIcons.leave, color: palette.danger, onPressed: _abandon),
      ]),
    );
  }
}

class _Feedback extends StatefulWidget {
  const _Feedback({
    required this.remainingMs,
    required this.totalMs,
    required this.summary,
    required this.partnerName,
    required this.partnerRole,
    required this.onEnd,
    this.onRate,
    this.onReport,
    this.companion,
    this.simulatedPartner = false,
  });
  final int remainingMs;
  final int totalMs;
  final String summary;
  final String partnerName;
  final Role partnerRole;
  final VoidCallback onEnd;
  final Future<void> Function(PeerRating rating)? onRate;
  final VoidCallback? onReport;
  final CompanionHandle? companion;

  /// Practice with the simulated partner: the rating is still there to
  /// practise it, but nobody receives it (no "only they will see it") and
  /// there is nobody to report.
  final bool simulatedPartner;

  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  var _rating = const PeerRating();
  final _ideas = PageController();
  int _idea = 0;

  @override
  void dispose() {
    _ideas.dispose();
    super.dispose();
  }

  /// Scores [criterion] with [score] and saves the rating at once; a failed
  /// save is shown as a snackbar (the score stays on screen).
  void _rate(Criterion criterion, int score) {
    setState(() => _rating = _rating.withScore(criterion, score));
    HapticFeedback.selectionClick();
    final save = widget.onRate;
    if (save != null) {
      save(_rating).catchError((Object e) {
        if (mounted) showError(context, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final ideas = [l10n.feedbackIdea1, l10n.feedbackIdea2, l10n.feedbackIdea3];
    final frac = widget.totalMs <= 0 ? 0.0 : (widget.remainingMs / widget.totalMs).clamp(0.0, 1.0);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              // The side margin lives inside the scroll view: clipping at its
              // edges would cut the neumorphic shadows into dark wedges.
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen, vertical: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    // Pico congratulates both while they give each other feedback.
                    const Pico(key: Key('feedback-pico'), size: 84, mood: PicoMood.celebrate),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l10n.examFinished, style: AppType.title1.copyWith(fontSize: 28, color: palette.textPrimary)),
                        Text(widget.summary, maxLines: 2, overflow: TextOverflow.ellipsis,
                            style: AppType.body.copyWith(color: palette.textSecondary)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 18),
                  Tile(
                    padding: const EdgeInsets.all(18),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Overline(l10n.feedbackTime),
                          const SizedBox(height: 4),
                          StatusDot(text: l10n.micsOpenBoth, color: palette.success, style: AppType.body),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(value: frac, minHeight: 6, color: palette.link, backgroundColor: palette.overlay),
                          ),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      Text(formatShort(widget.remainingMs), style: AppType.timer.copyWith(fontSize: 40, height: 1, color: palette.textPrimary)),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  Text(l10n.feedbackIdeasTitle, style: AppType.title2.copyWith(color: palette.textPrimary)),
                  const SizedBox(height: 12),
                  // One idea at a time, centred; swipe for the next (no half card peeking in).
                  SizedBox(
                    height: 176,
                    child: PageView.builder(
                      key: const Key('feedback-ideas'),
                      controller: _ideas,
                      clipBehavior: Clip.none,
                      itemCount: ideas.length,
                      onPageChanged: (i) => setState(() => _idea = i),
                      itemBuilder: (context, i) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: PaperCard(
                          label: '${i + 1} / ${ideas.length}',
                          child: Text(ideas[i], maxLines: 4, overflow: TextOverflow.ellipsis, style: AppType.question.copyWith(fontSize: 15, height: 1.3, color: palette.onPaper)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    for (var i = 0; i < ideas.length; i++)
                      AnimatedContainer(
                        duration: AppMotion.smooth,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: i == _idea ? 18 : 6,
                        height: 6,
                        decoration: BoxDecoration(color: i == _idea ? palette.textPrimary : palette.overlay, borderRadius: BorderRadius.circular(3)),
                      ),
                  ]),
                  const SizedBox(height: 18),
                  _Rubric(
                    partnerName: widget.partnerName,
                    color: palette.role(widget.partnerRole),
                    rating: _rating,
                    onRate: _rate,
                    private: !widget.simulatedPartner,
                  ),
                  if (widget.companion != null) ...[
                    const SizedBox(height: 14),
                    _CompanionCard(handle: widget.companion!, partnerName: widget.partnerName),
                  ],
                  if (widget.onReport != null && !widget.simulatedPartner)
                    Center(
                      child: TextButton.icon(
                        key: const Key('feedback-report'),
                        style: TextButton.styleFrom(foregroundColor: palette.textSecondary),
                        onPressed: widget.onReport,
                        icon: const Icon(AppIcons.report, size: 16),
                        label: Text(l10n.reportPartner(widget.partnerName)),
                      ),
                    ),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.screen),
              child: FilledButton(key: const Key('feedback-end'), onPressed: widget.onEnd, child: Text(l10n.endFeedback)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// "Valora a marta": the four speaking criteria, five dots each. Private.
class _Rubric extends StatelessWidget {
  const _Rubric({required this.partnerName, required this.color, required this.rating, required this.onRate, this.private = true});
  final String partnerName;

  /// Whether the partner receives it ("only they will see it").
  final bool private;
  final Color color;
  final PeerRating rating;
  final void Function(Criterion criterion, int score) onRate;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final names = {
      Criterion.grammar: l10n.criterionGrammar,
      Criterion.discourse: l10n.criterionDiscourse,
      Criterion.pronunciation: l10n.criterionPronunciation,
      Criterion.interaction: l10n.criterionInteraction,
    };
    return Tile(
      key: const Key('feedback-rubric'),
      padding: const EdgeInsetsDirectional.fromSTEB(18, 16, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(l10n.ratePartner(partnerName), style: AppType.headline.copyWith(fontSize: 19, color: palette.textPrimary)),
        if (private) ...[
        const SizedBox(height: 2),
        Row(children: [
          Icon(AppIcons.lock, size: 13, color: palette.textTertiary),
          const SizedBox(width: 4),
          Flexible(child: Text(l10n.onlyTheySee(partnerName), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(color: palette.textTertiary))),
        ]),
        ],
        const SizedBox(height: 6),
        for (final criterion in Criterion.values)
          Row(children: [
            Expanded(child: Text(names[criterion]!, style: AppType.body.copyWith(color: palette.textPrimary))),
            for (var score = PeerRating.min; score <= PeerRating.max; score++)
              Semantics(
                button: true,
                selected: (rating.of(criterion) ?? 0) >= score,
                label: '${names[criterion]}: $score / ${PeerRating.max}',
                excludeSemantics: true,
                onTap: () => onRate(criterion, score),
                child: Pressable(
                  key: Key('rate-${criterion.name}-$score'),
                  semanticButton: false, // described by the Semantics above
                  pressedScale: 0.8,
                  onTap: () => onRate(criterion, score),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(shape: BoxShape.circle, color: (rating.of(criterion) ?? 0) >= score ? color : palette.overlay),
                    ),
                  ),
                ),
              ),
          ]),
      ]),
    );
  }
}

class _Switching extends StatelessWidget {
  const _Switching({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(text, key: const Key('exam-switching'), textAlign: TextAlign.center, style: AppType.body.copyWith(color: context.palette.textPrimary)),
          ]),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action, required this.onAction, this.mood = PicoMood.idle, this.extra});
  final String text;
  final String action;
  final VoidCallback onAction;
  final PicoMood mood;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: Pico(size: 150, mood: mood)),
            const SizedBox(height: 20),
            Text(text, textAlign: TextAlign.center, style: AppType.title1.copyWith(color: palette.textPrimary)),
            if (extra != null) ...[const SizedBox(height: 20), extra!],
            const SizedBox(height: 28),
            FilledButton(onPressed: onAction, child: Text(action)),
          ]),
        ),
      ),
    );
  }
}

/// "Would you repeat?": add the partner to my companions; once both have, repeat with them.
class _CompanionCard extends StatefulWidget {
  const _CompanionCard({required this.handle, required this.partnerName});
  final CompanionHandle handle;
  final String partnerName;
  @override
  State<_CompanionCard> createState() => _CompanionCardState();
}

class _CompanionCardState extends State<_CompanionCard> {
  CompanionLink? _link;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.handle.status().then((v) {
      if (mounted) setState(() => _link = v);
    }, onError: (Object _) {
      if (mounted) setState(() => _link = CompanionLink.none);
    });
  }

  /// Adds the partner as a companion and shows where we stand now.
  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final link = await widget.handle.add();
      if (mounted) setState(() => _link = link);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final link = _link;
    if (link == null) return const SizedBox(height: 48);
    final name = widget.partnerName;
    return Tile(
      key: const Key('companion-card'),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          switch (link) {
            CompanionLink.none => l10n.companionPrompt(name),
            CompanionLink.waiting => l10n.companionAdded(name),
            CompanionLink.mutual => l10n.companionMutual(name),
          },
          style: AppType.body.copyWith(color: palette.textPrimary),
        ),
        if (link == CompanionLink.none) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('companion-add'),
            onPressed: _busy ? null : _add,
            icon: const Icon(AppIcons.plus, size: 18),
            label: Text(l10n.addCompanion),
          ),
        ],
        if (link == CompanionLink.mutual) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('companion-repeat'),
            onPressed: widget.handle.repeat,
            icon: const Icon(AppIcons.repeat, size: 18),
            label: Text(l10n.repeatWith(name)),
          ),
        ],
      ]),
    );
  }
}

/// "3, 2, 1" before Part 1 (the server's 3 s lead, also in practice): the
/// examiner's greeting starts right after it, never under the user's tap.
class _StartCountdown extends StatelessWidget {
  const _StartCountdown({required this.seconds});
  final int seconds;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final still = reduceMotion(context);
    final number = Text('$seconds', key: ValueKey(seconds), style: AppType.timerXl.copyWith(color: palette.link));
    return Semantics(
      liveRegion: true,
      label: l10n.startingIn(seconds),
      excludeSemantics: true,
      child: Padding(
        key: const Key('exam-countdown'),
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(children: [
          Overline(l10n.countdownLabel, color: palette.textSecondary),
          const SizedBox(height: 4),
          still
              ? number
              : AnimatedSwitcher(
                  duration: AppMotion.smooth,
                  transitionBuilder: (child, a) => ScaleTransition(scale: Tween(begin: 1.25, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                  child: number,
                ),
        ]),
      ),
    );
  }
}
