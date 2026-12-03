// The daily streak (D-099): consecutive days, in the phone's own calendar, on
// which I finished an exam with another person (exam_history.completed, which
// the server sets when the session ends; simulated practice is not there).
// The streak survives the day until midnight: if I finished one yesterday and
// none yet today, it still counts. Shown up to [streakGoal]; past that it
// stays full while it lasts.

/// The day the streak line fills up (the explosion).
const streakGoal = 10;

/// How many days back are worth reading to know the shown streak.
const streakLookback = Duration(days: streakGoal + 2);

/// The streak at [now] for exams finished at [finishedAt] (any order, any
/// time zone: each is counted on the phone's local date).
int dailyStreak(Iterable<DateTime> finishedAt, DateTime now) {
  DateTime dayOf(DateTime t) {
    final local = t.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  final days = {for (final t in finishedAt) dayOf(t)};
  final today = dayOf(now);
  // DateTime(y, m, d - 1) walks calendar days, so a DST change never skips one.
  var day = days.contains(today) ? today : DateTime(today.year, today.month, today.day - 1);
  var streak = 0;
  while (days.contains(day)) {
    streak++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return streak;
}

/// The streak as the line shows it: 0 to [streakGoal].
int shownStreak(int streak) => streak.clamp(0, streakGoal);
