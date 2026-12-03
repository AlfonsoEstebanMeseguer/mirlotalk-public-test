// "Invite…" (D-046): a mutual companion, a day, a half-hour start and a level.
// The invitation is born with my tick; the other confirms with one tap.
// `SlotPicker` (day + 30-min grid) is shared with "Change time" in the chat.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ui/app_sheet.dart';
import '../../core/ui/motion.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../home/home_screen.dart' show targetLevelProvider;
import '../profile/avatar/user_avatar.dart';
import 'agenda_common.dart';

/// Shows the invitation to [companion]. Completes with the new chat id, or
/// null when closed without inviting.
Future<String?> showInviteSheet(BuildContext context, Companion companion) => showAppSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => InviteSheet(companion: companion),
    );

/// The invitation sheet of [showInviteSheet].
class InviteSheet extends ConsumerStatefulWidget {
  const InviteSheet({super.key, required this.companion});
  final Companion companion;
  @override
  ConsumerState<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<InviteSheet> {
  DateTime? _at;
  late Level _level = ref.read(targetLevelProvider);
  bool _busy = false;

  /// Sends the invitation and closes the sheet with the new chat id; a failure
  /// stays on the sheet as a snackbar.
  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final booking = await ref.read(agendaRepositoryProvider)!.invite(widget.companion.partnerId, _at!, _level);
      if (mounted) Navigator.of(context).pop(booking.chatId);
    } catch (e) {
      if (mounted) {
        showError(context, e);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final companion = widget.companion;
    final name = companion.name ?? l10n.deletedUser;
    final now = ref.watch(agendaClockProvider)();
    final busy = ref.watch(myBusyTimesProvider);
    final label = AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            UserAvatar(name: name, userId: companion.partnerId, avatarKey: companion.avatarKey, size: 44),
            const SizedBox(width: 12),
            Expanded(child: Text(l10n.inviteTitle(name), style: AppType.title2.copyWith(color: palette.textPrimary))),
          ]),
          const SizedBox(height: 16),
          SlotPicker(now: now, busy: busy, value: _at, onChanged: (time) => setState(() => _at = time)),
          const SizedBox(height: 16),
          Text(l10n.examLevelField, style: label),
          const SizedBox(height: 6),
          Wrap(spacing: 8, children: [
            for (final lv in Level.values) Pill(label: lv.code, selected: _level == lv, onTap: () => setState(() => _level = lv)),
          ]),
          const SizedBox(height: 14),
          Text(l10n.inviteHint(name), style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('send-invite'),
            onPressed: _at == null || _busy ? null : _send,
            child: Text(l10n.sendInvite),
          ),
        ]),
      ),
    );
  }
}

/// Day pills (next 7 days) + the quarter-hour start times of that day still
/// bookable (inside [window] when given). Times that clash with my confirmed
/// meetings are struck out.
class SlotPicker extends StatefulWidget {
  const SlotPicker({super.key, required this.now, required this.busy, required this.value, required this.onChanged, this.window});
  final DateTime now;
  final List<DateTime> busy;
  final ({DateTime start, DateTime end})? window;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  @override
  State<SlotPicker> createState() => _SlotPickerState();
}

class _SlotPickerState extends State<SlotPicker> {
  late DateTime _day = localDay(widget.value ?? _firstDay);

  /// The window's first bookable day, or today.
  DateTime get _firstDay {
    final window = widget.window;
    return window != null && window.start.isAfter(widget.now) ? window.start : widget.now;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final today = localDay(widget.now);
    final window = widget.window;
    final times = [
      for (final time in AgendaRules.dayGrid(_day, widget.now))
        if (window == null || (!time.isBefore(window.start) && !time.add(AgendaRules.meetingBlock).isAfter(window.end))) time,
    ];
    final label = AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      Text(l10n.dayField, style: label),
      const SizedBox(height: 6),
      SizedBox(
        height: 40,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (var dayOffset = 0; dayOffset < 7; dayOffset++)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: Pill(
                label: dayWord(context, today.add(Duration(days: dayOffset)), widget.now),
                selected: _day == today.add(Duration(days: dayOffset)),
                onTap: () {
                  setState(() => _day = today.add(Duration(days: dayOffset)));
                  widget.onChanged(null);
                },
              ),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      Text(l10n.timeField, style: label),
      const SizedBox(height: 6),
      if (times.isEmpty)
        Text(l10n.noTimesLeft, style: TextStyle(color: palette.textSecondary))
      else
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 220),
          child: SingleChildScrollView(
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final time in times)
                _TimeChip(
                  time: hm(time),
                  busy: widget.busy.any((busyAt) => AgendaRules.overlaps(busyAt, time)),
                  selected: widget.value != null && widget.value!.isAtSameMomentAs(time),
                  onTap: () => widget.onChanged(time),
                ),
            ]),
          ),
        ),
    ]);
  }
}

class _TimeChip extends StatelessWidget {
  const _TimeChip({required this.time, required this.busy, required this.selected, required this.onTap});
  final String time;
  final bool busy, selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final background = selected ? palette.brand : (busy ? palette.surfaceMuted : palette.surface);
    final foreground = selected ? palette.onBrand : (busy ? palette.textTertiary : palette.textPrimary);
    return Pressable(
      pressedScale: 0.94,
      onTap: busy ? null : onTap,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: background,
          shape: StadiumBorder(side: BorderSide(color: selected ? palette.brand : palette.border, width: 0.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Text(time, style: TextStyle(fontWeight: FontWeight.w700, color: foreground, decoration: busy ? TextDecoration.lineThrough : null)),
        ),
      ),
    );
  }
}
