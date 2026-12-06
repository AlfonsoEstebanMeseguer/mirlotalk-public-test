// Settings › Appearance (D-096): light / dark / system, the visual style and
// the accent colour (D-083), and the text size. All stored on the phone and
// applied at once.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/ui_sounds.dart';

/// The Appearance screen (see the file header).
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    void sound() => ref.read(uiSoundsProvider).play(UiSound.toggle);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appearanceTitle)),
      body: ListView(padding: const EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 24), children: [
        // One look (D-113) in light or dark (D-114); no style or colour to pick.
        SectionHeader(l10n.themeSection),
        AppSegmented<ThemeMode>(
          items: [
            SegmentItem(ThemeMode.light, l10n.themeLight),
            SegmentItem(ThemeMode.dark, l10n.themeDark),
            SegmentItem(ThemeMode.system, l10n.themeSystem),
          ],
          selected: ref.watch(themeModeProvider),
          onChanged: (m) {
            sound();
            ref.read(themeModeProvider.notifier).set(m);
          },
        ),
        SectionHeader(l10n.textSizeSection),
        AppSegmented<AppTextSize>(
          items: [
            SegmentItem(AppTextSize.small, l10n.textSizeSmall, key: const Key('text-size-small')),
            SegmentItem(AppTextSize.normal, l10n.textSizeNormal, key: const Key('text-size-normal')),
            SegmentItem(AppTextSize.large, l10n.textSizeLarge, key: const Key('text-size-large')),
          ],
          selected: ref.watch(textSizeProvider),
          onChanged: (size) {
            sound();
            ref.read(textSizeProvider.notifier).set(size);
          },
        ),
        const SizedBox(height: 12),
        Tile(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.textSizePreview, key: const Key('text-size-preview'), style: AppType.body.copyWith(color: palette.textPrimary)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
          child: Text(l10n.textSizeHint, style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        ),
      ]),
    );
  }
}
