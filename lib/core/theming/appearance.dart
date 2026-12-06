// Appearance choices (D-083, D-084): an accent colour and a visual style, both
// picked in Settings and stored on the device. "Cristal" + cobalt is the
// default (the definitive design, docs/design/apple-redesign.md). Since
// D-085 each accent brings its own pair of candidate colours (A and B): they
// still mean "who speaks", so A and B are always far apart (ΔE ≥ 60) and both
// pass AA, but they now match the accent (cobalt keeps indigo and orange).
//
// Since 2026-11-29 the styles are loud on purpose (Alfonso: "brutal, exagerado,
// no cambios sutiles"):
//   - Neumorphism: one colour for everything; surfaces are pushed out of it
//     by a strong light top-left and shade bottom-right; fields and the
//     segmented track are pressed in.
//   - Glassmorphism: a saturated gradient with big glowing orbs behind the
//     whole app; cards, bars and sheets are heavily frosted panes with a
//     bright rim and a glossy highlight.
//   - Minimal: flat. No shadows, no blur, hairline borders, almost square
//     corners, black and white.
// A style changes a few palette roles and how surfaces are drawn ([StyleSpec]).
// Screens never ask which style is on: Tile, PaperCard, Glass, AppSegmented,
// RoundIconButton and the Material theme (buttons, fields, chips) read it.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'palette.dart';
import 'tokens.dart';

/// The visual style of the whole app.
enum AppStyle {
  /// Filled surfaces on a grouped background, glass only for floating chrome.
  cristal,

  /// Soft extruded surfaces of the background colour, lit from the top left.
  neumorphism,

  /// Frosted translucent panes over a colourful, glowing backdrop.
  glass,
}

/// The accent colour: primary buttons, links, selected segments.
// Graphite (grey/black) was removed on 2026-12-05 (Alfonso): a stored
// 'graphite' falls back to cobalt.
enum AppAccent { cobalt, emerald, violet, rose, amber }

/// The accent roles of one accent in one brightness, with its candidate pair.
typedef _Accent = ({
  Color brand,
  Color onBrand,
  Color brandSoft,
  Color onBrandSoft,
  Color link,
  Color roleA,
  Color roleASoft,
  Color roleB,
  Color roleBSoft,
});

/// Accent tones, chosen to pass AA: white on [brand], [link] on the surface,
/// [onBrandSoft] on [brandSoft] (test/core/palette_contrast_test.dart).
const Map<AppAccent, (_Accent light, _Accent dark)> _accents = {
  AppAccent.cobalt: (
    (brand: Color(0xFF0062CC), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFFE3EEFF), onBrandSoft: Color(0xFF0052AD), link: Color(0xFF0062CC), roleA: Color(0xFF4E4BC9), roleASoft: Color(0xFFEBEBFF), roleB: Color(0xFFB54A00), roleBSoft: Color(0xFFFFEEDF)),
    (brand: Color(0xFF0A6CF0), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFF0F2A4A), onBrandSoft: Color(0xFF8EC3FF), link: Color(0xFF5AA9FF), roleA: Color(0xFF8C8AFF), roleASoft: Color(0xFF1E1D3A), roleB: Color(0xFFFF9F45), roleBSoft: Color(0xFF33220F)),
  ),
  AppAccent.emerald: (
    (brand: Color(0xFF0B7552), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFFDDF3EA), onBrandSoft: Color(0xFF075E41), link: Color(0xFF0B7552), roleA: Color(0xFF0B7552), roleASoft: Color(0xFFDDF3EA), roleB: Color(0xFFB42318), roleBSoft: Color(0xFFFDE8E6)),
    (brand: Color(0xFF0B7552), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFF0F2E24), onBrandSoft: Color(0xFF7EE0BA), link: Color(0xFF4FD1A1), roleA: Color(0xFF4FD1A1), roleASoft: Color(0xFF0F2E24), roleB: Color(0xFFFF8A80), roleBSoft: Color(0xFF3A1715)),
  ),
  AppAccent.violet: (
    // Indigo since 2026-12-05 (D-114, Alfonso's navy reference).
    (brand: Color(0xFF4452B8), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFFE6E8FA), onBrandSoft: Color(0xFF2E3A94), link: Color(0xFF3F4DB0), roleA: Color(0xFF4452B8), roleASoft: Color(0xFFE6E8FA), roleB: Color(0xFF9A5700), roleBSoft: Color(0xFFFFF0D9)),
    (brand: Color(0xFF4855C4), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFF1E2550), onBrandSoft: Color(0xFFB7BEFF), link: Color(0xFF9CA6FF), roleA: Color(0xFF9CA6FF), roleASoft: Color(0xFF1E2550), roleB: Color(0xFFFFC266), roleBSoft: Color(0xFF3A2A10)),
  ),
  AppAccent.rose: (
    (brand: Color(0xFFC2185B), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFFFCE4EE), onBrandSoft: Color(0xFF9E1349), link: Color(0xFFC2185B), roleA: Color(0xFFC2185B), roleASoft: Color(0xFFFCE4EE), roleB: Color(0xFF00726A), roleBSoft: Color(0xFFDDF3F1)),
    (brand: Color(0xFFC2185B), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFF3A1426), onBrandSoft: Color(0xFFFFA6C8), link: Color(0xFFFF8FB8), roleA: Color(0xFFFF8FB8), roleASoft: Color(0xFF3A1426), roleB: Color(0xFF4DD0C4), roleBSoft: Color(0xFF0F2E2C)),
  ),
  AppAccent.amber: (
    (brand: Color(0xFFA84B00), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFFFFEBD9), onBrandSoft: Color(0xFF853B00), link: Color(0xFFA84B00), roleA: Color(0xFFA84B00), roleASoft: Color(0xFFFFEBD9), roleB: Color(0xFF1F5FBF), roleBSoft: Color(0xFFE3EEFF)),
    (brand: Color(0xFFA84B00), onBrand: Color(0xFFFFFFFF), brandSoft: Color(0xFF3A2410), onBrandSoft: Color(0xFFFFC48A), link: Color(0xFFFFB066), roleA: Color(0xFFFFB066), roleASoft: Color(0xFF3A2410), roleB: Color(0xFF82B1FF), roleBSoft: Color(0xFF14233D)),
  ),
};

