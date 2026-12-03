// App-side observability (D-061, D-063, docs/OBSERVABILITY.md): Sentry for
// errors, PostHog for the few events only the phone sees. Each half is off
// until its key arrives through --dart-define (env/dev.json), so a build without
// keys behaves exactly as before.
//
// What the server already emits (signup, subscription, matches, exam states,
// meetings) is NOT in [AppEvent]: sending it from here too would count it twice
// and let a modified client fake it.

library;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show RouteSettings;
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../config/env.dart';

/// Client-only events (CLAUDE.md §11). The wire name is snake_case, the same
/// convention as the server's events, so PostHog sees one name per event.
enum AppEvent {
  paywallViewed,
  matchmakingStarted,
  matchmakingPromptShown,
  matchmakingPromptAccepted,
  textToggleUsed,
  timerToggleUsed,
  appOpenAdShown,
  // Exam hour (D-089).
  examHourCardShown,
  examHourReminderSet,
  examHourReminderOpened;

  /// The event name PostHog receives: snake_case, like the server's events.
  String get wireName => name.replaceAllMapped(RegExp('[A-Z]'), (match) => '_${match[0]!.toLowerCase()}');
}

/// Sentry and PostHog behind one small API, each a no-op until its key is set.
/// Use [Telemetry.instance]; [init] once at start-up.
class Telemetry {
  Telemetry._();
  static final Telemetry instance = Telemetry._();

  // Injected at build time; empty when not configured.
  static const sentryDsn = String.fromEnvironment('SENTRY_DSN_APP');
  static const posthogApiKey = String.fromEnvironment('POSTHOG_API_KEY');
  static const posthogHost =
      String.fromEnvironment('POSTHOG_HOST', defaultValue: 'https://eu.i.posthog.com');

  /// Whether error reports are sent: true when a Sentry DSN was built in.
  bool get errorsEnabled => sentryDsn.isNotEmpty;

  /// Configured AND allowed by the user (Settings > Share usage statistics, D-064).
  bool get analyticsEnabled => posthogApiKey.isNotEmpty && _analyticsAllowed;

  /// SharedPreferences key of the device copy of the choice. The server keeps
  /// the real one (profiles_private.analytics_opt_out), synced at sign-in.
  static const optOutPrefKey = 'analytics_opt_out';

  String? _userId;
  bool _analyticsAllowed = true;
  bool _posthogReady = false;

  /// Per-run caps: one bug in a loop, or a tampered build, cannot burn the
  /// monthly Sentry or PostHog quota from a single phone.
  static const maxErrorsPerRun = 50;
  static const maxEventsPerRun = 300;
  static const maxTransactionsPerRun = 100;
  int _errorsSent = 0;
  int _transactionsSent = 0;
  int _eventsSent = 0;

  /// Share of runs whose performance is traced (app start, screen loads,
  /// slow and frozen frames), from `--dart-define=SENTRY_TRACES_SAMPLE_RATE`.
  /// Off (0) unless the build sets it; the Privacy Policy covers performance
  /// data since 2026-11-24 (D-077). The TestFlight workflow builds with 0.1.
  /// 0.1 keeps a few hundred daily users well inside Sentry's free tier.
  static final tracesSampleRate =
      (double.tryParse(const String.fromEnvironment('SENTRY_TRACES_SAMPLE_RATE')) ?? 0).clamp(0.0, 1.0);

  /// For `SentryNavigatorObserver.routeNameExtractor`: keeps the route name (a
  /// pattern such as `/chat/:id`) and drops its arguments, which go_router
  /// fills with the path and query parameters (ids) and Sentry would copy
  /// into every navigation breadcrumb.
  static RouteSettings? routeWithoutArguments(RouteSettings? settings) =>
      settings == null ? null : RouteSettings(name: settings.name);

  /// [data] without the route arguments Sentry adds to screen transactions.
  @visibleForTesting
  static Map<String, dynamic>? withoutRouteArguments(Map<String, dynamic>? data) {
    if (data == null || !data.containsKey(_routeArgumentsKey)) return data;
    final out = {...data}..remove(_routeArgumentsKey);
    return out.isEmpty ? null : out;
  }

  static const _routeArgumentsKey = 'route_settings_arguments';

