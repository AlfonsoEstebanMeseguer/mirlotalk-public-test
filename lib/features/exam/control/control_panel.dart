// The leader's controls (Pro, D-039), Design 2.0: a floating glass dock like
// a podcast player — VIP · ⏮ previous · ⏯ pause · ⏭ skip · ↺ repeat · More,
// the same while the examiner reads and while the candidates speak (D-058).
// "More" is a sheet with go to part, time, turn length, switch exam, hand
// over and end. Plus the exam catalog.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/errors.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/theming/palette.dart';
import '../../../core/theming/tokens.dart';
import '../../../core/ui/app_sheet.dart';
import '../../../core/ui/kit.dart';
import '../../../core/ui/motion.dart';
import '../../../data/content/content_repository.dart';
import '../../../domain/exam/control.dart';
import '../../../domain/exam/engine.dart';
import '../../../domain/exam/models.dart';
import '../../../domain/exam/timeline.dart';
import '../widgets/exam_widgets.dart' show formatShort;
import 'exam_control.dart';

const _turnLengths = [30000, 45000, 60000, 90000, 120000, 180000];
const _deltas = [(-30000, '−0:30'), (30000, '+0:30'), (60000, '+1:00'), (120000, '+2:00')];

/// Runs [action] and reports a refusal (reader speaking, out of range…) as a toast.
Future<void> runControl(BuildContext context, Future<void> Function() action) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  try {
    await action();
  } catch (e) {
    messenger.showSnackBar(feedbackSnackBar(errorText(l10n, e), kind: FeedbackKind.error));
  }
}

/// The leader's dock under the exam (parts 1-4): a 72 px glass capsule.
class LeaderDock extends StatelessWidget {
  const LeaderDock({
    super.key,
    required this.control,
    required this.snap,
    required this.exam,
    required this.onMore,
  });

  final ExamControlHandle control;
  final ExamSnapshot snap;
  final Exam exam;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final reader = snap.readerSpeaking;
    void send(ControlOp op) => runControl(context, () => control.control(op));

    // Pause also silences the examiner; resume carries on where it stopped.
    final (IconData mainIcon, String mainLabel, ControlOp mainOp) =
        snap.paused ? (AppIcons.play, l10n.controlResume, const Resume()) : (AppIcons.pause, l10n.controlPause, const Pause());
    // Skip what is running: the examiner's reading (straight to the task), or the task (next question).
    final ControlOp skipOp = reader ? const SkipReader() : const NextStep();

