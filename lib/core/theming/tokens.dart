// "Cristal" tokens besides colour (docs/design/apple-redesign.md §1, §3): the
// system font for the UI (SF Pro on iOS, Roboto on Android) with tracking and
// leading that change with size, Newsreader for what the examiner says, Caveat
// for the Part 3 sticky notes, and tabular digits for clocks.
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';

/// Font families. The UI uses the platform's system font: SF Pro on Apple
/// platforms (the Text cut below 20 pt and the Display cut from 20 pt, as
/// Apple's optical sizes do) and Roboto elsewhere. Newsreader and Caveat are
/// bundled (pubspec.yaml).
abstract final class AppFonts {
  static bool get _apple => defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;

  /// The system font for text below 20 pt.
  static String get text => _apple ? 'CupertinoSystemText' : 'Roboto';

  /// The system font for text from 20 pt.
  static String get display => _apple ? 'CupertinoSystemDisplay' : 'Roboto';
  static const serif = 'Newsreader';
  static const hand = 'Caveat';
}

/// The type scale. Tracking is size-specific (negative on large text, about
/// zero on body, slightly positive on small text) and leading tightens as the
/// size grows. Colour is applied where the style is used. Computed once: the
/// platform (and so the system font) does not change while the app runs.
abstract final class AppType {
  static final largeTitle = TextStyle(fontFamily: AppFonts.display, fontSize: 34, height: 40 / 34, fontWeight: FontWeight.w700, letterSpacing: -0.7);
  static final title1 = TextStyle(fontFamily: AppFonts.display, fontSize: 28, height: 33 / 28, fontWeight: FontWeight.w700, letterSpacing: -0.5);
  static final title2 = TextStyle(fontFamily: AppFonts.display, fontSize: 22, height: 27 / 22, fontWeight: FontWeight.w600, letterSpacing: -0.3);
  static final headline = TextStyle(fontFamily: AppFonts.text, fontSize: 17, height: 22 / 17, fontWeight: FontWeight.w600, letterSpacing: -0.2);
  static final body = TextStyle(fontFamily: AppFonts.text, fontSize: 16, height: 23 / 16, fontWeight: FontWeight.w400, letterSpacing: -0.1);
  static final subhead = TextStyle(fontFamily: AppFonts.text, fontSize: 14, height: 19 / 14, fontWeight: FontWeight.w400, letterSpacing: -0.1);
  static final footnote = TextStyle(fontFamily: AppFonts.text, fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w400, letterSpacing: 0);
  static final overline = TextStyle(fontFamily: AppFonts.text, fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, letterSpacing: 0.6);
  static const question = TextStyle(fontFamily: AppFonts.serif, fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w500, letterSpacing: -0.1);
  static const questionSmall = TextStyle(fontFamily: AppFonts.serif, fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w500, fontStyle: FontStyle.italic);
  static final timer =
      TextStyle(fontFamily: AppFonts.display, fontSize: 28, height: 32 / 28, fontWeight: FontWeight.w600, letterSpacing: -0.4, fontFeatures: const [FontFeature.tabularFigures()]);
  static final timerXl =
      TextStyle(fontFamily: AppFonts.display, fontSize: 60, height: 64 / 60, fontWeight: FontWeight.w500, letterSpacing: -1.6, fontFeatures: const [FontFeature.tabularFigures()]);
  static const hand = TextStyle(fontFamily: AppFonts.hand, fontSize: 18, height: 1.1, fontWeight: FontWeight.w600);
}

/// Corner radii by component.
abstract final class AppRadii {
  static const chip = 8.0;
  static const input = 12.0;
  static const card = 16.0;
  static const sheet = 22.0;
}

/// Spacing that is shared across screens.
abstract final class AppSpace {
  /// Screen side margin.
  static const screen = 16.0;
}

/// Durations for changes that are NOT driven by the finger (data arriving, a
/// part ending). Anything the user touches animates with a spring instead
/// (`AppSprings` in core/ui/motion.dart). [fade] is the reduced-motion stand-in.
abstract final class AppMotion {
  static const smooth = Duration(milliseconds: 280);
  static const part = Duration(milliseconds: 450);
  static const fade = Duration(milliseconds: 150);
  static const curve = Curves.easeOutCubic;
}
