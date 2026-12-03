// Colour tokens named by ROLE, never by tone (vault ADR 0031). A feature reads
// `context.palette.<role>`; it never uses Color(0x...) or a tone name directly.
// `onBrand` does not mean "white": it means "on top of the brand fill".
// Contrast ratios are COMPUTED in test/core/palette_contrast_test.dart.
//
// "Cristal" (exploration branch design/apple-redesign, docs/design/apple-redesign.md):
// iOS-like system colours tuned to pass AA, grouped grey background with white
// surfaces, the question card as a thick light surface instead of obsidian, and
// a high-contrast variant of each theme for "Increase contrast".
import 'package:flutter/material.dart';

import '../../domain/exam/models.dart' show Level, Role;

/// The app's colours, named by role (see the file header). Read it with
/// `context.palette`; [light] and [dark] are the two instances.
@immutable
class Palette extends ThemeExtension<Palette> {
  const Palette({
    required this.background,
    required this.surface,
    required this.surfaceMuted,
    required this.overlay,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.brand,
    required this.onBrand,
    required this.brandSoft,
    required this.onBrandSoft,
    required this.link,
    required this.danger,
    required this.onDanger,
    required this.success,
    required this.warn,
    required this.pro,
    required this.roleA,
    required this.roleASoft,
    required this.roleB,
    required this.roleBSoft,
    required this.onRole,
    required this.paper,
    required this.onPaper,
    required this.paperLabel,
    required this.paperEdge,
    required this.glass,
    required this.glassEdge,
    required this.inverse,
    required this.onInverse,
    required this.levelB1,
    required this.levelB2,
    required this.levelC1,
    required this.levelB1Soft,
    required this.levelB2Soft,
    required this.levelC1Soft,
    required this.shadow,
  });

  /// Part 3 sticky notes (hand-drawn diagram) and the ink written on them.
  static const stickyNotes = [Color(0xFFFCE38A), Color(0xFFBDE6FF), Color(0xFFC9F2D8), Color(0xFFFFD3BE), Color(0xFFE3D7FF)];
  static const onSticky = Color(0xFF1C1F27);

  /// bg.base / bg.elevated / bg.raised / bg.overlay.
  final Color background;
  final Color surface;
  final Color surfaceMuted;
  final Color overlay;

  /// Hairline separators only: surfaces are filled, not outlined (§1).
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;

  /// Primary button fill, focus.
  final Color brand;
  final Color onBrand;

  /// Selected tab / segment fill and the text on it.
  final Color brandSoft;
  final Color onBrandSoft;

  /// Links and active icons.
  final Color link;

  /// state.over: time over, leave, delete account.
  final Color danger;
  final Color onDanger;

  /// state.live: mic open, connected, ready.
  final Color success;

  /// state.warn: last 10 s, unstable connection.
  final Color warn;

  /// tier.pro (muted gold): Pro badge, leader crown.
  final Color pro;

  /// Candidate colours: border, voice ring, label (never the only signal).
  /// Each accent brings its own pair (appearance.dart, D-085).
  final Color roleA;
  final Color roleASoft;
  final Color roleB;
  final Color roleBSoft;

  /// Text on a role fill (the "A"/"B" circles).
  final Color onRole;

  /// The question card ("paper", a thick surface) and what is written on it.
  final Color paper;
  final Color onPaper;
  final Color paperLabel;
  final Color paperEdge;

  /// Dock, tab bar and toasts float on this (with a blur behind).
  final Color glass;
  final Color glassEdge;

  /// Light-on-dark emphasis (the dock's big pause, "Continue with Apple").
  final Color inverse;
  final Color onInverse;

  final Color levelB1;
  final Color levelB2;
  final Color levelC1;
  final Color levelB1Soft;
  final Color levelB2Soft;
  final Color levelC1Soft;
  final Color shadow;