/// The swatch shown for [accent] in Settings.
Color accentSwatch(AppAccent accent, Brightness brightness) {
  final (light, dark) = _accents[accent]!;
  return (brightness == Brightness.light ? light : dark).brand;
}

/// The palette for one brightness, contrast setting, style and accent.
Palette resolvePalette(Brightness brightness, {bool highContrast = false, AppStyle style = AppStyle.cristal, AppAccent accent = AppAccent.cobalt}) {
  final light = brightness == Brightness.light;
  var palette = switch ((light, highContrast)) {
    (true, false) => Palette.light,
    (true, true) => Palette.lightHighContrast,
    (false, false) => Palette.dark,
    (false, true) => Palette.darkHighContrast,
  };
  palette = _styled(palette, style, light);
  final (accentLight, accentDark) = _accents[accent]!;
  final a = light ? accentLight : accentDark;
  // The candidate pair follows the accent (D-085), with or without "Increase contrast".
  palette = palette.copyWith(roleA: a.roleA, roleASoft: a.roleASoft, roleB: a.roleB, roleBSoft: a.roleBSoft);
  // Glassmorphism tints its grounds with the accent (D-087): the whole screen
  // changes colour with the palette, not only the buttons.
  if (style == AppStyle.glass) palette = _glassTint(palette, a.brand, light);
  // "Increase contrast" keeps its stronger link/brand only for the default accent.
  if (highContrast && accent == AppAccent.cobalt) return palette;
  return palette.copyWith(brand: a.brand, onBrand: a.onBrand, brandSoft: a.brandSoft, onBrandSoft: a.onBrandSoft, link: a.link);
}

/// The glass grounds mixed with [accent].
Palette _glassTint(Palette palette, Color accent, bool light) {
  Color mix(int base, double share) => Color.lerp(Color(base), accent, share)!;
  return light
      ? palette.copyWith(background: mix(0xFFFFFFFF, 0.16), surfaceMuted: mix(0xFFFFFFFF, 0.08), overlay: mix(0xFFFFFFFF, 0.2))
      : palette.copyWith(
          background: mix(0xFF07070F, 0.2),
          surface: mix(0xFF14141E, 0.16),
          surfaceMuted: mix(0xFF1C1C28, 0.18),
          overlay: mix(0xFF2A2A38, 0.22),
          paper: mix(0xFF181822, 0.16),
        );
}

// Neumorphism: everything is this one colour.
const _neuLight = Color(0xFFECF0F5);
const _neuDark = Color(0xFF262A33);

