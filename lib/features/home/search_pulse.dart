// The big round button with soft expanding rings (matchmaking animation, §7).
// One AnimationController, painted on the raster thread: smooth at 60 fps.
// Design 2.0: the accent with a soft gradient and the "two people" icon instead of
// the microphone (the mic suggested "talk now", not "find someone").
// On tap (D-069): the circle squashes and springs back, a shockwave ring and a
// few sparks leave it, and [sound] plays; [tapDelay] lets that be seen before
// [onTap] navigates away. "Cristal": the squash starts the moment the finger
// lands (a real spring, not a keyframed curve) and springs back on release.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/ui_sounds.dart';

/// The big search button (see the file header).
class SearchPulse extends StatefulWidget {
  const SearchPulse({
    super.key,
    required this.label,
    required this.onTap,
    this.size = 200,
    this.icon = AppIcons.search,
    this.child,
    this.circle,
    this.onCircle,
    this.rings,
    this.sound,
    this.tapDelay = Duration.zero,
  });
  final String label;
  final VoidCallback onTap;
  final double size;
  final IconData icon;

  /// Palette roles; null draws an accent circle whose rings are the same
  /// colour (D-085: the aura follows the palette, it is no longer always
  /// orange). [onCircle] is the icon and label colour on [circle].
  final Color? circle;
  final Color? onCircle;
  final Color? rings;

  /// Replaces icon + label inside the circle (the search screen shows the avatar).
  final Widget? child;

  /// Played (with its haptic) the moment the finger lands.
  final UiSound? sound;

  /// How long the burst plays before [onTap]; zero calls it at once.
  final Duration tapDelay;

  @override
  State<SearchPulse> createState() => _SearchPulseState();
}

class _SearchPulseState extends State<SearchPulse> with TickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  late final AnimationController _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    _burst.dispose();
    super.dispose();
  }


  /// Plays the sound and the burst, then runs the button's action.
  Future<void> _tap() async {
    if (_busy) return;
    final sound = widget.sound;
    if (sound != null) ProviderScope.containerOf(context, listen: false).read(uiSoundsProvider).play(sound);
    if (!MediaQuery.of(context).disableAnimations) _burst.forward(from: 0);
    if (widget.tapDelay == Duration.zero) return widget.onTap();
    _busy = true;
    await Future<void>.delayed(widget.tapDelay);
    _busy = false;
    if (mounted) widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final still = reduceMotion(context);
    final diameter = widget.size * 0.8;
    final fill = widget.circle ?? palette.brand;
    final onFill = widget.onCircle ?? palette.onBrand;
    final ringColor = widget.rings ?? fill;
    return SizedBox.square(
      dimension: widget.size * 1.3,
      child: Stack(alignment: Alignment.center, children: [
        if (!still)
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, _) => CustomPaint(size: Size.square(widget.size * 1.3), painter: _Rings(_controller.value, ringColor)),
            ),
          ),
        if (!still)
          IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _burst,
                builder: (_, _) => _burst.isAnimating
                    ? CustomPaint(size: Size.square(widget.size * 1.3), painter: _Burst(_burst.value, diameter / 2, ringColor, fill))
                    : const SizedBox.shrink(),
              ),
            ),
          ),
        Semantics(
          button: true,
          label: widget.label,
          excludeSemantics: true,
          onTap: _tap,
          // Presses in on touch-down; the release springs back with a little
          // overshoot (the press itself is the momentum).
          child: Pressable(
            semanticButton: false,
            pressedScale: 0.9,
            releaseSpring: AppSprings.momentum,
            onTap: _tap,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: fill.withValues(alpha: 0.35), blurRadius: 36, offset: const Offset(0, 14))],
              ),
              child: Material(
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: Ink(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color.lerp(fill, Colors.white, 0.18)!, fill, Color.lerp(fill, Colors.black, 0.18)!],
                    ),
                  ),
                  child: SizedBox.square(
                      dimension: diameter,
                      child: Padding(
                        padding: EdgeInsets.all(widget.size * 0.07),
                        // The label stays on one line ("Matchmaking" was split in
                        // two): it shrinks to the circle instead of wrapping,
                        // whatever the language or the accessibility text size.
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: widget.child ??
                              Column(mainAxisSize: MainAxisSize.min, children: [
                                Icon(widget.icon, color: onFill, size: 34),
                                const SizedBox(height: 4), // icon and label read as one (D-087)
                                Text(widget.label,
                                    maxLines: 1,
                                    softWrap: false,
                                    textAlign: TextAlign.center,
                                    style: AppType.headline.copyWith(color: onFill, fontWeight: FontWeight.w700, height: 1.1)),
                              ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

class _Rings extends CustomPainter {
  _Rings(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final progress = (t + i / 3) % 1.0;
      final radius = size.width * (0.3 + 0.2 * progress);
      canvas.drawCircle(center, radius, Paint()..color = color.withValues(alpha: 0.2 * (1 - progress)));
      canvas.drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = color.withValues(alpha: 0.35 * (1 - progress)));
    }
  }

  @override
  bool shouldRepaint(_Rings old) => old.t != t || old.color != color;
}

/// The tap burst: a shockwave ring leaving the circle and eight sparks.
class _Burst extends CustomPainter {
  _Burst(this.t, this.startRadius, this.ring, this.spark);
  final double t, startRadius;
  final Color ring, spark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final eased = Curves.easeOutCubic.transform(t);
    final fade = 1 - Curves.easeIn.transform(t);
    final maxRadius = size.width / 2;
    final radius = startRadius + (maxRadius - startRadius) * eased;
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 + 6 * fade
          ..color = ring.withValues(alpha: 0.7 * fade));
    final sparkPaint = Paint()..color = Color.lerp(spark, ring, 0.5)!.withValues(alpha: fade);
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + math.pi / 8;
      final distance = startRadius + (maxRadius - startRadius) * 0.9 * eased;
      canvas.drawCircle(center + Offset(math.cos(angle), math.sin(angle)) * distance, 2 + 3 * fade, sparkPaint);
    }
  }

  @override
  bool shouldRepaint(_Burst old) => old.t != t;
}
