// Settings › Language (D-101): follow the phone, or one of the app's
// languages, each written in its own language. The legal documents stay in
// Spanish whatever is picked (legal_screen.dart says so).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/app_languages.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/ui_sounds.dart';

/// The name of the language the app shows now, in that language.
String currentLanguageName(BuildContext context) => appLanguageNames[Localizations.localeOf(context).languageCode] ?? '';

/// The Language screen (see the file header).
class LanguageScreen extends ConsumerWidget {
  const LanguageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final chosen = ref.watch(localeProvider)?.languageCode;
    void pick(String? code) {
      ref.read(uiSoundsProvider).play(UiSound.toggle);
      final controller = ref.read(localeProvider.notifier);
      code == null ? controller.followDevice() : controller.set(Locale(code));
    }

    Widget row(String? code, String title, {String? subtitle}) {
      final selected = chosen == code;
      return ListTile(
        key: Key('language-${code ?? 'device'}'),
        title: Text(title, style: AppType.body.copyWith(color: palette.textPrimary)),
        subtitle: subtitle == null ? null : Text(subtitle, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        trailing: selected ? Icon(AppIcons.check, color: palette.brand) : null,
        selected: selected,
        onTap: () => pick(code),
      );
    }

    final codes = [
      for (final code in appLanguageNames.keys)
        if (LocaleController.supported.any((l) => l.languageCode == code)) code,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.languageTitle)),
      body: ListView(padding: const EdgeInsets.all(AppSpace.screen), children: [
        GroupedSection(dividerIndent: 16, children: [row(null, l10n.languageFollowPhone, subtitle: l10n.languageFollowPhoneHint)]),
        GroupedSection(dividerIndent: 16, children: [for (final code in codes) row(code, appLanguageNames[code]!)]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Text(l10n.languageLegalNote, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        ),
      ]),
    );
  }
}