  /// Once, from main(), before runApp. Never throws: telemetry must not stop
  /// the app from starting. [analyticsAllowed]: the device copy of the opt-out.
  Future<void> init({bool analyticsAllowed = true}) async {
    _analyticsAllowed = analyticsAllowed;
    if (errorsEnabled) {
      try {
        // Installs the Flutter / platform / isolate error handlers itself.
        await SentryFlutter.init((o) {
          o.dsn = sentryDsn;
          o.environment = kReleaseMode ? 'production' : 'debug';
          if (BuildInfo.number.isNotEmpty) o.dist = BuildInfo.number;
          o.sendDefaultPii = false; // no IP, no device name
          o.attachScreenshot = false; // the screen may show names and chat
          o.attachViewHierarchy = false;
          o.beforeSend = (event, hint) => ++_errorsSent > maxErrorsPerRun ? null : event;
          // App start, screen loads and janky frames (docs/OBSERVABILITY.md).
          if (tracesSampleRate > 0) o.tracesSampleRate = tracesSampleRate;
          o.beforeSendTransaction = (tx, hint) {
            if (++_transactionsSent > maxTransactionsPerRun) return null;
            // SentryNavigatorObserver copies the route arguments (go_router: the
            // path and query parameters, i.e. chat and session ids) into the
            // transaction data, bypassing the route extractor.
            // ignore: deprecated_member_use, where the SDK itself still puts that data
            tx.extra = withoutRouteArguments(tx.extra);
            tx.contexts.trace?.data = withoutRouteArguments(tx.contexts.trace?.data);
            return tx;
          };
        });
      } catch (e) {
        debugPrint('[telemetry] sentry init failed: $e');
      }
    }
    if (posthogApiKey.isNotEmpty) {
      try {
        final c = PostHogConfig(posthogApiKey)
          ..optOut = !_analyticsAllowed // opted out: nothing is captured, not even app opens
          ..host = posthogHost
          ..debug = kDebugMode
          ..captureApplicationLifecycleEvents = true // app opened/backgrounded: retention D1/D7/D30
          ..personProfiles = PostHogPersonProfiles.identifiedOnly
          ..disableGeoIp = true // no city/country from the IP: the Privacy Policy promises no location
          ..sessionReplay = false
          ..surveys = false
          ..preloadFeatureFlags = false;
        await Posthog().setup(c);
        _posthogReady = true;
      } catch (e) {
        debugPrint('[telemetry] posthog init failed: $e');
      }
    }
  }

  /// Report a caught error. Uncaught ones reach Sentry on their own.
  void captureError(Object error, StackTrace? stack, {String? hint}) {
    if (!errorsEnabled) {
      if (kDebugMode) debugPrint('[telemetry] error: $error${hint == null ? '' : ' ($hint)'}');
      return;
    }
    Sentry.captureException(error, stackTrace: stack, hint: hint == null ? null : Hint.withMap({'hint': hint}))
        .ignore();
  }

  /// Track a client event. Never pass PII in [properties]; the distinct id is
  /// the user's uuid, set by identify().
  void track(AppEvent event, {Map<String, Object> properties = const {}}) {
    if (!analyticsEnabled || ++_eventsSent > maxEventsPerRun) return;
    Posthog().capture(eventName: event.wireName, properties: properties).ignore();
  }

  /// The Settings switch. Opting out stops PostHog on the phone at once and
  /// forgets the identity it holds; Sentry (errors, no profiling) is unaffected.
  Future<void> setAnalyticsAllowed(bool allowed) async {
    if (allowed == _analyticsAllowed) return;
    _analyticsAllowed = allowed;
    if (!_posthogReady) return;
    try {
      if (allowed) {
        await Posthog().optIn();
        final id = _userId;
        if (id != null) await Posthog().identify(userId: id);
      } else {
        await Posthog().reset();
        await Posthog().optOut();
      }
    } catch (e) {
      debugPrint('[telemetry] posthog opt-in/out failed: $e');
    }
  }

  /// Bind the current user (uuid only) and clear it on sign-out. Called on
  /// every auth change, including token refreshes: only a real change acts.
  void identify(String? userId) {
    if (userId == _userId) return;
    final had = _userId != null;
    _userId = userId;
    if (errorsEnabled) {
      Sentry.configureScope((scope) => scope.setUser(userId == null ? null : SentryUser(id: userId)));
    }
    if (!analyticsEnabled) return;
    if (userId != null) {
      Posthog().identify(userId: userId).ignore();
    } else if (had) {
      Posthog().reset().ignore();
    }
  }
}
