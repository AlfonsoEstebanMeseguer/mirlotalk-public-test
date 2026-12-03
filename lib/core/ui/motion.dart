// Springs and gesture physics shared by every screen ("Cristal",
// docs/design/apple-redesign.md §1). Anything the finger touches animates with
// a spring: a spring starts from the value and the velocity on screen right now,
// so it can be grabbed and redirected mid-flight without a jump. Durations and
// curves (`AppMotion`) are kept for changes the user did not cause.
import 'dart:math' as math;

import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../theming/tokens.dart';

/// The app's springs, described the way Apple does: a damping ratio (1 = no
/// overshoot) and a response in seconds (how fast it gets there; not a duration).
abstract final class AppSprings {
  /// A spring with [damping] ratio and [response] seconds, for a unit mass.
  static SpringDescription of({double response = 0.35, double damping = 1}) =>
      SpringDescription.withDampingRatio(mass: 1, stiffness: math.pow(2 * math.pi / response, 2).toDouble(), ratio: damping);

  /// The default: critically damped, graceful, no bounce.
  static final standard = of();

  /// Small things that follow the finger (a pressed button, a segment).
  static final snappy = of(response: 0.22);

  /// The finger landing on a control: near-instant.
  static final press = of(response: 0.12);

  /// Only after a gesture that carried momentum (a flick, a drag release):
  /// a little overshoot reads as physical there and wrong anywhere else.
  static final momentum = of(response: 0.3, damping: 0.8);
}

/// Whether the user asked for reduced motion (iOS "Reduce Motion", Android
/// "Remove animations"). With it, springs and slides become short cross-fades
/// or direct changes.
bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Where a flick of [velocity] (px/s) comes to rest, as scroll deceleration
/// would carry it (Apple's projection from *Designing Fluid Interfaces*).
double projectMomentum(double velocity, {double decelerationRate = 0.998}) =>
    velocity / 1000 * decelerationRate / (1 - decelerationRate);

/// How far an element follows a finger that is [overshoot] px past a boundary
/// of size [dimension]: less and less the further it goes, never a hard stop.
double rubberband(double overshoot, double dimension, {double constant = 0.55}) {
  if (dimension <= 0) return 0;
  return overshoot.sign * (overshoot.abs() * dimension * constant) / (dimension + constant * overshoot.abs());
}

/// Animates [value] with a spring whenever it changes, starting from the value
/// and velocity currently on screen (interruptible, no jumps). [builder]
/// receives the animated value. Under reduced motion it jumps to the target.
class SpringValue extends StatefulWidget {
  const SpringValue({super.key, required this.value, required this.builder, this.spring, this.child});
  final double value;
  final ValueWidgetBuilder<double> builder;

  /// Defaults to [AppSprings.standard].
  final SpringDescription? spring;
  final Widget? child;

  @override
  State<SpringValue> createState() => _SpringValueState();
}

class _SpringValueState extends State<SpringValue> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(vsync: this, value: widget.value);

  @override
  void didUpdateWidget(SpringValue old) {
    super.didUpdateWidget(old);
    if (widget.value == old.value) return;
    if (reduceMotion(context)) {
      _controller.value = widget.value;
    } else {
      _controller.animateWith(SpringSimulation(widget.spring ?? AppSprings.standard, _controller.value, widget.value, _controller.velocity));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _controller, child: widget.child, builder: (context, child) => widget.builder(context, _controller.value, child));
}

/// Instant press feedback (docs §1 "Response"): the child shrinks a little and
/// dims the moment the finger lands, springs back when it lifts, and [onTap]
/// fires on release (dragging away cancels, as on iOS). Under reduced motion
/// only the dimming remains. It owns the button semantics: [semanticLabel]
/// replaces the child's own, [selected] marks a chosen tab or option.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressedScale = 0.97,
    this.releaseSpring,
    this.semanticButton = true,
    this.semanticLabel,
    this.selected,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double pressedScale;

  /// How it comes back when the finger lifts; [AppSprings.standard] by default.
  final SpringDescription? releaseSpring;

  /// Marks the child as a button for screen readers (off when an ancestor
  /// already describes it).
  final bool semanticButton;

  /// Read instead of the child's own semantics.
  final String? semanticLabel;
  final bool? selected;

  @override
  State<Pressable> createState() => _PressableState();
}