  /// The colour of candidate [role]: the accent's pair (D-085; cobalt: A indigo, B orange).
  Color role(Role role) => role == Role.a ? roleA : roleB;
  /// The soft (background) variant of [role].
  Color roleSoft(Role role) => role == Role.a ? roleASoft : roleBSoft;
  /// The colour of [level] (chips, Pico's hat, the level dot).
  Color level(Level level) => switch (level) {
        Level.b1 => levelB1,
        Level.b2 => levelB2,
        Level.c1 => levelC1,
      };
  /// The soft (background) variant of [level].
  Color levelSoft(Level level) => switch (level) {
        Level.b1 => levelB1Soft,
        Level.b2 => levelB2Soft,
        Level.c1 => levelC1Soft,
      };

  static const dark = Palette(
    background: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    surfaceMuted: Color(0xFF2C2C2E),
    overlay: Color(0xFF3A3A3C),
    border: Color(0xFF38383A),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFAEAEB2),
    textTertiary: Color(0xFF8E8E93),
    brand: Color(0xFF0A6CF0),
    onBrand: Color(0xFFFFFFFF),
    brandSoft: Color(0xFF0F2A4A),
    onBrandSoft: Color(0xFF8EC3FF),
    link: Color(0xFF5AA9FF),
    danger: Color(0xFFFF6961),
    onDanger: Color(0xFF2A0606),
    success: Color(0xFF30D158),
    warn: Color(0xFFFFD60A),
    pro: Color(0xFFE2B65C),
    roleA: Color(0xFF8C8AFF),
    roleASoft: Color(0xFF1E1D3A),
    roleB: Color(0xFFFF9F45),
    roleBSoft: Color(0xFF33220F),
    onRole: Color(0xFF000000),
    paper: Color(0xFF2C2C2E),
    onPaper: Color(0xFFF5F5F7),
    paperLabel: Color(0xFFA1A1A6),
    paperEdge: Color(0xFF3A3A3C),
    glass: Color(0xB81C1C1E),
    glassEdge: Color(0x24FFFFFF),
    inverse: Color(0xFFFFFFFF),
    onInverse: Color(0xFF000000),
    levelB1: Color(0xFF3CC8A4),
    levelB2: Color(0xFF5BB8FF),
    levelC1: Color(0xFFE07BC0),
    levelB1Soft: Color(0xFF12302A),
    levelB2Soft: Color(0xFF142A40),
    levelC1Soft: Color(0xFF33203A),
    shadow: Color(0x99000000),
  );

  // Role, state and link colours darkened to pass AA on white.
  static const light = Palette(
    background: Color(0xFFF2F2F7),
    surface: Color(0xFFFFFFFF),
    surfaceMuted: Color(0xFFE9E9EF),
    overlay: Color(0xFFDCDCE2),
    border: Color(0xFFD8D8DE),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xFF53535A),
    textTertiary: Color(0xFF66666D),
    brand: Color(0xFF0062CC),
    onBrand: Color(0xFFFFFFFF),
    brandSoft: Color(0xFFE3EEFF),
    onBrandSoft: Color(0xFF0052AD),
    link: Color(0xFF0062CC),
    danger: Color(0xFFD70015),
    onDanger: Color(0xFFFFFFFF),
    success: Color(0xFF1F7A35),
    warn: Color(0xFF9A5B00),
    pro: Color(0xFF8C6415),
    roleA: Color(0xFF4E4BC9),
    roleASoft: Color(0xFFEBEBFF),
    roleB: Color(0xFFB54A00),
    roleBSoft: Color(0xFFFFEEDF),
    onRole: Color(0xFFFFFFFF),
    paper: Color(0xFFFFFFFF),
    onPaper: Color(0xFF1C1C1E),
    paperLabel: Color(0xFF6C6C70),
    paperEdge: Color(0xFFE5E5EA),
    glass: Color(0xC7F9F9F9),
    glassEdge: Color(0x14000000),
    inverse: Color(0xFF000000),
    onInverse: Color(0xFFFFFFFF),
    levelB1: Color(0xFF0C7259),
    levelB2: Color(0xFF1767AD),
    levelC1: Color(0xFFA43A83),
    levelB1Soft: Color(0xFFDDF4EC),
    levelB2Soft: Color(0xFFDDEDFC),
    levelC1Soft: Color(0xFFF7E2F1),
    shadow: Color(0x1F000000),
  );

  /// "Increase contrast": secondary text closer to primary, visible hairlines
  /// and solid chrome (the glass becomes opaque, see `Glass`).
  static final lightHighContrast = light.copyWith(
    textSecondary: const Color(0xFF2C2C30),
    textTertiary: const Color(0xFF3F3F45),
    border: const Color(0xFF8E8E93),
    brand: const Color(0xFF0050A8),
    link: const Color(0xFF0050A8),
    glass: const Color(0xFFF9F9F9),
    glassEdge: const Color(0xFF8E8E93),
    paperEdge: const Color(0xFF8E8E93),
  );

  /// The dark theme with "Increase contrast" (see [lightHighContrast]).
  static final darkHighContrast = dark.copyWith(
    textSecondary: const Color(0xFFE5E5EA),
    textTertiary: const Color(0xFFC7C7CC),
    border: const Color(0xFF8E8E93),
    brand: const Color(0xFF0058C8),
    link: const Color(0xFF8DC4FF),
    glass: const Color(0xFF1C1C1E),
    glassEdge: const Color(0xFF8E8E93),
    paperEdge: const Color(0xFF8E8E93),
  );

  /// Foreground/background pairs that carry text. The contrast test walks this list.
  List<(String, Color, Color)> get textPairs => [
        ('textPrimary/background', textPrimary, background),
        ('textPrimary/surface', textPrimary, surface),
        ('textSecondary/surface', textSecondary, surface),
        ('textSecondary/background', textSecondary, background),
        ('textSecondary/surfaceMuted', textSecondary, surfaceMuted),
        ('textTertiary/background', textTertiary, background),
        ('onBrand/brand', onBrand, brand),
        ('onBrandSoft/brandSoft', onBrandSoft, brandSoft),
        ('link/surface', link, surface),
        ('danger/surface', danger, surface),
        ('onDanger/danger', onDanger, danger),
        ('success/surface', success, surface),
        ('warn/surface', warn, surface),
        ('pro/surface', pro, surface),
        ('roleA/surface', roleA, surface),
        ('roleB/surface', roleB, surface),
        ('roleA/roleASoft', roleA, roleASoft),
        ('roleB/roleBSoft', roleB, roleBSoft),
        ('onRole/roleA', onRole, roleA),
        ('onRole/roleB', onRole, roleB),
        ('onPaper/paper', onPaper, paper),
        ('paperLabel/paper', paperLabel, paper),
        ('onInverse/inverse', onInverse, inverse),
        ('levelB1/levelB1Soft', levelB1, levelB1Soft),
        ('levelB2/levelB2Soft', levelB2, levelB2Soft),
        ('levelC1/levelC1Soft', levelC1, levelC1Soft),
        for (final n in stickyNotes) ('onSticky/note', onSticky, n),
      ];

  @override
  Palette copyWith({
    Color? background,
    Color? surface,
    Color? surfaceMuted,
    Color? overlay,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? brand,
    Color? onBrand,
    Color? brandSoft,
    Color? onBrandSoft,
    Color? link,
    Color? danger,
    Color? onDanger,
    Color? success,
    Color? warn,
    Color? pro,
    Color? roleA,
    Color? roleASoft,
    Color? roleB,
    Color? roleBSoft,
    Color? onRole,
    Color? paper,
    Color? onPaper,
    Color? paperLabel,
    Color? paperEdge,
    Color? glass,
    Color? glassEdge,
    Color? inverse,
    Color? onInverse,
    Color? levelB1,
    Color? levelB2,
    Color? levelC1,
    Color? levelB1Soft,
    Color? levelB2Soft,
    Color? levelC1Soft,
    Color? shadow,
  }) =>
      Palette(
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceMuted: surfaceMuted ?? this.surfaceMuted,
        overlay: overlay ?? this.overlay,
        border: border ?? this.border,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textTertiary: textTertiary ?? this.textTertiary,
        brand: brand ?? this.brand,
        onBrand: onBrand ?? this.onBrand,
        brandSoft: brandSoft ?? this.brandSoft,
        onBrandSoft: onBrandSoft ?? this.onBrandSoft,
        link: link ?? this.link,
        danger: danger ?? this.danger,
        onDanger: onDanger ?? this.onDanger,
        success: success ?? this.success,
        warn: warn ?? this.warn,
        pro: pro ?? this.pro,
        roleA: roleA ?? this.roleA,
        roleASoft: roleASoft ?? this.roleASoft,
        roleB: roleB ?? this.roleB,
        roleBSoft: roleBSoft ?? this.roleBSoft,
        onRole: onRole ?? this.onRole,
        paper: paper ?? this.paper,
        onPaper: onPaper ?? this.onPaper,
        paperLabel: paperLabel ?? this.paperLabel,
        paperEdge: paperEdge ?? this.paperEdge,
        glass: glass ?? this.glass,
        glassEdge: glassEdge ?? this.glassEdge,
        inverse: inverse ?? this.inverse,
        onInverse: onInverse ?? this.onInverse,
        levelB1: levelB1 ?? this.levelB1,
        levelB2: levelB2 ?? this.levelB2,
        levelC1: levelC1 ?? this.levelC1,
        levelB1Soft: levelB1Soft ?? this.levelB1Soft,
        levelB2Soft: levelB2Soft ?? this.levelB2Soft,
        levelC1Soft: levelC1Soft ?? this.levelC1Soft,
        shadow: shadow ?? this.shadow,
      );

  /// Blends every colour, so a theme change eases instead of flashing.
  @override
  Palette lerp(ThemeExtension<Palette>? other, double t) {
    if (other is! Palette) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Palette(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceMuted: mix(surfaceMuted, other.surfaceMuted),
      overlay: mix(overlay, other.overlay),
      border: mix(border, other.border),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      textTertiary: mix(textTertiary, other.textTertiary),
      brand: mix(brand, other.brand),
      onBrand: mix(onBrand, other.onBrand),
      brandSoft: mix(brandSoft, other.brandSoft),
      onBrandSoft: mix(onBrandSoft, other.onBrandSoft),
      link: mix(link, other.link),
      danger: mix(danger, other.danger),
      onDanger: mix(onDanger, other.onDanger),
      success: mix(success, other.success),
      warn: mix(warn, other.warn),
      pro: mix(pro, other.pro),
      roleA: mix(roleA, other.roleA),
      roleASoft: mix(roleASoft, other.roleASoft),
      roleB: mix(roleB, other.roleB),
      roleBSoft: mix(roleBSoft, other.roleBSoft),
      onRole: mix(onRole, other.onRole),
      paper: mix(paper, other.paper),
      onPaper: mix(onPaper, other.onPaper),
      paperLabel: mix(paperLabel, other.paperLabel),
      paperEdge: mix(paperEdge, other.paperEdge),
      glass: mix(glass, other.glass),
      glassEdge: mix(glassEdge, other.glassEdge),
      inverse: mix(inverse, other.inverse),
      onInverse: mix(onInverse, other.onInverse),
      levelB1: mix(levelB1, other.levelB1),
      levelB2: mix(levelB2, other.levelB2),
      levelC1: mix(levelC1, other.levelC1),
      levelB1Soft: mix(levelB1Soft, other.levelB1Soft),
      levelB2Soft: mix(levelB2Soft, other.levelB2Soft),
      levelC1Soft: mix(levelC1Soft, other.levelC1Soft),
      shadow: mix(shadow, other.shadow),
    );
  }
}

/// `context.palette`: the [Palette] of the current theme.
extension PaletteContext on BuildContext {
  /// The palette registered in the current [Theme]. Never null: [buildTheme]
  /// always adds it.
  Palette get palette => Theme.of(this).extension<Palette>()!;
}
