// Theme (system by default, persistent override), UI language (D-101: every
// language with an .arb file) and the other on-device settings.
// Written AND read back on start: a setting nobody reads is a lying button (vault).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/app_localizations.dart';
import '../l10n/app_languages.dart';
import 'appearance.dart';

/// The app's [SharedPreferences], loaded before `runApp` and injected with an
/// override in `main()`. Reading it without that override throws.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('overridden in main()'),
);

/// The theme setting: [ThemeMode.system] by default, or the user's override,
/// stored on the device.
class ThemeModeController extends Notifier<ThemeMode> {
  static const _key = 'theme_mode';

  @override
  ThemeMode build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    return ThemeMode.values.firstWhere((mode) => mode.name == stored, orElse: () => ThemeMode.system);
  }

  /// Applies [mode] now and stores it for the next start.
  Future<void> set(ThemeMode mode) async {
    state = mode;
    await ref.read(sharedPreferencesProvider).setString(_key, mode.name);
  }
}

/// The theme setting, watched by [SpeakingApp].
final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

/// The language the app uses when the phone's is not supported (D-100).
const fallbackLocale = Locale('en');

/// The app language for the phone's [device] language: the same language if
/// the app has it (any region, older codes too), else [fallbackLocale].
Locale resolveAppLocale(Locale? device) {
  final code = device == null ? null : appLanguageCode(device);
  return LocaleController.supported.firstWhere((locale) => locale.languageCode == code, orElse: () => fallbackLocale);
}

/// The UI language setting, stored on the device. The state is null while the
/// app follows the device language.
class LocaleController extends Notifier<Locale?> {
  static const _key = 'ui_locale';
  /// Every language with an `.arb` file (D-101), in the approved order
  /// (English first; gen-l10n sorts its own list alphabetically).
  static final supported = [
    for (final code in appLanguageNames.keys)
      if (AppLocalizations.supportedLocales.any((l) => l.languageCode == code)) Locale(code),
  ];

  /// Null = follow the device (falls back to [fallbackLocale] if unsupported).
  @override
  Locale? build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    return stored == null ? null : Locale(stored);
  }

  /// Switches the UI to [locale] now and stores it for the next start.
  Future<void> set(Locale locale) async {
    state = locale;
    await ref.read(sharedPreferencesProvider).setString(_key, locale.languageCode);
  }

  /// Goes back to following the phone's language.
  Future<void> followDevice() async {
    state = null;
    await ref.read(sharedPreferencesProvider).remove(_key);
  }
}

/// The UI language setting, watched by [SpeakingApp].
final localeProvider = NotifierProvider<LocaleController, Locale?>(LocaleController.new);

/// The user's appearance (D-083): visual style and accent colour, stored on
/// the device. Cristal + cobalt until the user picks something else.
class AppearanceController extends Notifier<({AppStyle style, AppAccent accent})> {
  static const _styleKey = 'app_style';
  static const _accentKey = 'app_accent';

  @override
  ({AppStyle style, AppAccent accent}) build() {
    final prefs = ref.read(sharedPreferencesProvider);
    final style = AppStyle.values.firstWhere((s) => s.name == prefs.getString(_styleKey), orElse: () => AppStyle.cristal);
    final accent = AppAccent.values.firstWhere((a) => a.name == prefs.getString(_accentKey), orElse: () => AppAccent.cobalt);
    return (style: style, accent: accent);
  }

  /// Applies [style] now and stores it for the next start.
  Future<void> setStyle(AppStyle style) async {
    state = (style: style, accent: state.accent);
    await ref.read(sharedPreferencesProvider).setString(_styleKey, style.name);
  }

  /// Applies [accent] now and stores it for the next start.
  Future<void> setAccent(AppAccent accent) async {
    state = (style: state.style, accent: accent);
    await ref.read(sharedPreferencesProvider).setString(_accentKey, accent.name);
  }
}

/// The appearance setting, watched by [SpeakingApp].
final appearanceProvider = NotifierProvider<AppearanceController, ({AppStyle style, AppAccent accent})>(AppearanceController.new);

/// The text size picked in Settings › Appearance (D-096), on top of the
/// system's own size. [normal] is the size every screen had before (D-084).
enum AppTextSize {
  small(0.80),
  normal(0.88),
  large(1.0);

  const AppTextSize(this.factor);

  /// How much the system's text size is multiplied by outside the exam.
  final double factor;
}

/// The text size setting, stored on the device; [AppTextSize.normal] by default.
class TextSizeController extends Notifier<AppTextSize> {
  static const _key = 'text_size';

  @override
  AppTextSize build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    return AppTextSize.values.firstWhere((s) => s.name == stored, orElse: () => AppTextSize.normal);
  }

  /// Applies [size] now and stores it for the next start.
  Future<void> set(AppTextSize size) async {
    state = size;
    await ref.read(sharedPreferencesProvider).setString(_key, size.name);
  }
}

/// The text size setting, watched by [SpeakingApp].
final textSizeProvider = NotifierProvider<TextSizeController, AppTextSize>(TextSizeController.new);
