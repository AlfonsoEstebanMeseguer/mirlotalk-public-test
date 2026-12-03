// The UI languages (D-101): one variant per language, no regional languages
// or dialects (Alfonso, 2026-11-30). Each name is written in its own language,
// so anyone finds theirs whatever the app is showing. The order is the list's.
import 'dart:ui' show Locale;

/// Language code -> its own name.
const appLanguageNames = <String, String>{
  'en': 'English',
  'es': 'Español',
  'pt': 'Português',
  'fr': 'Français',
  'it': 'Italiano',
  'de': 'Deutsch',
  'nl': 'Nederlands',
  'pl': 'Polski',
  'ro': 'Română',
  'cs': 'Čeština',
  'el': 'Ελληνικά',
  'hu': 'Magyar',
  'sv': 'Svenska',
  'da': 'Dansk',
  'nb': 'Norsk bokmål',
  'fi': 'Suomi',
  'uk': 'Українська',
  'ru': 'Русский',
  'tr': 'Türkçe',
  'ar': 'العربية',
  'hi': 'हिन्दी',
  'id': 'Bahasa Indonesia',
  'vi': 'Tiếng Việt',
  'th': 'ไทย',
  'zh': '中文（简体）',
  'ja': '日本語',
  'ko': '한국어',
};

/// Older or generic codes some phones report for a language the app has.
const _aliases = <String, String>{'no': 'nb', 'nn': 'nb', 'in': 'id'};

/// [locale]'s language code as the app spells it.
String appLanguageCode(Locale locale) => _aliases[locale.languageCode] ?? locale.languageCode;
