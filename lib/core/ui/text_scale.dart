// Text size (2026-11-29): every screen draws its text a step smaller than the
// type scale (tokens.dart), on top of the size the user picked in the system
// settings. The exam keeps the full size: what the examiner says and the
// questions must stay easy to read at arm's length ([ExamTextScale]).
// Settings › Appearance picks the step (D-096, `AppTextSize`).
import 'package:flutter/widgets.dart';

/// How much smaller the text of every screen but the exam is, by default.
const double uiTextScale = 0.88;

/// [base] (the system's text size) times [factor].
class _ScaledTextScaler extends TextScaler {
  const _ScaledTextScaler(this.base, this.factor);
  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) => base.scale(fontSize) * factor;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => base.textScaleFactor * factor;

  @override
  bool operator ==(Object other) => other is _ScaledTextScaler && other.base == base && other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}

/// Above the routes: multiplies every screen's text by [factor] and
/// remembers the system's size for [ExamTextScale].
class AppTextScale extends StatelessWidget {
  const AppTextScale({super.key, this.factor = uiTextScale, required this.child});
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return _SystemTextScaler(
      scaler: media.textScaler,
      child: MediaQuery(data: media.copyWith(textScaler: _ScaledTextScaler(media.textScaler, factor)), child: child),
    );
  }
}

class _SystemTextScaler extends InheritedWidget {
  const _SystemTextScaler({required this.scaler, required super.child});
  final TextScaler scaler;

  @override
  bool updateShouldNotify(_SystemTextScaler old) => old.scaler != scaler;
}

/// Gives [child] the system's own text size back (the exam screen).
class ExamTextScale extends StatelessWidget {
  const ExamTextScale({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final system = context.dependOnInheritedWidgetOfExactType<_SystemTextScaler>()?.scaler;
    if (system == null) return child; // no AppTextScale above (tests): nothing to undo
    return MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: system), child: child);
  }
}

/// Draws [child]'s text [factor] times smaller than around it (the Agenda's
/// proposals and time slots, D-086: dense lists read better smaller).
class SmallerText extends StatelessWidget {
  const SmallerText({super.key, required this.factor, required this.child});
  final double factor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(data: media.copyWith(textScaler: _ScaledTextScaler(media.textScaler, factor)), child: child);
  }
}
