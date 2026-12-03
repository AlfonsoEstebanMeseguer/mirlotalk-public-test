// Settings → Appearance (D-083): the visual style (four small previews) and
// the accent colour (round swatches). Both apply at once and are remembered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/app_theme.dart';
import '../../core/theming/appearance.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/ui_sounds.dart';

/// The style previews and the accent swatches.
class AppearancePicker extends ConsumerWidget {
  const AppearancePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final look = ref.watch(appearanceProvider);
    final brightness = Theme.of(context).brightness;
    final styleNames = {
      AppStyle.cristal: l10n.styleCristal,
      AppStyle.neumorphism: l10n.styleNeumorphism,
      AppStyle.glass: l10n.styleGlass,
    };
    final accentNames = {
      AppAccent.cobalt: l10n.accentCobalt,
      AppAccent.emerald: l10n.accentEmerald,
      AppAccent.violet: l10n.accentViolet,
      AppAccent.rose: l10n.accentRose,
      AppAccent.amber: l10n.accentAmber,
      AppAccent.graphite: l10n.accentGraphite,
    };
    void sound() => ref.read(uiSoundsProvider).play(UiSound.toggle);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader(l10n.visualStyle),
      GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.25,
        children: [
          for (final style in AppStyle.values)
            _StylePreview(
              key: Key('style-${style.name}'),
              style: style,
              accent: look.accent,
              brightness: brightness,
              name: styleNames[style]!,
              selected: look.style == style,
              onTap: () {
                sound();
                ref.read(appearanceProvider.notifier).setStyle(style);
              },
            ),
        ],
      ),
      SectionHeader(l10n.accentColor),
      Wrap(spacing: 14, runSpacing: 14, children: [
        for (final accent in AppAccent.values)
          Semantics(
            button: true,
            selected: look.accent == accent,
            label: accentNames[accent],
            excludeSemantics: true,
            child: Tooltip(
              message: accentNames[accent]!,
              child: Pressable(
                key: Key('accent-${accent.name}'),
                semanticButton: false,
                pressedScale: 0.88,
                onTap: () {
                  sound();
                  ref.read(appearanceProvider.notifier).setAccent(accent);
                },
                child: AnimatedContainer(
                  duration: AppMotion.fade,
                  width: 44,
                  height: 44,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: look.accent == accent ? palette.textPrimary : Colors.transparent, width: 2.5),
                  ),
                  child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: accentSwatch(accent, brightness))),
                ),
              ),
            ),
          ),
      ]),
    ]);
  }
}

/// A miniature of the app in [style]: a card, a line of text and a button,
/// drawn with that style's own theme.
class _StylePreview extends StatelessWidget {
  const _StylePreview({
    super.key,
    required this.style,
    required this.accent,
    required this.brightness,
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final AppStyle style;
  final AppAccent accent;
  final Brightness brightness;
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outer = context.palette;
    final theme = buildTheme(brightness, style: style, accent: accent);
    final palette = theme.extension<Palette>()!;
    final spec = theme.extension<StyleSpec>()!;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: Pressable(
        semanticButton: false,
        pressedScale: 0.96,
        onTap: onTap,
        child: AnimatedContainer(
          duration: AppMotion.fade,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.card + 3),
            border: Border.all(color: selected ? outer.brand : outer.border, width: selected ? 2.5 : 1),
          ),
          padding: const EdgeInsets.all(3),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadii.card),
            // The miniature is drawn by the style itself (its theme, backdrop,
            // card, segmented control and button), so what you see is what you get.
            child: Theme(
              data: theme,
              child: Builder(builder: (context) {
                final (lift, liftColor) = spec.buttonLift(palette);
                final buttonRadius = 8.0;
                return ColoredBox(
                  color: spec.hasBackdrop ? Colors.transparent : palette.background,
                  child: StyleBackdrop(
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Expanded(
                          child: spec.frost(
                            radius: spec.cardRadius * 0.55,
                            child: DecoratedBox(
                              decoration: spec.card(palette, radius: spec.cardRadius * 0.55),
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Container(height: 6, width: 54, decoration: BoxDecoration(color: palette.textPrimary, borderRadius: BorderRadius.circular(3))),
                                  const SizedBox(height: 5),
                                  // A tiny segmented control: track and thumb of the style.
                                  Container(
                                    height: 12,
                                    padding: const EdgeInsets.all(2),
                                    decoration: spec.segmentTrack(palette).copyWith(borderRadius: BorderRadius.circular(6)),
                                    child: Row(children: [
                                      Expanded(child: DecoratedBox(decoration: spec.segmentThumb(palette).copyWith(borderRadius: BorderRadius.circular(4)))),
                                      const Expanded(child: SizedBox()),
                                    ]),
                                  ),
                                  const Spacer(),
                                  Container(
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: palette.brand,
                                      borderRadius: BorderRadius.circular(buttonRadius),
                                      boxShadow: liftColor == null ? null : [BoxShadow(color: liftColor, blurRadius: lift, offset: Offset(0, lift / 3))],
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                            style: AppType.footnote.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