/// The roles [style] changes in [palette].
Palette _styled(Palette palette, AppStyle style, bool light) => switch (style) {
      // The Mirlo look everywhere (D-113/D-114): navy page and cards in
      // dark, an indigo-tinted grey page and white cards in light.
      AppStyle.cristal => light
          ? palette.copyWith(
              background: const Color(0xFFF2F3F9),
              surfaceMuted: const Color(0xFFE9EBF5),
              overlay: const Color(0xFFDCDFEE),
              border: const Color(0xFFE1E4F0),
              paperEdge: const Color(0xFFE1E4F0),
            )
          : palette.copyWith(
              background: const Color(0xFF10131D),
              surface: const Color(0xFF181C29),
              surfaceMuted: const Color(0xFF23283A),
              overlay: const Color(0xFF2F3550),
              border: const Color(0xFF2A2F42),
              textSecondary: const Color(0xFFAEB3C9),
              textTertiary: const Color(0xFF8F95AD),
              paper: const Color(0xFF23283A),
              paperEdge: const Color(0xFF2F3550),
              paperLabel: const Color(0xFFA6ABC2),
              glass: const Color(0xB8181C29),
            ),
      AppStyle.neumorphism => light
          ? palette.copyWith(
              background: _neuLight,
              surface: _neuLight,
              surfaceMuted: const Color(0xFFDEE4EC),
              overlay: const Color(0xFFC8D0DC),
              border: const Color(0x00000000),
              textSecondary: const Color(0xFF4A4C55),
              textTertiary: const Color(0xFF52545C),
              paper: _neuLight,
              paperEdge: const Color(0x00000000),
              paperLabel: const Color(0xFF52545C),
              // State colours a shade deeper: the grey page is darker than white.
              danger: const Color(0xFFBA0012),
              success: const Color(0xFF196A2D),
              warn: const Color(0xFF834D00),
              pro: const Color(0xFF775510),
              glass: _neuLight,
              glassEdge: const Color(0x00000000),
              shadow: const Color(0xFFA6B4C8),
            )
          : palette.copyWith(
              background: _neuDark,
              surface: _neuDark,
              surfaceMuted: const Color(0xFF1F222A),
              overlay: const Color(0xFF353A46),
              border: const Color(0x00000000),
              textTertiary: const Color(0xFF9C9CA3),
              paper: _neuDark,
              paperEdge: const Color(0x00000000),
              glass: _neuDark,
              glassEdge: const Color(0x00000000),
              shadow: const Color(0xFF13151A),
            ),
      AppStyle.glass => light
          ? palette.copyWith(
              background: const Color(0xFFE6E0FF),
              surface: const Color(0xFFFFFFFF),
              surfaceMuted: const Color(0xFFF2EEFF),
              overlay: const Color(0xFFE2DBFA),
              border: const Color(0x66FFFFFF),
              textSecondary: const Color(0xFF45434F),
              textTertiary: const Color(0xFF4F4D59),
              paper: const Color(0xFFFFFFFF),
              paperLabel: const Color(0xFF5A5866),
              glass: const Color(0x73FFFFFF),
              glassEdge: const Color(0xCCFFFFFF),
              shadow: const Color(0x33402A8C),
            )
          : palette.copyWith(
              background: const Color(0xFF0D0A24),
              surface: const Color(0xFF1B1838),
              surfaceMuted: const Color(0xFF262246),
              overlay: const Color(0xFF353060),
              border: const Color(0x33FFFFFF),
              paper: const Color(0xFF1F1B40),
              glass: const Color(0x40FFFFFF),
              glassEdge: const Color(0x59FFFFFF),
              shadow: const Color(0x80000000),
            ),
    };

/// How the current style draws surfaces. Read it with `context.styleSpec`.
@immutable
class StyleSpec extends ThemeExtension<StyleSpec> {
  const StyleSpec(this.style, this.brightness);

  /// The style it describes.
  final AppStyle style;

  /// Light or dark (neumorphic light and shade depend on it).
  final Brightness brightness;

  bool get _light => brightness == Brightness.light;

  /// Card corner radius.
  double get cardRadius => switch (style) {
        AppStyle.neumorphism => 26,
        AppStyle.glass => 28,
        AppStyle.cristal => AppRadii.card,
      };

  /// Corner radius of fields, segmented controls and small panels.
  double get controlRadius => switch (style) {
        AppStyle.neumorphism => 18,
        AppStyle.glass => 20,
        AppStyle.cristal => AppRadii.input,
      };

