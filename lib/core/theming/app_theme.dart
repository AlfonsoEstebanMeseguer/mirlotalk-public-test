// "Cristal" theme (docs/design/apple-redesign.md): the system font, filled
// surfaces without borders on a grouped grey background, capsule buttons, no
// ink ripples (a pressed control darkens at once instead), iOS page transitions
// on every platform (a cross-fade under reduced motion), and the colours of the
// theme ease into each other when it changes.
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import '../ui/motion.dart' show reduceMotion;
import 'appearance.dart';
import 'palette.dart';
import 'tokens.dart';

/// Pages enter from the right and leave to the right (the same path), with the
/// edge swipe to go back; under reduced motion they cross-fade instead.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();
  static const _ios = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) {
    // Glassmorphism: every page carries its own gradient under a clear
    // scaffold, so a page sliding in never shows the one below through it.
    if (context.styleSpec.hasBackdrop) child = StyleBackdrop(child: child);
    if (reduceMotion(context)) return FadeTransition(opacity: animation, child: child);
    return _ios.buildTransitions(route, context, animation, secondaryAnimation, child);
  }
}

/// The Material theme for [brightness], built from the [Palette] and the type
/// tokens. Light and dark share every rule; only the colours differ.
/// [highContrast] uses the palette for "Increase contrast"; [style] and
/// [accent] are the user's appearance choices (D-083).
ThemeData buildTheme(Brightness brightness, {bool highContrast = false, AppStyle style = AppStyle.cristal, AppAccent accent = AppAccent.cobalt}) {
  final palette = resolvePalette(brightness, highContrast: highContrast, style: style, accent: accent);
  final spec = StyleSpec(style, brightness);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: palette.brand,
    onPrimary: palette.onBrand,
    secondary: palette.brandSoft,
    onSecondary: palette.onBrandSoft,
    error: palette.danger,
    onError: palette.onDanger,
    surface: palette.surface,
    onSurface: palette.textPrimary,
    onSurfaceVariant: palette.textSecondary,
    surfaceContainerHighest: palette.surfaceMuted,
    surfaceContainerHigh: palette.surfaceMuted,
    surfaceContainer: palette.surface,
    surfaceContainerLow: palette.surface,
    outline: palette.overlay,
    outlineVariant: palette.border,
  );
  // The platform's system font (SF Pro on iOS, Inter on Android and the web), see AppFonts.
  final base = ThemeData(useMaterial3: true, brightness: brightness, fontFamily: AppFonts.text);
  final text = base.textTheme.apply(bodyColor: palette.textPrimary, displayColor: palette.textPrimary);
  final capsule = spec.buttonShape;
  final input = BorderRadius.circular(spec.controlRadius);
  final label = AppType.headline;
  final (lift, liftColor) = spec.buttonLift(palette);
  final light = brightness == Brightness.light;
  // Fields: pressed in (Neumorphism), frosted (Glass), outlined (Minimal).
  final fieldFill = switch (style) {
    AppStyle.glass => Colors.white.withValues(alpha: light ? 0.5 : 0.1),
    _ => palette.surfaceMuted,
  };
  final fieldEdge = switch (style) {
    AppStyle.glass => BorderSide(color: palette.glassEdge, width: 1.2),
    _ => BorderSide.none,
  };
  return base.copyWith(
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: spec.hasBackdrop ? Colors.transparent : palette.background,
    canvasColor: palette.background,
    extensions: [palette, spec],
    dividerColor: palette.border,
    appBarTheme: AppBarTheme(
      backgroundColor: spec.hasBackdrop ? Colors.transparent : palette.background,
      foregroundColor: palette.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: AppType.headline.copyWith(color: palette.textPrimary),
    ),
    dividerTheme: DividerThemeData(color: palette.border, thickness: 1, space: 1),
    // No ripples: pressed controls darken (overlay) the instant the finger lands.
    splashFactory: NoSplash.splashFactory,
    pageTransitionsTheme: PageTransitionsTheme(builders: {for (final platform in TargetPlatform.values) platform: const AppPageTransitionsBuilder()}),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: capsule,
        textStyle: label,
        backgroundColor: palette.brand,
        foregroundColor: palette.onBrand,
        disabledBackgroundColor: palette.surfaceMuted,
        disabledForegroundColor: palette.textTertiary,
        elevation: lift,
        shadowColor: liftColor,
      ),
    ),
    // "Secondary" buttons are a raised fill, not an outline.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: palette.textPrimary,
        backgroundColor: switch (style) {
          AppStyle.neumorphism => palette.background,
          AppStyle.glass => Colors.white.withValues(alpha: light ? 0.45 : 0.1),
          AppStyle.cristal => palette.surfaceMuted,
        },
        side: switch (style) {
          AppStyle.glass => BorderSide(color: palette.glassEdge, width: 1.2),
          _ => BorderSide.none,
        },
        elevation: style == AppStyle.neumorphism ? 6 : 0,
        shadowColor: style == AppStyle.neumorphism ? palette.shadow : null,
        shape: capsule,
        textStyle: label.copyWith(fontSize: 15),
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: palette.link, textStyle: label.copyWith(fontSize: 16, fontWeight: FontWeight.w500), shape: capsule),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: palette.textPrimary)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fieldFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      hintStyle: AppType.body.copyWith(color: palette.textTertiary),
      labelStyle: AppType.body.copyWith(color: palette.textSecondary),
      floatingLabelStyle: AppType.footnote.copyWith(color: palette.link),
      border: OutlineInputBorder(borderRadius: input, borderSide: fieldEdge),
      enabledBorder: OutlineInputBorder(borderRadius: input, borderSide: fieldEdge),
      focusedBorder: OutlineInputBorder(borderRadius: input, borderSide: BorderSide(color: palette.brand, width: 2)),
      errorBorder: OutlineInputBorder(borderRadius: input, borderSide: BorderSide(color: palette.danger)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: input, borderSide: BorderSide(color: palette.danger, width: 1.5)),
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(spec.cardRadius)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: switch (style) {
        AppStyle.neumorphism => palette.background,
        AppStyle.glass => Colors.white.withValues(alpha: light ? 0.5 : 0.1),
        AppStyle.cristal => palette.surfaceMuted,
      },
      selectedColor: palette.brandSoft,
      disabledColor: palette.surface,
      side: switch (style) {
        AppStyle.glass => BorderSide(color: palette.glassEdge),
        _ => BorderSide.none,
      },
      elevation: style == AppStyle.neumorphism ? 4 : 0,
      pressElevation: 0,
      shadowColor: style == AppStyle.neumorphism ? palette.shadow : null,
      shape: const StadiumBorder(),
      labelStyle: AppType.footnote.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w600),
      secondaryLabelStyle: AppType.footnote.copyWith(color: palette.onBrandSoft, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      showCheckmark: false,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStateProperty.all(BorderSide.none),
        shape: WidgetStateProperty.all(RoundedRectangleBorder(borderRadius: BorderRadius.circular(spec.controlRadius))),
        backgroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? palette.surface : palette.surfaceMuted),
        foregroundColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? palette.textPrimary : palette.textSecondary),
        textStyle: WidgetStateProperty.all(AppType.footnote.copyWith(fontSize: 15, fontWeight: FontWeight.w600)),
        minimumSize: WidgetStateProperty.all(const Size(0, 44)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: palette.link,
      textColor: palette.textPrimary,
      titleTextStyle: AppType.body.copyWith(color: palette.textPrimary),
      subtitleTextStyle: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 11,
      minLeadingWidth: 28,
    ),
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? palette.success : palette.overlay),
      thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.selected) ? Colors.white : palette.textSecondary),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      modalBackgroundColor: palette.surface,
      elevation: style == AppStyle.neumorphism ? 12 : null,
      shadowColor: style == AppStyle.neumorphism ? palette.shadow : null,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: palette.overlay,
      modalBarrierColor: Colors.black.withValues(alpha: brightness == Brightness.dark ? 0.55 : 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet + (style == AppStyle.cristal ? 0 : 8))),
        side: BorderSide.none,
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.sheet + (style == AppStyle.cristal ? 0 : 8)),
        side: BorderSide.none,
      ),
      titleTextStyle: AppType.title2.copyWith(color: palette.textPrimary, fontSize: 20),
      contentTextStyle: AppType.body.copyWith(color: palette.textSecondary),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: palette.overlay,
      contentTextStyle: AppType.footnote.copyWith(color: palette.textPrimary, fontSize: 15, fontWeight: FontWeight.w500),
      actionTextColor: palette.link,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.card)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      elevation: 0,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: palette.surface,
      elevation: 8,
      shadowColor: palette.shadow,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.input)),
      textStyle: AppType.body.copyWith(color: palette.textPrimary),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: palette.link, linearTrackColor: palette.overlay, circularTrackColor: Colors.transparent),
    tabBarTheme: TabBarThemeData(
      labelColor: palette.textPrimary,
      unselectedLabelColor: palette.textSecondary,
      dividerColor: Colors.transparent,
      indicatorColor: palette.link,
    ),
    datePickerTheme: DatePickerThemeData(backgroundColor: palette.surface, surfaceTintColor: Colors.transparent),
    timePickerTheme: TimePickerThemeData(backgroundColor: palette.surface),
  );
}