    return Glass(
      key: const Key('leader-dock'),
      radius: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(children: [
        Semantics(
          label: l10n.dockTitle,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: palette.pro.withValues(alpha: 0.16), shape: BoxShape.circle),
            child: Icon(AppIcons.crown, size: 20, color: palette.pro),
          ),
        ),
        Expanded(child: _DockIcon(key: const Key('dock-prev'), icon: AppIcons.prev, label: l10n.dockPrev, onPressed: () => send(const PrevStep()))),
        _MainButton(
          key: const Key('dock-pause'),
          icon: mainIcon,
          label: mainLabel,
          onPressed: () {
            HapticFeedback.mediumImpact();
            send(mainOp);
          },
        ),
        Expanded(child: _DockIcon(key: const Key('dock-skip'), icon: AppIcons.next, label: l10n.dockSkip, onPressed: () => send(skipOp))),
        Expanded(
          child: _DockIcon(key: const Key('dock-repeat'), icon: AppIcons.repeat, label: l10n.controlRepeat, onPressed: () => send(const RepeatStep())),
        ),
        Semantics(
          button: true,
          label: l10n.dockMore,
          excludeSemantics: true,
          onTap: onMore,
          child: Pressable(
            key: const Key('dock-more'),
            semanticButton: false,
            pressedScale: 0.94,
            onTap: onMore,
            child: DecoratedBox(
              decoration: ShapeDecoration(color: palette.overlay, shape: const StadiumBorder()),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Text(l10n.dockMore, style: AppType.headline.copyWith(color: palette.textPrimary)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _DockIcon extends StatelessWidget {
  const _DockIcon({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: onPressed,
        child: Tooltip(
          message: label,
          child: Pressable(
            semanticButton: false,
            pressedScale: 0.85,
            onTap: onPressed,
            child: SizedBox(height: 56, child: Icon(icon, size: 26, color: context.palette.textPrimary)),
          ),
        ),
      );
}

class _MainButton extends StatelessWidget {
  const _MainButton({super.key, required this.icon, required this.label, required this.onPressed});
  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: label,
        child: Pressable(
          semanticButton: false,
          pressedScale: 0.9,
          onTap: onPressed,
          child: DecoratedBox(
            decoration: BoxDecoration(color: palette.inverse, shape: BoxShape.circle),
            child: SizedBox.square(dimension: 64, child: Icon(icon, size: 28, color: palette.onInverse)),
          ),
        ),
      ),
    );
  }
}

/// The "More" sheet: everything the dock does not show. It follows the live
/// exam through [snap]; navigation closes it, time changes keep it open.
Future<void> showExamMoreSheet(
  BuildContext context, {
  required ExamControlHandle control,
  required ValueListenable<ExamSnapshot> snap,
  required Exam exam,
  required VoidCallback onAbandon,
  VoidCallback? onReport,
}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.72,
      child: ListenableBuilder(
        listenable: Listenable.merge([snap, control]),
        builder: (context, _) => _More(control: control, snap: snap.value, exam: exam, onAbandon: onAbandon, onReport: onReport),
      ),
    ),
  );
}

class _More extends StatelessWidget {
  const _More({required this.control, required this.snap, required this.exam, required this.onAbandon, this.onReport});
  final ExamControlHandle control;
  final ExamSnapshot snap;
  final Exam exam;
  final VoidCallback onAbandon;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final seg = snap.segment;
    final speak = seg != null && seg.phase == Phase.speak ? seg : null;
    final nav = Navigator.of(context);
    void send(ControlOp op, {bool close = false}) => runControl(context, () async {
          await control.control(op);
          if (close && nav.mounted) nav.pop();
        });

    Widget label(String text) => Padding(padding: const EdgeInsets.only(top: 20, bottom: 10), child: Overline(text));
    Widget action(Key key, IconData icon, String text, VoidCallback? onTap, {Color? color}) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Tile(
            key: key,
            color: palette.surfaceMuted,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            onTap: onTap,
            child: Row(children: [
              Icon(icon, size: 22, color: onTap == null ? palette.textTertiary : (color ?? palette.link)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(text,
                    style: AppType.headline.copyWith(fontWeight: FontWeight.w500, color: onTap == null ? palette.textTertiary : (color ?? palette.textPrimary))),
              ),
            ]),
          ),
        );

    // A Column, not a lazy list: every action exists (and can be found) at once.
    return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(AppIcons.crown, color: palette.pro, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(l10n.dockTitle, style: AppType.title2.copyWith(color: palette.textPrimary))),
      ]),
      label(l10n.controlNavigation),
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(l10n.controlGoToPart, style: AppType.body.copyWith(color: palette.textSecondary)),
      ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (var part = 1; part <= 4; part++)
          ChoiceChip(
            key: Key('control-part-$part'),
            label: Text(l10n.partN(part)),
            selected: seg?.part == part,
            onSelected: (_) => send(GoToPart(part), close: true),
          ),
      ]),
      // The simulated practice keeps the exam's real times (no clock changes).
      if (control.canChangeTime) ...[
        label(l10n.controlTurnTime),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (deltaMs, text) in _deltas)
            ActionChip(key: Key('control-extend-$deltaMs'), avatar: Icon(AppIcons.timer, size: 16, color: palette.link), label: Text(text), onPressed: () => send(Extend(deltaMs))),
        ]),
      ],
      if (speak != null && control.canChangeTime) ...[
        label(l10n.controlTurnLength),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final ms in _turnLengths)
            ChoiceChip(
              key: Key('control-turn-$ms'),
              label: Text(formatShort(ms)),
              selected: speak.durationMs == ms,
              onSelected: (_) => send(SetPartSpeak(ms)),
            ),
        ]),
      ],
      label(l10n.controlExam),
      action(const Key('control-switch-exam'), AppIcons.books, l10n.controlSwitchExam, () async {
        final pick = await showExamCatalog(context, level: exam.level, currentId: exam.id);
        if (pick == null || !context.mounted) return;
        await runControl(context, () => control.switchExam(pick.id));
        if (nav.mounted) nav.pop();
      }),
      action(
        const Key('control-transfer'),
        AppIcons.swap,
        control.partnerIsPro ? l10n.controlTransfer(control.partnerName) : l10n.controlTransferNoPro(control.partnerName),
        control.partnerIsPro
            ? () => runControl(context, () async {
                  await control.transfer();
                  if (nav.mounted) nav.pop();
                })
            : null,
      ),
      action(const Key('control-end-exam'), AppIcons.flag, l10n.controlEndExam, () async {
        final ok = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            content: Text(l10n.controlEndExamConfirm),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel)),
              FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => Navigator.pop(dialogContext, true), child: Text(l10n.controlEndExam)),
            ],
          ),
        );
        if (ok == true) send(const EndExam(), close: true);
      }),
      const SizedBox(height: 12),
      if (onReport != null)
        action(const Key('more-report'), AppIcons.report, l10n.reportPartner(control.partnerName), () {
          nav.pop();
          onReport!();
        }, color: palette.textSecondary),
      action(const Key('exam-abandon'), AppIcons.leave, l10n.abandon, () {
        nav.pop();
        onAbandon();
      }, color: palette.danger),
    ]));
  }
}

