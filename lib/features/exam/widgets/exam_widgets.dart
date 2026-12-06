// The five pieces every exam part is built from (Design 2.0 §7.1): part
// progress, header with the ring clock, the A/B candidate strip, the obsidian
// question card and (in control_panel.dart) the leader's dock. Plus Part 2's
// photos and the "leave" sheet.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, listEquals;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theming/palette.dart';
import '../../../core/theming/tokens.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/kit.dart';
import '../../../core/ui/motion.dart';
import '../../../core/voice/voice_service.dart' show micHeardLevel;
import '../../../data/content/content_repository.dart';
import '../../../data/profile/avatar_repository.dart' show AvatarSource;
import '../../../domain/exam/models.dart';
import '../../../domain/exam/prompt.dart';
import '../../profile/avatar/user_avatar.dart';

/// Whole seconds left in [ms], rounded up so 0 only shows when time is over;
/// capped at 99 minutes.
int _secondsLeft(int ms) => (ms / 1000).ceil().clamp(0, 99 * 60);

/// [ms] as a `mm:ss` countdown, rounded up so 0:00 only shows when time is over;
/// capped at 99:00.
String formatMs(int ms) {
  final seconds = _secondsLeft(ms);
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// "0:42": the ring's short form (minutes without the leading zero).
String formatShort(int ms) {
  final seconds = _secondsLeft(ms);
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Four 4 px segments: done, current (filling with the clock), to come.
class PartProgress extends StatelessWidget {
  const PartProgress({super.key, required this.partIndex, required this.fraction});
  final int partIndex;

  /// How far into the current part, 0..1.
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(children: [
      for (var i = 1; i <= 4; i++) ...[
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 4,
              child: Stack(fit: StackFit.expand, children: [
                ColoredBox(color: i < partIndex ? palette.link : palette.overlay),
                if (i == partIndex)
                  FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: fraction.clamp(0.0, 1.0),
                    child: ColoredBox(color: palette.link),
                  ),
              ]),
            ),
          ),
        ),
        if (i < 4) const SizedBox(width: 6),
      ],
    ]);
  }
}

/// How the ring clock looks: running, about to end, over time or paused.
enum ClockState { normal, warn, over, paused }

/// The ring clock (§4.3): empties as time runs; amber in the last 10 s, red
/// "Tiempo" at 0, dashed with a pause icon while paused. Never blinks.
class RingTimer extends StatelessWidget {
  const RingTimer({
    super.key,
    required this.remainingMs,
    required this.totalMs,
    this.paused = false,
    this.size = 56,
    this.hidden = false,
    this.standby = false,
    this.idle = false,
  });
  final int remainingMs;
  final int totalMs;
  final bool paused;
  final double size;

  /// The user hid the clock: an empty ring with a timer icon (tap shows it again).
  final bool hidden;

  /// The examiner is reading: the window to come, full and grey, not running (D-058).
  final bool standby;

  /// Nothing to time (a narration): an empty ring with a timer icon.
  final bool idle;

