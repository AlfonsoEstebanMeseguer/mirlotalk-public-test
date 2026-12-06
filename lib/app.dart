import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/l10n/l10n.dart';
import 'core/router/router.dart';
import 'core/theming/app_theme.dart';
import 'core/theming/appearance.dart';
import 'core/theming/preferences.dart';
import 'core/ui/text_scale.dart';
import 'core/ui/ui_sounds.dart';
import 'data/auth/auth_repository.dart';
import 'data/profile/avatar_repository.dart';
import 'features/matchmaking/matchmaking_controller.dart';

/// The root widget: theme, locale and router, plus the app-wide listeners (a
/// match found on any screen, the avatar caches cleared at sign-out).
class SpeakingApp extends ConsumerWidget {
  const SpeakingApp({super.key});

  // Built once per appearance: the app rebuilds on every theme or language change.
  static final _themes = <(Brightness, bool, AppStyle, AppAccent), ThemeData>{};
  static ThemeData _theme(Brightness brightness, bool contrast, AppStyle style, AppAccent accent) =>
      _themes.putIfAbsent((brightness, contrast, style, accent), () => buildTheme(brightness, highContrast: contrast, style: style, accent: accent));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // A match can arrive on any screen (the search keeps running in the tabs).
    ref.listen(matchmakingProvider, (prev, next) {
      final id = next.matchedSessionId;
      if (id != null && id != prev?.matchedSessionId) {
        ref.read(uiSoundsProvider).play(UiSound.match);
        ref.read(routerProvider).go('/session/$id');
        ref.read(matchmakingProvider.notifier).consumeMatch();
      }
    });
    // Signed out (or account deleted): other people's photos leave the phone.
    ref.listen(authUserProvider, (prev, next) {
      if (prev?.value != null && next.hasValue && next.value == null) clearAvatarCaches(ref).ignore();
    });
    final look = ref.watch(appearanceProvider);
    final textSize = ref.watch(textSizeProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appName,
      theme: _theme(Brightness.light, false, look.style, look.accent),
      darkTheme: _theme(Brightness.dark, false, look.style, look.accent),
      highContrastTheme: _theme(Brightness.light, true, look.style, look.accent),
      highContrastDarkTheme: _theme(Brightness.dark, true, look.style, look.accent),
      // Under every route: glassmorphism's gradient (each page also paints its own).
      builder: (context, child) {
        // Every screen's text at the size picked in Appearance; the exam gives it back (text_scale.dart).
        return StyleBackdrop(child: AppTextScale(factor: textSize.factor, child: child!));
      },
      // Light <-> dark eases instead of flashing (the palette lerps).
      themeAnimationDuration: const Duration(milliseconds: 300),
      themeAnimationCurve: Curves.easeInOut,
      themeMode: ref.watch(themeModeProvider), // light and dark again (D-114)
      locale: ref.watch(localeProvider),
      supportedLocales: LocaleController.supported,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      localeResolutionCallback: (device, _) => resolveAppLocale(device),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
