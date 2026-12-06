// The exam hour card on Mirlo (D-089). Before the window: when it is (in the
// phone's local time) and "Remind me". During it: the accent colour, what is
// going on (someone of your level waiting, or how many are taking the exam,
// from 2 up) and "Find a partner now". Nothing when the exam hour is off or
// unknown. The × hides it until the current (or next) window ends; Settings >
// Notifications turns it off for good (2026-12-05, Alfonso: too insistent).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/telemetry/telemetry.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../domain/exam/models.dart';
import '../agenda/agenda_common.dart' show dayWord, hm, localDay;
import 'exam_hour.dart';
import 'exam_hour_reminder.dart';

/// "2 h 15 min" / "34 min", rounded up so it never says "0 min" too early.
String waitText(AppLocalizations l10n, Duration wait) {
  final minutes = (wait.inSeconds / 60).ceil();
  if (minutes < 60) return l10n.durationMinutes(minutes);
  return l10n.durationHoursMinutes(minutes ~/ 60, minutes % 60);
}

/// What the live card says: someone of [level] waiting beats a crowd, and a
/// crowd shows only from [liveCountMin].
String examHourLiveText(AppLocalizations l10n, LiveActivity? live, Level level) {
  if (live == null) return l10n.examHourBeFirst;
  if (live.waiting > 0) return l10n.examHourWaiting(level.code);
  if (live.inExam >= liveCountMin) return l10n.examHourInExam(live.inExam);
  return l10n.examHourBeFirst;
}

/// Turns the reminder on from a button; explains when the permission is refused.
Future<bool> turnOnExamHourReminder(BuildContext context, WidgetRef ref) async {
  final on = await ref.read(examHourReminderProvider.notifier).set(true);
  if (!on && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.examHourReminderDenied)));
  }
  return on;
}

/// Until when the user hid the card with its ×; null when not hidden.
class ExamHourCardSnooze extends Notifier<DateTime?> {
  static const _key = 'exam_hour_card_hidden_until';

  @override
  DateTime? build() {
    try {
      final ms = ref.read(sharedPreferencesProvider).getInt(_key);
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    } catch (_) {
      return null;
    }
  }

  /// Hides the card until [until]; null shows it again.
  Future<void> set(DateTime? until) async {
    state = until;
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      until == null ? await prefs.remove(_key) : await prefs.setInt(_key, until.millisecondsSinceEpoch);
    } catch (_) {}
  }
}

/// See [ExamHourCardSnooze].
final examHourCardSnoozeProvider = NotifierProvider<ExamHourCardSnooze, DateTime?>(ExamHourCardSnooze.new);

/// The card (see the file header). [onSearch] starts the live search at [level].
class ExamHourCard extends ConsumerStatefulWidget {
  const ExamHourCard({super.key, required this.level, required this.onSearch});
  final Level level;
  final VoidCallback onSearch;

  @override
  ConsumerState<ExamHourCard> createState() => _ExamHourCardState();
}

class _ExamHourCardState extends ConsumerState<ExamHourCard> {
  Timer? _tick;
  String? _tracked;

  @override
  void initState() {
    super.initState();
    // The countdown moves by minutes.
    _tick = Timer.periodic(const Duration(seconds: 20), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _track(String state) {
    if (_tracked == state) return;
    _tracked = state;
    Telemetry.instance.track(AppEvent.examHourCardShown, properties: {'state': state});
  }

  @override
  Widget build(BuildContext context) {
    final hour = ref.watch(examHourProvider).value;
    if (hour == null || !ref.watch(examHourCardOnProvider)) return const SizedBox.shrink();
    final now = ref.watch(examHourClockProvider)();
    final snoozed = ref.watch(examHourCardSnoozeProvider);
    if (snoozed != null && hour.serverNow(now).isBefore(snoozed)) return const SizedBox.shrink();
    final active = hour.activeAt(now);
    _track(active ? 'during' : 'before');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: active ? _during(context, hour, now) : _before(context, hour, now),
    );
  }

  /// The × on the card: hidden until this window ends, quietly (no undo
  /// toast: Settings › Notifications brings it back).
  Widget _close(BuildContext context, ExamHour hour, Color color) {
    final l10n = context.l10n;
    return IconButton(
      key: const Key('exam-hour-hide'),
      tooltip: l10n.examHourHide,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      icon: Icon(AppIcons.close, size: 18, color: color),
      onPressed: () => ref.read(examHourCardSnoozeProvider.notifier).set(hour.endsAt),
    );
  }

  Widget _during(BuildContext context, ExamHour hour, DateTime now) {
    final l10n = context.l10n;
    final palette = context.palette;
    final live = ref.watch(liveActivityProvider(widget.level)).value;
    return Tile(
      key: const Key('exam-hour-during'),
      color: palette.brand,
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: palette.onBrand, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.examHourNow.toUpperCase(), style: AppType.overline.copyWith(color: palette.onBrand))),
          Text(l10n.examHourLeft(waitText(l10n, hour.untilEnd(now))), style: AppType.footnote.copyWith(color: palette.onBrand)),
          const SizedBox(width: 4),
          _close(context, hour, palette.onBrand),
        ]),
        const SizedBox(height: 8),
        Text(
          examHourLiveText(l10n, live, widget.level),
          key: const Key('exam-hour-count'),
          style: AppType.headline.copyWith(color: palette.onBrand),
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('exam-hour-search'),
          style: FilledButton.styleFrom(backgroundColor: palette.onBrand, foregroundColor: palette.brand, minimumSize: const Size.fromHeight(48)),
          onPressed: widget.onSearch,
          child: Text(l10n.examHourSearchNow),
        ),
      ]),
    );
  }

  Widget _before(BuildContext context, ExamHour hour, DateTime now) {
    final l10n = context.l10n;
    final palette = context.palette;
    final time = hm(hour.startsAt);
    final days = localDay(hour.startsAt).difference(localDay(now)).inDays;
    final when = switch (days) {
      0 => l10n.examHourToday(time, waitText(l10n, hour.untilStart(now))),
      1 => l10n.examHourTomorrow(time),
      _ => l10n.examHourOnDay(dayWord(context, hour.startsAt, now), time),
    };
    final reminderOn = ref.watch(examHourReminderProvider);
    return Tile(
      key: const Key('exam-hour-before'),
      padding: const EdgeInsets.all(16),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: palette.roleA.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadii.input)),
          child: Icon(AppIcons.agenda, color: palette.roleA, size: 22),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l10n.examHourAt(time), style: AppType.headline.copyWith(color: palette.textPrimary)),
            const SizedBox(height: 2),
            Text(when, key: const Key('exam-hour-when'), style: AppType.subhead.copyWith(color: palette.textPrimary)),
            const SizedBox(height: 4),
            Text(l10n.examHourWhy, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
            const SizedBox(height: 8),
            if (reminderOn)
              Text(l10n.examHourReminderOn, key: const Key('exam-hour-reminder-on'), style: AppType.footnote.copyWith(color: palette.link))
            else
              OutlinedButton(
                key: const Key('exam-hour-remind'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: () => turnOnExamHourReminder(context, ref),
                child: Text(l10n.examHourRemindMe),
              ),
          ]),
        ),
        _close(context, hour, palette.textTertiary),
      ]),
    );
  }
}