  /// The clock's look for the current values.
  ClockState get state => paused
      ? ClockState.paused
      : standby
          ? ClockState.normal
          : remainingMs <= 0
              ? ClockState.over
              : remainingMs <= 10000
                  ? ClockState.warn
                  : ClockState.normal;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final clockState = state;
    final color = switch (clockState) {
      ClockState.normal => standby ? palette.textTertiary : palette.link,
      ClockState.warn => palette.warn,
      ClockState.over => palette.danger,
      ClockState.paused => palette.textSecondary,
    };
    final frac = totalMs <= 0 ? 0.0 : (remainingMs / totalMs).clamp(0.0, 1.0);
    final Widget inside = hidden
        ? Icon(AppIcons.eyeOff, size: size * 0.36, color: palette.textSecondary)
        : idle && clockState != ClockState.paused
            ? Icon(AppIcons.timer, size: size * 0.36, color: palette.textTertiary)
            : switch (clockState) {
            ClockState.paused => Icon(AppIcons.pause, size: size * 0.34, color: palette.textPrimary),
            ClockState.over => Text(context.l10n.timeUp, style: AppType.timer.copyWith(fontSize: size * 0.22, color: palette.danger)),
            _ => Text(formatShort(remainingMs),
                style: AppType.timer.copyWith(
                    fontSize: size * 0.3, height: 1, color: clockState == ClockState.warn ? palette.warn : (standby ? palette.textSecondary : palette.textPrimary))),
          };
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _Ring(
          fraction: hidden || idle ? 0 : (clockState == ClockState.over || standby ? 1 : frac),
          color: color,
          track: palette.surfaceMuted,
          dashed: clockState == ClockState.paused,
        ),
        child: Center(child: FittedBox(child: Padding(padding: const EdgeInsets.all(6), child: inside))),
      ),
    );
  }
}

class _Ring extends CustomPainter {
  _Ring({required this.fraction, required this.color, required this.track, required this.dashed});
  final double fraction;
  final Color color, track;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (dashed) {
      paint.color = color;
      const n = 16;
      for (var i = 0; i < n; i++) {
        canvas.drawArc(rect, -math.pi / 2 + i * 2 * math.pi / n, 0.18, false, paint);
      }
      return;
    }
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (fraction > 0) canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * fraction, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_Ring old) => old.fraction != fraction || old.color != color || old.dashed != dashed || old.track != track;
}

/// Progress + "PARTE 2 DE 4" + the part's English name + ring clock (tap hides/shows it).
class ExamHeader extends StatelessWidget {
  const ExamHeader({
    super.key,
    required this.partIndex,
    required this.title,
    required this.remainingMs,
    required this.totalMs,
    required this.partFraction,
    required this.timerVisible,
    required this.onToggleTimer,
    this.paused = false,
    this.standby = false,
    this.idle = false,
    this.cuesMuted = false,
    this.onToggleCues,
  });

  final int partIndex;
  final String title;
  final int remainingMs;
  final int totalMs;
  final double partFraction;
  final bool timerVisible;
  final VoidCallback onToggleTimer;
  final bool paused;

  /// See [RingTimer.standby] / [RingTimer.idle].
  final bool standby;
  final bool idle;

  /// The bell: start/end beeps on or off (D-058). Null = no button.
  final bool cuesMuted;
  final VoidCallback? onToggleCues;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      PartProgress(partIndex: partIndex, fraction: partFraction),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Overline(l10n.partOf(partIndex)),
            const SizedBox(height: 2),
            Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: AppType.title2.copyWith(fontSize: 19, color: palette.textPrimary)),
          ]),
        ),
        const SizedBox(width: 12),
        if (onToggleCues != null) ...[
          RoundIconButton(
            key: const Key('exam-cues'),
            size: 44,
            tooltip: cuesMuted ? l10n.cuesUnmute : l10n.cuesMute,
            icon: cuesMuted ? AppIcons.bellOff : AppIcons.bell,
            color: cuesMuted ? palette.textTertiary : palette.textPrimary,
            onPressed: onToggleCues,
          ),
          const SizedBox(width: 10),
        ],
        Semantics(
          button: true,
          label: timerVisible ? '${l10n.hideTimer}, ${formatShort(remainingMs)}' : l10n.showTimer,
          excludeSemantics: true,
          onTap: onToggleTimer,
          child: Tooltip(
            message: timerVisible ? l10n.hideTimer : l10n.showTimer,
            child: Pressable(
              key: const Key('exam-timer'),
              semanticButton: false,
              pressedScale: 0.92,
              onTap: onToggleTimer,
              child: RingTimer(
                  remainingMs: remainingMs, totalMs: totalMs, paused: paused, size: 64, hidden: !timerVisible, standby: standby, idle: idle),
            ),
          ),
        ),
      ]),
    ]);
  }
}

