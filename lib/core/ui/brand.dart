// Logo (spec §6.1): two speech bubbles, A indigo and B tangerine, overlapping
// into a wave. Plus the welcome hero: the A and B circles with Pico between.
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../theming/palette.dart';
import '../theming/tokens.dart';
import 'pico.dart';

/// The MirloTalk logo, [size] pixels high.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32});
  final double size;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ExcludeSemantics(
      child: CustomPaint(size: Size(size * 1.25, size), painter: _LogoPainter(palette.roleA, palette.roleB, palette.onRole)),
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.colorA, this.colorB, this.ink);
  final Color colorA, colorB, ink;

  /// A speech bubble filling [box], with its tail on the left or the right.
  Path _bubble(Rect box, {required bool tailLeft}) {
    final rounded = RRect.fromRectAndRadius(box, Radius.circular(box.height * 0.3));
    final tail = Path();
    if (tailLeft) {
      tail
        ..moveTo(box.left + box.width * 0.18, box.bottom - 1)
        ..lineTo(box.left + box.width * 0.12, box.bottom + box.height * 0.32)
        ..lineTo(box.left + box.width * 0.42, box.bottom - 1)
        ..close();
    } else {
      tail
        ..moveTo(box.right - box.width * 0.18, box.bottom - 1)
        ..lineTo(box.right - box.width * 0.12, box.bottom + box.height * 0.32)
        ..lineTo(box.right - box.width * 0.42, box.bottom - 1)
        ..close();
    }
    return Path.combine(PathOperation.union, Path()..addRRect(rounded), tail);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final bubbleA = Rect.fromLTWH(0, 0, w * 0.62, h * 0.62);
    final bubbleB = Rect.fromLTWH(w * 0.36, h * 0.22, w * 0.64, h * 0.6);
    canvas.drawPath(_bubble(bubbleA, tailLeft: true), Paint()..color = colorA);
    canvas.drawPath(_bubble(bubbleB, tailLeft: false), Paint()..color = colorB);
    // The wave in B, where the two meet.
    final bars = [0.35, 0.7, 1.0, 0.6];
    final paint = Paint()
      ..color = ink
      ..strokeWidth = w * 0.055
      ..strokeCap = StrokeCap.round;
    final centerY = bubbleB.center.dy;
    for (var i = 0; i < bars.length; i++) {
      final x = bubbleB.left + bubbleB.width * (0.3 + i * 0.14);
      final half = bubbleB.height * 0.32 * bars[i];
      canvas.drawLine(Offset(x, centerY - half), Offset(x, centerY + half), paint);
    }
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.colorA != colorA || old.colorB != colorB;
}

/// Logo + "MirloTalk".
class BrandRow extends StatelessWidget {
  const BrandRow({super.key});
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(children: [
      const AppLogo(size: 30),
      const SizedBox(width: 12),
      Text(context.l10n.appName, style: AppType.title2.copyWith(fontWeight: FontWeight.w700, color: palette.textPrimary)),
    ]);
  }
}

/// A and B circles with Pico in the middle (welcome, login).
class AbHero extends StatelessWidget {
  const AbHero({super.key, this.height = 170, this.mood = PicoMood.wave});
  final double height;
  final PicoMood mood;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final diameter = height * 0.72;
    Widget circle(String letter, Color color) => Container(
          width: diameter,
          height: diameter,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          child: Text(letter, style: AppType.largeTitle.copyWith(fontSize: diameter * 0.36, color: palette.onRole, height: 1)),
        );
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Transform.translate(offset: Offset(-diameter * 0.62, 0), child: circle('A', palette.roleA)),
          Transform.translate(offset: Offset(diameter * 0.62, 0), child: circle('B', palette.roleB)),
          Pico(size: height * 0.92, mood: mood),
        ]),
      ),
    );
  }
}
