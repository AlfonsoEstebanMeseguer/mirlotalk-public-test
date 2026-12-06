// Settings › Notifications (D-096): today only the exam hour reminder, a local
// notification the phone schedules (D-089). Push alerts for meetings and
// messages wait for Firebase; the screen says so instead of a dead switch.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/env.dart';
import '../../core/config/features.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/ui_sounds.dart';
import '../../data/auth/auth_repository.dart';
import '../agenda/agenda_common.dart' show hm;
import '../exam_hour/exam_hour.dart';
import '../exam_hour/exam_hour_card.dart' show examHourCardSnoozeProvider, turnOnExamHourReminder;
import '../exam_hour/exam_hour_reminder.dart';

/// The Notifications screen (see the file header).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final hint = AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400);
    final signedIn = ref.watch(authUserProvider).value != null;
    final reminder = signedIn && Features.examHour && Env.fromDefines.hasBackend;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.notificationsSection)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        if (reminder) ...[
          const GroupedSection(children: [ExamHourReminderSwitch(), _ExamHourCardSwitch()]),
          Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 0), child: Text(l10n.examHourReminderLocal, style: hint)),
        ],
        GroupedSection(children: [
          ListTile(
            key: const Key('notifications-push-coming'),
            enabled: false,
            leading: Icon(AppIcons.bellOff, color: palette.textTertiary),
            title: Text(l10n.pushComingTitle),
            subtitle: Text(l10n.pushComingBody, style: hint),
          ),
        ]),
      ]),
    );
  }
}

/// The exam hour reminder (D-089). Turning it on asks for the permission.
class ExamHourReminderSwitch extends ConsumerWidget {
  const ExamHourReminderSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final starts = ref.watch(examHourProvider).value?.startsAt;
    return SwitchListTile(
      key: const Key('settings-exam-hour-reminder'),
      secondary: Icon(AppIcons.clock, color: palette.textSecondary),
      title: Text(l10n.examHourReminderSetting),
      subtitle: starts == null
          ? null
          : Text(l10n.examHourReminderSettingHint(hm(starts)),
              style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
      value: ref.watch(examHourReminderProvider),
      onChanged: (on) {
        ref.read(uiSoundsProvider).play(UiSound.toggle);
        on ? turnOnExamHourReminder(context, ref) : ref.read(examHourReminderProvider.notifier).set(false);
      },
    );
  }
}

/// Whether Mirlo shows the exam hour card at all (its × only hides it until
/// the window ends).
class _ExamHourCardSwitch extends ConsumerWidget {
  const _ExamHourCardSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    return SwitchListTile(
      key: const Key('settings-exam-hour-card'),
      secondary: Icon(AppIcons.agenda, color: palette.textSecondary),
      title: Text(l10n.examHourCardSetting),
      subtitle: Text(l10n.examHourCardSettingHint, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
      value: ref.watch(examHourCardOnProvider),
      onChanged: (on) {
        ref.read(uiSoundsProvider).play(UiSound.toggle);
        ref.read(examHourCardOnProvider.notifier).set(on);
        if (on) ref.read(examHourCardSnoozeProvider.notifier).set(null);
      },
    );
  }
}