/// A candidate as the strip shows them: name, role, avatar and mic state.
class ParticipantInfo {
  const ParticipantInfo({required this.name, required this.role, required this.isMe, this.avatar});
  final String name;
  final Role role;
  final bool isMe;
  final AvatarSource? avatar;
}

/// One candidate pill (64 high): avatar, "You · A", mic state. The speaker gets
/// a 2 px border in their role colour and a voice ring; the muted one fades to 45 %.
class CandidatePill extends StatelessWidget {
  const CandidatePill({super.key, required this.info, required this.active, required this.micOn, this.status, this.level});
  final ParticipantInfo info;
  final bool active;
  final bool micOn;

  /// This candidate's live voice level (0..1) in a call; null offline, where
  /// the ring just breathes while it is their turn.
  final ValueListenable<double>? level;

  /// Overrides the mic wording ("Escucha" while the other one has the turn).
  final String? status;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final role = palette.role(info.role);
    final name = info.isMe ? l10n.you : info.name;
    final state = status ?? (micOn ? (active ? l10n.statusSpeaking : l10n.statusMicOpen) : l10n.statusMuted);
    return Semantics(
      label: '${l10n.roleLabel(name, info.role.code)}, $state',
      excludeSemantics: true,
      child: AnimatedOpacity(
        duration: AppMotion.smooth,
        opacity: active || micOn ? 1 : 0.45,
        child: AnimatedContainer(
          duration: AppMotion.smooth,
          curve: AppMotion.curve,
          height: 68,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: active ? palette.roleSoft(info.role) : palette.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: active ? role : Colors.transparent, width: 2),
          ),
          child: Row(children: [
            _VoiceRing(
              active: active && micOn,
              level: micOn ? level : null,
              color: role,
              child: UserAvatar(
                name: info.name,
                userId: info.avatar?.userId,
                avatarKey: info.avatar?.key,
                size: 40,
                background: role,
                foreground: palette.onRole,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l10n.roleLabel(name, info.role.code),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.headline.copyWith(color: palette.textPrimary)),
                Row(children: [
                  // While they are heard, the mic turns into moving bars (both
                  // phones see it: the speaker knows they are coming through).
                  if (micOn && level != null)
                    ValueListenableBuilder<double>(
                      valueListenable: level!,
                      builder: (_, v, _) => v > micHeardLevel
                          ? SizedBox(width: 13, child: VoiceBars(key: Key('voice-bars-${info.role.code}'), active: true, color: role, height: 12, bars: 3))
                          : Icon(AppIcons.mic, size: 13, color: role),
                    )
                  else
                    Icon(micOn ? AppIcons.mic : AppIcons.micOff, size: 13, color: micOn ? role : palette.textTertiary),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(state,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.footnote.copyWith(color: micOn ? role : palette.textTertiary, fontWeight: FontWeight.w500)),
                  ),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A soft ring around the speaker's avatar. In a call it follows the real
/// voice [level]: thicker and brighter the louder they are, gone in silence.
/// Without a level it breathes at a calm pace while [active] (a fixed border
/// with reduced motion).
class _VoiceRing extends StatefulWidget {
  const _VoiceRing({required this.active, required this.color, required this.child, this.level});
  final bool active;
  final Color color;
  final Widget child;
  final ValueListenable<double>? level;
  @override
  State<_VoiceRing> createState() => _VoiceRingState();
}

class _VoiceRingState extends State<_VoiceRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_VoiceRing old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Pulses while the candidate speaks, unless the system asks for reduced motion.
  void _sync() {
    if (widget.active && !reduceMotion(context)) {
      if (!_controller.isAnimating) _controller.repeat(reverse: true);
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.level;
    if (level != null) {
      return ValueListenableBuilder<double>(
        valueListenable: level,
        child: widget.child,
        builder: (context, v, child) {
          // Speech rarely passes 0.5: stretch it so a normal voice fills the ring.
          final t = v <= micHeardLevel ? 0.0 : (v * 2).clamp(0.0, 1.0);
          return AnimatedContainer(
            key: const Key('voice-ring-live'),
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: widget.color.withValues(alpha: t == 0 ? 0 : 0.45 + 0.55 * t), width: 2),
              boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.45 * t), blurRadius: 3 + 12 * t, spreadRadius: 3 * t)],
            ),
            child: child,
          );
        },
      );
    }
    if (!widget.active) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) => Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: widget.color.withValues(alpha: 0.5 + 0.5 * _controller.value), width: 2),
          boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.35 * _controller.value), blurRadius: 4 + 8 * _controller.value)],
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}

