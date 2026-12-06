// The App Store / Play review sheet, asked for after a good session (ASO,
// 2026-12-05). Only after the user rates a partner well (average >= 4) for the
// second time, and at most once every 120 days; the system also caps it
// (iOS: three times a year) and may show nothing at all.
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/feedback/peer_rating.dart';

/// Good sessions needed before the first ask.
const reviewMinGoodSessions = 2;

/// Days between two asks.
const reviewCooldownDays = 120;

const _goodKey = 'review.goodSessions', _lastKey = 'review.lastAskedMs';

/// Whether [rating] counts as a good session: scored, with an average of 4 or more.
bool isGoodSession(PeerRating rating) {
  if (rating.isEmpty) return false;
  final scores = rating.scores.values;
  return scores.reduce((a, b) => a + b) / scores.length >= 4;
}

/// Whether to ask now, after [goodSessions] good sessions, last asked at
/// [lastAskedMs] (null: never).
bool shouldAskForReview({required int goodSessions, required int? lastAskedMs, required int nowMs}) =>
    goodSessions >= reviewMinGoodSessions &&
    (lastAskedMs == null || nowMs - lastAskedMs >= reviewCooldownDays * Duration.millisecondsPerDay);

/// Counts [rating] and shows the review sheet when [shouldAskForReview] says so.
/// Never throws: a missing sheet must not break the feedback screen.
Future<void> maybeAskForReview(PeerRating rating) async {
  try {
    if (!isGoodSession(rating)) return;
    final prefs = await SharedPreferences.getInstance();
    final good = (prefs.getInt(_goodKey) ?? 0) + 1;
    await prefs.setInt(_goodKey, good);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!shouldAskForReview(goodSessions: good, lastAskedMs: prefs.getInt(_lastKey), nowMs: now)) return;
    final review = InAppReview.instance;
    if (!await review.isAvailable()) return;
    await prefs.setInt(_lastKey, now);
    await review.requestReview();
  } catch (_) {}
}