/// The leader's controls during the feedback: more (or less) time, or back to the exam.
class FeedbackDock extends StatelessWidget {
  const FeedbackDock({super.key, required this.control});
  final ExamControlHandle control;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    void send(ControlOp op) => runControl(context, () => control.control(op));
    return Tile(
      key: const Key('feedback-dock'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(AppIcons.crown, size: 16, color: palette.pro),
          const SizedBox(width: 8),
          Expanded(child: Overline(control.canChangeTime ? l10n.controlFeedbackTime : l10n.dockTitle)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (control.canChangeTime)
            for (final (d, text) in _deltas) ActionChip(key: Key('control-extend-$d'), label: Text(text), onPressed: () => send(Extend(d))),
          ActionChip(
            key: const Key('feedback-back'),
            avatar: Icon(AppIcons.prev, size: 14, color: palette.link),
            label: Text(l10n.controlBackToExam),
            onPressed: () => send(const PrevStep()),
          ),
        ]),
      ]),
    );
  }
}

/// `id == null` means random.
typedef ExamPick = ({String? id});

/// Shows the exam catalog of [level]. Completes with the chosen exam (`id`
/// null = a random one), or null when closed.
Future<ExamPick?> showExamCatalog(BuildContext context, {required Level level, required String currentId}) {
  return showAppSheet<ExamPick>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: _Catalog(level: level, currentId: currentId)),
  );
}

class _Catalog extends ConsumerStatefulWidget {
  const _Catalog({required this.level, required this.currentId});
  final Level level;
  final String currentId;
  @override
  ConsumerState<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends ConsumerState<_Catalog> {
  late Level _level = widget.level;
  String _query = '';

  /// Asks for confirmation, then closes the catalog with [pick].
  Future<void> _pick(ExamPick pick) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(l10n.controlSwitchConfirm),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(MaterialLocalizations.of(dialogContext).cancelButtonLabel)),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(l10n.controlSwitchExam)),
        ],
      ),
    );
    if (ok == true && mounted) Navigator.of(context).pop(pick);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final exams = (ref.watch(contentIndexProvider).value?.exams ?? const <ContentIndexEntry>[])
        .where((entry) => entry.level == _level && (_query.isEmpty || entry.topic.toLowerCase().contains(_query.toLowerCase())))
        .toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(l10n.controlSwitchExam, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        SegmentedButton<Level>(
          segments: [for (final lv in Level.values) ButtonSegment(value: lv, label: Text(lv.code))],
          selected: {_level},
          onSelectionChanged: (selection) => setState(() => _level = selection.first),
        ),
        const SizedBox(height: 8),
        TextField(
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.controlSearch, isDense: true),
          onChanged: (text) => setState(() => _query = text.trim()),
        ),
        if (_level == widget.level)
          ListTile(
            key: const Key('catalog-random'),
            leading: const Icon(Icons.shuffle),
            title: Text(l10n.controlRandom),
            onTap: () => _pick((id: null)),
          ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            itemCount: exams.length,
            itemBuilder: (_, i) {
              final entry = exams[i];
              final current = entry.id == widget.currentId;
              return ListTile(
                key: Key('catalog-${entry.id}'),
                title: Text(entry.topic),
                subtitle: Text(entry.id, style: TextStyle(fontSize: 12, color: palette.textSecondary)),
                trailing: current ? Chip(label: Text(l10n.controlCurrent)) : null,
                onTap: current ? null : () => _pick((id: entry.id)),
              );
            },
          ),
        ),
      ]),
    );
  }
}