/// A and B side by side. In single-turn parts the active one takes 2/3 of the width.
class CandidateStrip extends StatelessWidget {
  const CandidateStrip({
    super.key,
    required this.a,
    required this.b,
    required this.activeA,
    required this.activeB,
    required this.micA,
    required this.micB,
    this.statusA,
    this.statusB,
    this.levelA,
    this.levelB,
  });
  final ParticipantInfo a, b;
  final bool activeA, activeB, micA, micB;
  final String? statusA, statusB;

  /// Live voice levels in a call (see [CandidatePill.level]).
  final ValueListenable<double>? levelA, levelB;

  @override
  Widget build(BuildContext context) {
    final single = activeA != activeB;
    final flexA = single ? (activeA ? 3 : 2) : 1;
    final flexB = single ? (activeB ? 3 : 2) : 1;
    return LayoutBuilder(builder: (context, constraints) {
      const gap = 10.0;
      final unit = (constraints.maxWidth - gap) / (flexA + flexB);
      return Row(children: [
        AnimatedContainer(
          duration: AppMotion.smooth,
          curve: AppMotion.curve,
          width: unit * flexA,
          child: CandidatePill(info: a, active: activeA, micOn: micA, status: statusA, level: levelA),
        ),
        const SizedBox(width: gap),
        AnimatedContainer(
          duration: AppMotion.smooth,
          curve: AppMotion.curve,
          width: unit * flexB,
          child: CandidatePill(info: b, active: activeB, micOn: micB, status: statusB, level: levelB),
        ),
      ]);
    });
  }
}

/// "Te toca a ti": grows in on a critically damped spring (it was not thrown,
/// so no bounce) with a light haptic on the same frame.
class TurnChip extends StatefulWidget {
  const TurnChip({super.key, required this.text, required this.color});
  final String text;
  final Color color;
  @override
  State<TurnChip> createState() => _TurnChipState();
}

class _TurnChipState extends State<TurnChip> {
  @override
  void initState() {
    super.initState();
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SpringIn(
      from: Offset.zero,
      fromScale: 0.6,
      spring: AppSprings.of(response: 0.3),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: widget.color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(AppIcons.mic, size: 16, color: widget.color),
          const SizedBox(width: 8),
          Text(widget.text, style: AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary)),
        ]),
      ),
    );
  }
}

