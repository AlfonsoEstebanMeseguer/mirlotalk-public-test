// Days in a row the app was opened (2026-12-05), kept on this phone only
// (Alfonso's choice: no server table). Each start records today's local date;
// the streak counts back from today, or from yesterday while today has not
// been opened yet, as the exam streak does (D-099).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theming/preferences.dart';
import '../../domain/account/streak.dart' show dailyStreak;

/// The days kept: enough for a long streak, small enough to never matter.
const connectedDaysKept = 400;

/// Records today and returns the streak of days the app was opened.
class ConnectedStreak extends Notifier<int> {
  static const _key = 'connected_days';

  @override
  int build() {
    try {
      final prefs = ref.read(sharedPreferencesProvider);
      final today = ref.read(connectedStreakClockProvider)();
      final stamp = _stamp(today);
      final days = prefs.getStringList(_key) ?? const <String>[];
      final all = days.contains(stamp) ? days : [...days, stamp];
      final kept = all.length > connectedDaysKept ? all.sublist(all.length - connectedDaysKept) : all;
      if (kept.length != days.length) prefs.setStringList(_key, kept);
      return dailyStreak([for (final day in kept) if (DateTime.tryParse(day) case final DateTime at) at], today);
    } catch (_) {
      return 0; // no preferences (some widget tests)
    }
  }

  static String _stamp(DateTime t) {
    final local = t.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)}';
  }
}

/// The clock [ConnectedStreak] reads; tests override it before the first build.
final connectedStreakClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// See [ConnectedStreak].
final connectedStreakProvider = NotifierProvider<ConnectedStreak, int>(ConnectedStreak.new);
