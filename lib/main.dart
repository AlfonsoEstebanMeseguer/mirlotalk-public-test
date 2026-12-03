import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/env.dart';
import 'core/legal/bundled_licenses.dart';
import 'core/telemetry/analytics_consent.dart';
import 'core/telemetry/telemetry.dart';
import 'core/theming/preferences.dart';

/// Starts the app: checks the build's configuration, initialises telemetry,
/// preferences and Supabase side by side, applies the server's analytics
/// choice before identifying the user, and runs [SpeakingApp].
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const env = Env.fromDefines;
  env.assertSafe();
  registerBundledLicenses();
  // Cold start: the three platform set-ups do not depend on each other, so
  // they run side by side instead of one after another before the first frame.
  final prefsRead = SharedPreferences.getInstance();
  await Future.wait([
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    prefsRead.then((prefs) => Telemetry.instance.init(analyticsAllowed: analyticsAllowedOnDevice(prefs))),
    if (env.hasBackend) Supabase.initialize(url: env.supabaseUrl, publishableKey: env.supabaseAnonKey),
  ]);
  final prefs = await prefsRead;
  if (env.hasBackend) {
    final client = Supabase.instance.client;
    // The server copy of the opt-out wins (D-064), and is applied BEFORE identify.
    // The direct call below, the initialSession event and every hourly token
    // refresh all report the same id: once the server choice of that user is
    // applied, the repeats do nothing. Until then (offline start) each one
    // retries the read.
    Object? last = const Object(); // "nothing reported yet"
    String? synced; // the user whose server choice is applied (or being read)
    // Applies the server's opt-out of [id] once, then identifies them.
    Future<void> onUser(String? id) async {
      if (id == last && (id == null || id == synced)) return;
      last = id;
      if (id == null) synced = null; // signing in again re-reads the choice
      if (id != null && id != synced) {
        synced = id; // claimed before the await: an event arriving meanwhile does not read it again
        final applied = await applyServerAnalyticsChoice(prefs, () async {
          final row = await client.from('profiles_private').select('analytics_opt_out').eq('id', id).maybeSingle();
          return row?['analytics_opt_out'] as bool?;
        });
        if (!applied && synced == id) synced = null; // offline: the next event retries
      }
      Telemetry.instance.identify(id);
    }
    onUser(client.auth.currentUser?.id).ignore();
    client.auth.onAuthStateChange.listen((state) => onUser(state.session?.user.id).ignore(), onError: (Object _) {});
  }
  runApp(ProviderScope(
    overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    child: const SpeakingApp(),
  ));
}