/// What the examiner says, on the paper card. The eye hides the text; a wave
/// that follows the reader stays in its place.
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    super.key,
    required this.text,
    required this.visible,
    required this.onToggle,
    required this.speaking,
    this.addressee,
    this.title,
    this.booklet = false,
  });

  final String text;
  final bool visible;

  /// Part 2 (D-052): the questions apart, as in the candidate booklet, when the
  /// text has that shape. A screen reader still hears the original sentence.
  final bool booklet;
  final VoidCallback onToggle;

  /// The reader is playing this step's audio (the orb moves).
  final bool speaking;
  final String? addressee;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final label = [title ?? l10n.examiner, ?addressee].join(' · ');
    return PaperCard(
      label: null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          speaking ? VoiceBars(active: true, color: palette.paperLabel, height: 14) : Icon(AppIcons.speaker, size: 16, color: palette.paperLabel),
          const SizedBox(width: 8),
          Expanded(child: Overline(label, color: palette.paperLabel)),
          Semantics(
            button: true,
            label: visible ? l10n.hideText : l10n.showText,
            excludeSemantics: true,
            child: Tooltip(
              message: visible ? l10n.hideText : l10n.showText,
              child: RoundIconButton(
                key: const Key('exam-text-toggle'),
                icon: visible ? AppIcons.eye : AppIcons.eyeOff,
                onPressed: onToggle,
                size: 44,
                color: palette.onPaper,
                background: palette.paperEdge,
              ),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: AppMotion.smooth,
          curve: AppMotion.curve,
          alignment: AlignmentDirectional.topStart,
          child: visible
              ? _body(palette)
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    VoiceBars(active: speaking, color: palette.paperLabel, height: 26, bars: 9),
                    const SizedBox(width: 12),
                    Text(l10n.textHidden, style: AppType.questionSmall.copyWith(color: palette.paperLabel)),
                  ]),
                ),
        ),
      ]),
    );
  }

  /// The text, with Part 2 questions laid out as the candidate booklet's bullets.
  Widget _body(Palette palette) {
    final style = AppType.question.copyWith(color: palette.onPaper);
    final parts = booklet ? PromptParts.parse(text) : null;
    if (parts == null) return Text(text, style: style);
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Column(key: const Key('exam-text-booklet'), crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${parts.lead}:', style: style),
        for (final question in parts.questions)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 6, top: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('•', style: style),
              const SizedBox(width: 10),
              Expanded(child: Text(question, style: style)),
            ]),
          ),
      ]),
    );
  }
}

/// Part 2 photos: stacked vertically with "1/2" badges, never zoomed (D-087).
/// A photo with no file shows the caption instead.
///
/// With [ringColor] set, a tap marks a photo with a ring of that colour (the
/// candidate's, D-083): up to [maxRings]; the next tap clears them all. Only
/// the candidate whose turn it is gets a [ringColor] (D-086): their question
/// and their answer. When [turn] changes (the turn is over) the rings go.
class PhotoGrid extends ConsumerStatefulWidget {
  const PhotoGrid({super.key, required this.assets, this.files = const {}, this.ringColor, this.maxRings = 2, this.onMark, this.turn});
  final List<String> assets;
  final Map<String, String> files;

  /// The colour of the next ring; null = photos cannot be marked.
  final Color? ringColor;

  /// How many photos can be marked before the next tap clears them.
  final int maxRings;

  /// Called on every tap that marks, unmarks or clears (for the sound).
  final VoidCallback? onMark;

  /// Identifies the current turn (the step); a new one clears the rings.
  final Object? turn;

  @override
  ConsumerState<PhotoGrid> createState() => _PhotoGridState();
}

class _PhotoGridState extends ConsumerState<PhotoGrid> {
  /// Marked photo index -> the colour of its ring, in the order they were marked.
  final _rings = <int, Color>{};

  @override
  void didUpdateWidget(PhotoGrid old) {
    super.didUpdateWidget(old);
    // Other photos, or the turn is over: start with no rings.
    if (!listEquals(old.assets, widget.assets) || old.turn != widget.turn) _rings.clear();
  }

  /// A tap on photo [i]: marks it, unmarks it, or (when the rings are all
  /// used) clears every ring.
  void _mark(int i) {
    final color = widget.ringColor;
    if (color == null) return;
    if (widget.onMark != null) {
      widget.onMark!();
    } else {
      HapticFeedback.selectionClick();
    }
    setState(() {
      if (_rings.length >= widget.maxRings) {
        _rings.clear();
      } else if (_rings.containsKey(i)) {
        _rings.remove(i);
      } else {
        _rings[i] = color;
      }
    });
  }

