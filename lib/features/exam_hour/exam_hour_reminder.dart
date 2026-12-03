// The exam hour reminder (D-089): a LOCAL notification 10 min before each
// window, so it needs no server and no Firebase. The server's next 7 starts
// are scheduled one by one (not "every day at 19:50"), so a daylight-saving
// change or a new hour in app_config never shifts the reminder; they are
// rescheduled every time the exam hour is read. Off until the user turns it on;
// the notification permission is asked only then.
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../core/telemetry/telemetry.dart';
import '../../core/theming/preferences.dart';
import '../../l10n/app_localizations.dart';
import 'exam_hour.dart';

/// How long before the window the reminder rings.
const examHourReminderLead = Duration(minutes: 10);

/// What the phone can do with reminders. Tests use a fake.
abstract class ExamHourReminders {
  /// Asks for the notification permission; true when granted.
  Future<bool> requestPermission();

  /// Replaces every scheduled reminder with one per [starts], [examHourReminderLead] before it.
  Future<void> schedule(List<DateTime> starts, {required String title, required String body});

  /// Cancels every scheduled reminder.
  Future<void> cancel();
}

/// [ExamHourReminders] on flutter_local_notifications.
class LocalExamHourReminders implements ExamHourReminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Ids 8800..8806: one per upcoming start, so a new schedule overwrites them.
  static const _firstId = 8800;
  static const _count = 7;

  Future<void> _init() async {
    if (_ready) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked in requestPermission, never at start-up.
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (_) => Telemetry.instance.track(AppEvent.examHourReminderOpened),
    );
    _ready = true;
  }

  @override
  Future<bool> requestPermission() async {
    await _init();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await android?.requestNotificationsPermission() ?? true;
    }
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  @override
  Future<void> schedule(List<DateTime> starts, {required String title, required String body}) async {
    await _init();
    await cancel();
    final now = DateTime.now().toUtc();
    final details = NotificationDetails(
      android: AndroidNotificationDetails('exam_hour', title, channelDescription: body),
      iOS: const DarwinNotificationDetails(),
    );
    var id = _firstId;
    for (final start in starts.take(_count)) {
      final at = start.toUtc().subtract(examHourReminderLead);
      if (!at.isAfter(now)) continue;
      await _plugin.zonedSchedule(
        id: id++,
        // Absolute instants in UTC: no time-zone database needed on the phone.
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: details,
        // Inexact is fine for "in 10 min" and needs no exact-alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    }
  }

  @override
  Future<void> cancel() async {
    await _init();
    for (var id = _firstId; id < _firstId + _count; id++) {
      await _plugin.cancel(id: id);
    }
  }
}

/// The phone's reminders. Overridden in tests.
final examHourRemindersProvider = Provider<ExamHourReminders>((_) => LocalExamHourReminders());

/// Whether the user turned the reminder on (stored on the phone).
class ExamHourReminderController extends Notifier<bool> {
  static const _key = 'exam_hour_reminder';

  @override
  bool build() => ref.read(sharedPreferencesProvider).getBool(_key) ?? false;

  /// Turns the reminder on or off. Turning it on asks for the permission and
  /// returns false (staying off) when the user refuses it.
  Future<bool> set(bool on) async {
    final reminders = ref.read(examHourRemindersProvider);
    if (on) {
      final granted = await reminders.requestPermission().catchError((Object _) => false);
      if (!granted) return false;
      Telemetry.instance.track(AppEvent.examHourReminderSet);
    } else {
      await reminders.cancel().catchError((Object _) {});
    }
    await ref.read(sharedPreferencesProvider).setBool(_key, on);
    state = on;
    return true;
  }
}

/// The reminder switch.
final examHourReminderProvider = NotifierProvider<ExamHourReminderController, bool>(ExamHourReminderController.new);

/// Keeps the scheduled reminders in step with the exam hour and the switch.
/// Watched by Mirlo; does nothing until both are known.
final examHourReminderSyncProvider = Provider<void>((ref) {
  final on = ref.watch(examHourReminderProvider);
  final hour = ref.watch(examHourProvider);
  if (!on || hour.isLoading) return;
  final reminders = ref.read(examHourRemindersProvider);
  final value = hour.value;
  if (value == null) {
    reminders.cancel().catchError((Object _) {}); // switched off on the server
    return;
  }
  final l10n = lookupAppLocalizations(_locale(ref.read(localeProvider)));
  reminders.schedule(value.upcoming, title: l10n.examHourReminderTitle, body: l10n.examHourReminderBody).catchError((Object _) {});
});

/// The UI language, or the phone's when it is supported, else [fallbackLocale].
Locale _locale(Locale? chosen) {
  if (chosen != null) return chosen;
  return resolveAppLocale(PlatformDispatcher.instance.locale);
}