  /// Buttons: capsules in every style.
  OutlinedBorder get buttonShape => const StadiumBorder();

  /// A floating chrome radius ([radius] asked by the widget) in this style.
  double chromeRadius(double radius) => radius;

  /// Whether cards are frosted glass over the page (glassmorphism).
  bool get frostedCards => style == AppStyle.glass;

  /// Whether the page is drawn over [StyleBackdrop] (glassmorphism) rather
  /// than a flat colour.
  bool get hasBackdrop => style == AppStyle.glass;

  /// The glass page background: a gradient made of the accent and its
  /// candidate pair (D-087), so every palette has its own backdrop.
  Gradient pageGradient(Palette palette) {
    Color mix(Color base, Color tone, double share) => Color.lerp(base, tone, share)!;
    final between = Color.lerp(palette.brand, palette.roleB, 0.5)!;
    return _light
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              mix(Colors.white, palette.brand, 0.42),
              mix(Colors.white, palette.roleB, 0.36),
              mix(Colors.white, palette.roleA, 0.3),
              mix(Colors.white, between, 0.28),
            ],
            stops: const [0, 0.38, 0.7, 1],
          )
        : LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              mix(const Color(0xFF06060E), palette.brand, 0.42),
              mix(const Color(0xFF06060E), palette.roleB, 0.3),
              mix(const Color(0xFF06060E), palette.roleA, 0.3),
              const Color(0xFF06060C),
            ],
            stops: const [0, 0.4, 0.75, 1],
          );
  }

  /// The glowing orbs drawn over [pageGradient] (glassmorphism), as
  /// (alignment, diameter as a share of the screen width, colour): the accent
  /// and its candidate pair.
  List<(Alignment, double, Color)> orbs(Palette palette) => style != AppStyle.glass
      ? const []
      : [
          (const Alignment(-1.1, -0.85), 1.05, palette.brand.withValues(alpha: _light ? 0.55 : 0.75)),
          (const Alignment(1.2, -0.25), 0.85, palette.roleB.withValues(alpha: _light ? 0.5 : 0.6)),
          (const Alignment(-0.9, 0.55), 0.8, palette.roleA.withValues(alpha: _light ? 0.45 : 0.55)),
          (const Alignment(1.0, 1.05), 0.95, Color.lerp(palette.brand, palette.roleB, 0.5)!.withValues(alpha: _light ? 0.45 : 0.6)),
        ];

  /// The neumorphic pair of shadows: light from the top left, shade below right.
  /// [pressed] gives the sunken variant (a thin rim, as if pressed in).
  List<BoxShadow> _neumorphic(Palette palette, {double depth = 1, bool pressed = false}) {
    final highlight = _light ? const Color(0xFFFFFFFF) : const Color(0xFF353B47);
    final shade = palette.shadow;
    if (pressed) {
      return [
        BoxShadow(color: shade.withValues(alpha: _light ? 0.9 : 1), offset: const Offset(2, 2), blurRadius: 3),
        BoxShadow(color: highlight.withValues(alpha: _light ? 1 : 0.7), offset: const Offset(-2, -2), blurRadius: 3),
      ];
    }
    final d = 8.0 * depth;
    return [
      BoxShadow(color: highlight.withValues(alpha: _light ? 1 : 0.55), offset: Offset(-d, -d), blurRadius: d * 2.2),
      BoxShadow(color: shade.withValues(alpha: _light ? 0.95 : 1), offset: Offset(d, d), blurRadius: d * 2.2),
    ];
  }

  /// The glossy highlight of a glass pane: bright at the top left, gone by the middle.
  Gradient get _gloss => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Colors.white.withValues(alpha: _light ? 0.55 : 0.16), Colors.white.withValues(alpha: _light ? 0.18 : 0.04), Colors.white.withValues(alpha: 0)],
        stops: const [0, 0.45, 1],
      );

  /// The decoration of a card filled with [color].
  BoxDecoration card(Palette palette, {Color? color, Color? border, double? radius}) {
    final corners = BorderRadius.circular(radius ?? cardRadius);
    final fill = color ?? palette.surface;
    return switch (style) {
      AppStyle.cristal => BoxDecoration(color: fill, borderRadius: corners, border: border == null ? null : Border.all(color: border, width: 2)),
      AppStyle.neumorphism => BoxDecoration(
          color: color ?? palette.background,
          borderRadius: corners,
          border: border == null ? null : Border.all(color: border, width: 2),
          boxShadow: _neumorphic(palette),
        ),
      AppStyle.glass => BoxDecoration(
          color: color == null ? palette.glass : color.withValues(alpha: _light ? 0.55 : 0.35),
          gradient: color == null ? _gloss : null,
          borderRadius: corners,
          border: Border.all(color: border ?? palette.glassEdge, width: border == null ? 1.5 : 2),
          boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 32, offset: const Offset(0, 14))],
        ),
    };
  }

  /// The decoration of the question card (the thickest surface on screen).
  BoxDecoration paper(Palette palette) {
    final corners = BorderRadius.circular(cardRadius);
    return switch (style) {
      AppStyle.cristal => BoxDecoration(
          color: palette.paper,
          borderRadius: corners,
          border: Border.all(color: palette.paperEdge, width: 0.5),
          boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 28, offset: const Offset(0, 10))],
        ),
      AppStyle.neumorphism => BoxDecoration(color: palette.paper, borderRadius: corners, boxShadow: _neumorphic(palette, depth: 1.4)),
      AppStyle.glass => BoxDecoration(
          color: palette.paper.withValues(alpha: _light ? 0.78 : 0.7),
          gradient: _gloss,
          borderRadius: corners,
          border: Border.all(color: palette.glassEdge, width: 1.5),
          boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 40, offset: const Offset(0, 18))],
        ),
    };
  }

  /// The decoration of floating chrome (tab bar, dock, scroll-edge bar) in
  /// every style but Cristal, which keeps its own vibrant blur (kit's Glass).
  BoxDecoration chrome(Palette palette, double radius, {bool shadow = true}) {
    final corners = BorderRadius.circular(chromeRadius(radius));
    return switch (style) {
      AppStyle.neumorphism => BoxDecoration(color: palette.background, borderRadius: corners, boxShadow: shadow ? _neumorphic(palette, depth: 0.9) : null),
      AppStyle.glass => BoxDecoration(
          color: palette.glass,
          gradient: _gloss,
          borderRadius: corners,
          border: Border.all(color: palette.glassEdge, width: 1.5),
          boxShadow: shadow ? [BoxShadow(color: palette.shadow, blurRadius: 30, offset: const Offset(0, 10))] : null,
        ),
      AppStyle.cristal => BoxDecoration(color: palette.glass, borderRadius: corners),
    };
  }

  /// The segmented control's track.
  BoxDecoration segmentTrack(Palette palette) {
    final corners = BorderRadius.circular(controlRadius);
    return switch (style) {
      AppStyle.neumorphism => BoxDecoration(color: palette.surfaceMuted, borderRadius: corners, boxShadow: _neumorphic(palette, pressed: true)),
      AppStyle.glass => BoxDecoration(color: Colors.white.withValues(alpha: _light ? 0.32 : 0.08), borderRadius: corners, border: Border.all(color: palette.glassEdge, width: 1.2)),
      AppStyle.cristal => BoxDecoration(color: palette.surfaceMuted, borderRadius: BorderRadius.circular(AppRadii.input - 2)),
    };
  }

  /// The segmented control's thumb (the selected segment).
  BoxDecoration segmentThumb(Palette palette) {
    final dark = !_light;
    return switch (style) {
      AppStyle.neumorphism => BoxDecoration(color: palette.background, borderRadius: BorderRadius.circular(controlRadius - 3), boxShadow: _neumorphic(palette, depth: 0.45)),
      AppStyle.glass => BoxDecoration(
          color: Colors.white.withValues(alpha: _light ? 0.85 : 0.22),
          borderRadius: BorderRadius.circular(controlRadius - 3),
          border: Border.all(color: Colors.white.withValues(alpha: _light ? 1 : 0.5)),
          boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 14, offset: const Offset(0, 4))],
        ),
      AppStyle.cristal => BoxDecoration(
          color: dark ? palette.overlay : palette.surface,
          borderRadius: BorderRadius.circular(AppRadii.input - 4),
          boxShadow: dark ? null : [BoxShadow(color: palette.shadow, blurRadius: 6, offset: const Offset(0, 2))],
        ),
    };
  }

  /// The selected segment's text colour (Minimal inverts it).
  Color segmentSelectedText(Palette palette) => palette.textPrimary;

  /// The decoration of a round icon button on [color]. A coloured button (send,
  /// call) keeps its colour in every style; a plain one takes the style's look.
  BoxDecoration roundButton(Palette palette, Color color) {
    final plain = color == palette.surfaceMuted;
    return switch (style) {
        AppStyle.neumorphism => BoxDecoration(color: plain ? palette.background : color, shape: BoxShape.circle, boxShadow: _neumorphic(palette, depth: 0.6)),
        AppStyle.glass => BoxDecoration(
            color: plain ? Colors.white.withValues(alpha: _light ? 0.5 : 0.14) : color.withValues(alpha: 0.9),
            gradient: _gloss,
            shape: BoxShape.circle,
            border: Border.all(color: palette.glassEdge, width: 1.5),
            boxShadow: [BoxShadow(color: palette.shadow, blurRadius: 16, offset: const Offset(0, 6))],
          ),
        AppStyle.cristal => BoxDecoration(color: color, shape: BoxShape.circle),
      };
  }

  /// Elevation and shadow colour of filled buttons: Neumorphism lifts them off
  /// the page, Glass makes them glow in their own colour, the rest are flat.
  (double, Color?) buttonLift(Palette palette) => switch (style) {
        AppStyle.neumorphism => (8, palette.shadow),
        AppStyle.glass => (10, palette.brand.withValues(alpha: 0.7)),
        _ => (0, null),
      };

  /// The accent-coloured hero at the top of a home screen (the Agenda): the
  /// accent deepened towards the bottom right; a tinted pane in Glass; flat in
  /// Minimal.
  BoxDecoration hero(Palette palette) {
    final deep = Color.lerp(palette.brand, Colors.black, 0.38)!;
    final lit = Color.lerp(palette.brand, Colors.white, 0.08)!;
    final corners = BorderRadius.vertical(bottom: Radius.circular(heroRadius));
    return switch (style) {
      AppStyle.glass => BoxDecoration(
          borderRadius: corners,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [lit.withValues(alpha: 0.8), palette.brand.withValues(alpha: 0.82), deep.withValues(alpha: 0.88)]),
          border: Border(bottom: BorderSide(color: palette.glassEdge, width: 1.5)),
        ),
      AppStyle.neumorphism => BoxDecoration(
          borderRadius: corners,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [lit, palette.brand, deep], stops: const [0, 0.45, 1]),
          boxShadow: _neumorphic(palette),
        ),
      AppStyle.cristal => BoxDecoration(
          borderRadius: corners,
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [lit, palette.brand, deep], stops: const [0, 0.45, 1]),
        ),
    };
  }

  /// The hero's bottom corner radius.
  double get heroRadius => 36;

  /// Whether the hero carries its soft light blobs (not in Minimal).
  bool get heroBlobs => true;

  /// How strongly glass panes blur what is behind them.
  double get frostSigma => 26;

  /// Wraps a [card] so glassmorphism blurs what is behind it.
  Widget frost({required Widget child, required double radius}) {
    if (!frostedCards) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(filter: ui.ImageFilter.blur(sigmaX: frostSigma, sigmaY: frostSigma), child: child),
    );
  }

  @override
  StyleSpec copyWith({AppStyle? style, Brightness? brightness}) => StyleSpec(style ?? this.style, brightness ?? this.brightness);

  @override
  StyleSpec lerp(ThemeExtension<StyleSpec>? other, double t) => other is StyleSpec && t >= 0.5 ? other : this;
}

/// `context.styleSpec`: how the current style draws surfaces (Cristal when a
/// theme was built without one, as some tests do).
extension StyleSpecContext on BuildContext {
  StyleSpec get styleSpec => Theme.of(this).extension<StyleSpec>() ?? StyleSpec(AppStyle.cristal, Theme.of(this).brightness);
}

/// The page background of the current style under [child]: glassmorphism's
/// gradient with its glowing orbs; nothing for the other styles.
class StyleBackdrop extends StatelessWidget {
  const StyleBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final spec = context.styleSpec;
    if (!spec.hasBackdrop) return child;
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(gradient: spec.pageGradient(palette)),
      child: Stack(fit: StackFit.passthrough, children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: LayoutBuilder(builder: (context, box) {
                return Stack(children: [
                  for (final (align, share, color) in spec.orbs(palette))
                    Align(
                      alignment: align,
                      child: Container(
                        width: box.maxWidth * share,
                        height: box.maxWidth * share,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [color, color.withValues(alpha: color.a * 0.45), color.withValues(alpha: 0)], stops: const [0, 0.5, 1]),
                        ),
                      ),
                    ),
                ]);
              }),
            ),
          ),
        ),
        child,
      ]),
    );
  }
}