  /// Photo [id] from its downloaded file, or its caption when there is no file.
  Widget _photo(String id, PhotoCatalog catalog, {BoxFit fit = BoxFit.cover}) {
    final palette = context.palette;
    final file = widget.files[id];
    if (file != null) return Image.file(File(file), fit: fit, width: double.infinity, height: double.infinity);
    return ColoredBox(
      color: palette.surfaceMuted,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(AppIcons.image, color: palette.textSecondary),
            const SizedBox(height: 6),
            Text(context.l10n.photoPlaceholder(catalog.captions[id] ?? id),
                textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textSecondary)),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(photoCatalogProvider).value ?? const PhotoCatalog();
    final n = widget.assets.length;
    final l10n = context.l10n;
    Widget framed(int i) {
      final ring = _rings[i];
      return Semantics(
        button: widget.ringColor != null,
        selected: ring != null,
        label: l10n.photoNumber(i + 1, n),
        child: GestureDetector(
          key: Key('photo-$i'),
          // Out of my turn a tap does nothing (no zoom, D-087).
          onTap: widget.ringColor == null ? null : () => _mark(i),
          child: AnimatedContainer(
            duration: AppMotion.fade,
            padding: EdgeInsets.all(ring == null ? 0 : 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.card + 4),
              border: Border.all(color: ring ?? Colors.transparent, width: ring == null ? 0 : 4),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.card),
              child: Stack(fit: StackFit.expand, children: [
                _photo(widget.assets[i], catalog),
                if (n > 1)
                  PositionedDirectional(
                    start: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(AppRadii.chip)),
                      child: Text('${i + 1} / $n', style: AppType.footnote.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
      );
    }
    // Stacked top to bottom: both photos are visible at once, no swiping.
    return Column(children: [
      for (var i = 0; i < n; i++)
        Padding(
          padding: EdgeInsets.only(bottom: i < n - 1 ? 10 : 0),
          child: AspectRatio(aspectRatio: n == 1 ? 4 / 3 : 16 / 10, child: framed(i)),
        ),
    ]);
  }
}

/// "Are you sure you want to leave?" with the confirm button locked for 5 s.
Future<bool> showAbandonSheet(BuildContext context, {required String partnerName}) async {
  final r = await showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _AbandonSheet(partnerName: partnerName),
  );
  return r ?? false;
}

class _AbandonSheet extends StatefulWidget {
  const _AbandonSheet({required this.partnerName});
  final String partnerName;
  @override
  State<_AbandonSheet> createState() => _AbandonSheetState();
}

class _AbandonSheetState extends State<_AbandonSheet> {
  static const lockSeconds = 5;
  int _left = lockSeconds;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  /// Counts the confirmation down, one second at a time.
  Future<void> _tick() async {
    while (_left > 0) {
      await Future<void>.delayed(const Duration(seconds: 1));
      if (!mounted) return;
      setState(() => _left--);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(color: palette.danger.withValues(alpha: 0.14), shape: BoxShape.circle),
            child: Icon(AppIcons.leave, color: palette.danger),
          ),
          const SizedBox(height: 14),
          Text(l10n.abandonTitle, style: AppType.title2.copyWith(color: palette.textPrimary)),
          const SizedBox(height: 8),
          Text(l10n.abandonBody(widget.partnerName), style: AppType.body.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 22),
          FilledButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.keepGoing)),
          const SizedBox(height: 8),
          FilledButton(
            key: const Key('abandon-confirm'),
            style: FilledButton.styleFrom(backgroundColor: palette.danger.withValues(alpha: 0.14), foregroundColor: palette.danger),
            onPressed: _left > 0
                ? null
                : () {
                    HapticFeedback.heavyImpact();
                    Navigator.pop(context, true);
                  },
            child: Text(_left > 0 ? l10n.leaveExamIn(_left) : l10n.leaveExam),
          ),
        ]),
      ),
    );
  }
}