/// Opacity of a pressed control: 1 at rest, 0.82 fully pressed (clamped, so a
/// spring overshoot never leaves 0..1).
class _PressDim extends Animatable<double> {
  const _PressDim();
  @override
  double transform(double t) => (1 - 0.18 * t).clamp(0.0, 1.0);
}

class _PressableState extends State<Pressable> with SingleTickerProviderStateMixin {
  /// 0 = at rest, 1 = fully pressed.
  late final AnimationController _press = AnimationController.unbounded(vsync: this);
  late final Animation<double> _opacity = _press.drive(const _PressDim());
  late final Animation<double> _scale = _press.drive(Tween(begin: 1, end: widget.pressedScale));

  void _to(double target) {
    if (reduceMotion(context)) {
      _press.value = target;
      return;
    }
    final spring = target > 0 ? AppSprings.press : (widget.releaseSpring ?? AppSprings.standard);
    _press.animateWith(SpringSimulation(spring, _press.value, target, _press.velocity));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    // Transitions, not a rebuilding builder: the layers are kept between frames.
    final faded = FadeTransition(opacity: _opacity, child: widget.child);
    final detector = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _to(1) : null,
      onTapUp: enabled ? (_) => _to(0) : null,
      onTapCancel: enabled ? () => _to(0) : null,
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: reduceMotion(context) ? faded : ScaleTransition(scale: _scale, child: faded),
    );
    if (!widget.semanticButton || (widget.onTap == null && widget.semanticLabel == null)) return detector;
    final own = widget.semanticLabel != null;
    // Excluding the child's semantics also drops the detector's tap action,
    // so this node carries it (or screen readers could focus but not press).
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      selected: widget.selected,
      excludeSemantics: own,
      onTap: own ? widget.onTap : null,
      onLongPress: own ? widget.onLongPress : null,
      child: detector,
    );
  }
}

/// Brings [child] in from [from] (a fraction of its own size) and [fromScale]
/// on a spring the first time it is built, fading in on the way: give it a new
/// key to play it again (a new step of a flow). The direction should match
/// where the user is going. Under reduced motion it simply appears.
class SpringIn extends StatefulWidget {
  const SpringIn({super.key, required this.child, this.from = const Offset(0.25, 0), this.fromScale = 1, this.spring});
  final Widget child;
  final Offset from;
  final double fromScale;

  /// Defaults to [AppSprings.standard].
  final SpringDescription? spring;

  @override
  State<SpringIn> createState() => _SpringInState();
}

class _SpringInState extends State<SpringIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) {
      _controller.value = 1;
    } else {
      _controller.animateWith(SpringSimulation(widget.spring ?? AppSprings.standard, 0, 1, 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          final t = _controller.value;
          if (t >= 1) return child!;
          final rest = 1 - t;
          return FractionalTranslation(
            translation: widget.from * rest,
            child: Transform.scale(
              scale: 1 - (1 - widget.fromScale) * rest,
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
            ),
          );
        },
      );
}

/// An [AnimatedSwitcher] whose children move along one path: with
/// [passThrough] the new child comes in from [from] and the old one leaves the
/// opposite way (flip [forward] to travel back); without it, both use the side
/// of [from] (something that drops in and goes back up). Always fades; under
/// reduced motion it only fades. For changes the user did not drag (a step, a
/// part, a prompt), so it uses a duration rather than a spring.
class DirectionalSwitcher extends StatelessWidget {
  const DirectionalSwitcher({
    super.key,
    required this.child,
    this.forward = true,
    this.from = const Offset(0.25, 0),
    this.passThrough = true,
    this.duration = AppMotion.smooth,
  });

  /// Keyed: a new key is a new page.
  final Widget child;
  final bool forward;
  final Offset from;
  final bool passThrough;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: AppMotion.curve,
      switchOutCurve: AppMotion.curve.flipped,
      transitionBuilder: (current, animation) {
        final incoming = current.key == child.key;
        // What is leaving takes no more taps.
        final fade = IgnorePointer(ignoring: !incoming, child: FadeTransition(opacity: animation, child: current));
        if (still) return fade;
        final side = (forward ? 1.0 : -1.0) * (incoming || !passThrough ? 1 : -1);
        return SlideTransition(position: Tween(begin: from * side, end: Offset.zero).animate(animation), child: fade);
      },
      child: child,
    );
  }
}
