/// Launch switches (D-067). The app opens FREE for everyone to grow the user
/// base: everything about subscriptions and the premium (Pro) simulated partner
/// is hidden, not deleted. Each one comes back by building with
/// --dart-define=FEATURE_SUBSCRIPTIONS=true / FEATURE_PREMIUM_PRACTICE=true.
/// The server side stays as is: `app_config.assume_paid` (D-020) already gives
/// every new user an active Standard plan, so nobody meets a paywall.
abstract final class Features {
  /// Subscription card, plans, "Upgrade to Pro", paywall.
  static const subscriptions = bool.fromEnvironment('FEATURE_SUBSCRIPTIONS');

  /// "Practise with a simulated premium (VIP) partner" on Home. On by default
  /// since 2026-11-28 (D-083): it is offline practice only, the Pro controls
  /// move nothing but the local exam. FEATURE_PREMIUM_PRACTICE=false hides it.
  static const premiumPractice = bool.fromEnvironment('FEATURE_PREMIUM_PRACTICE', defaultValue: true);

  /// Session recordings: the lobby switch and the Profile list. Hidden until
  /// recording is implemented end to end (2026-11-29). FEATURE_RECORDINGS=true
  /// brings both back; the server side is untouched.
  static const recordings = bool.fromEnvironment('FEATURE_RECORDINGS');

  /// The daily exam hour (D-089): the Mirlo card, the live count, the reminder
  /// and the longer search prompt. The server can also switch it off without a
  /// release (app_config.exam_hour.enabled); FEATURE_EXAM_HOUR=false hides it here.
  static const examHour = bool.fromEnvironment('FEATURE_EXAM_HOUR', defaultValue: true);

  /// Settings › Next goals: the roadmap (D-102; an empty placeholder before,
  /// D-099). On by default; FEATURE_NEXT_GOALS=false hides it.
  static const nextGoals = bool.fromEnvironment('FEATURE_NEXT_GOALS', defaultValue: true);
}
