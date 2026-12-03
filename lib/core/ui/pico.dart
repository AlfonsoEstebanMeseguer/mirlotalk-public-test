// Pico, the clay parrot (spec §9): indigo plumage with a tangerine tail, the two
// candidate colours. Drawn in code (the user chose vector over Rive); the moods
// stand in for the Rive state machine: idle, wave, search, listen, celebrate,
// sleep. Lives outside the exam only (welcome, search, lobby, end, empty states).
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/exam/models.dart' show Level;
import 'motion.dart';

/// What Pico is doing; each mood has its own pose and loop.
enum PicoMood { idle, wave, search, listen, celebrate, sleep }

/// Pico, the mascot, animated in the given [mood], optionally dressed for a [level].
class Pico extends StatefulWidget {
  const Pico({super.key, this.size = 120, this.mood = PicoMood.idle, this.level, this.cycles});
  final double size;
  final PicoMood mood;

  /// Plays the mood this many times and rests; null = forever.
  final int? cycles;

  /// B1 cap, B2 bow tie, C1 mortarboard.
  final Level? level;

  @override
  State<Pico> createState() => _PicoState();
}

class _PicoState extends State<Pico> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (reduceMotion(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating && (widget.cycles == null || _controller.value == 0)) {
      widget.cycles == null ? _controller.repeat() : _controller.repeat(count: widget.cycles);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, _) => CustomPaint(
              size: Size.square(widget.size),
              painter: PicoPainter(t: _controller.value, mood: widget.mood, level: widget.level),
            ),
          ),
        ),
      );
}

/// Draws Pico at animation time [t] (0..1, looping) in [mood].
class PicoPainter extends CustomPainter {
  PicoPainter({required this.t, required this.mood, this.level});
  final double t;
  final PicoMood mood;
  final Level? level;

  static const _indigo = Color(0xFF7C8CFF);
  static const _indigoDeep = Color(0xFF4E5CD8);
  static const _indigoShade = Color(0xFF3A45B0);
  static const _belly = Color(0xFFDCE0FF);
  static const _tangerine = Color(0xFFFF9B5E);
  static const _tangerineDeep = Color(0xFFE0712F);
  static const _ink = Color(0xFF14161F);

  double get _phase => t * 2 * math.pi;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 100;
    canvas.save();
    canvas.scale(scale);

    // Motion per mood (all loop over the same 3.2 s cycle).
    final bob = switch (mood) {
      PicoMood.celebrate => -math.max(0.0, math.sin(_phase * 2)) * 9,
      PicoMood.sleep => math.sin(_phase) * 0.8,
      _ => math.sin(_phase) * 2,
    };
    final tilt = switch (mood) {
      PicoMood.search => math.sin(_phase) * 0.12,
      PicoMood.listen => 0.1,
      _ => 0.0,
    };

    // Ground shadow (does not move with the body).
    final shadowW = 34 - bob.abs() * 0.8;
    canvas.drawOval(Rect.fromCenter(center: const Offset(50, 93), width: shadowW, height: 6),
        Paint()..color = const Color(0x40000000));

    canvas.translate(0, bob);
    canvas.translate(50, 60);
    canvas.rotate(tilt);
    canvas.translate(-50, -60);

    _tail(canvas);
    _wings(canvas);
    _body(canvas);
    _face(canvas);
    _crest(canvas);
    _accessory(canvas);
    canvas.restore();

    if (mood == PicoMood.sleep) _zzz(canvas, scale);
    if (mood == PicoMood.celebrate) _confetti(canvas, scale);
  }

  /// Draws the two tail feathers, wagging.
  void _tail(Canvas canvas) {
    final light = Paint()..color = _tangerine;
    final deep = Paint()..color = _tangerineDeep;
    final wag = math.sin(_phase * 2) * 2;
    final left = Path()
      ..moveTo(44, 82)
      ..lineTo(36 + wag, 96)
      ..lineTo(48, 90)
      ..close();
    final right = Path()
      ..moveTo(54, 82)
      ..lineTo(64 + wag, 96)
      ..lineTo(51, 91)
      ..close();
    canvas.drawPath(left, deep);
    canvas.drawPath(right, light);
  }

  /// Draws the wings; the left one waves in [PicoMood.wave] and [PicoMood.celebrate].
  void _wings(Canvas canvas) {
    final paint = Paint()..color = _indigoDeep;
    // Left wing: waves in "wave" and "celebrate".
    final lift = switch (mood) {
      PicoMood.wave => (0.5 + 0.5 * math.sin(_phase * 3)) * 0.9,
      PicoMood.celebrate => 0.9 + math.sin(_phase * 4) * 0.2,
      _ => 0.0,
    };
    canvas.save();
    canvas.translate(26, 58);
    canvas.rotate(lift);
    canvas.drawOval(Rect.fromCenter(center: const Offset(-2, 10), width: 14, height: 26), paint);
    canvas.restore();
    final liftR = mood == PicoMood.celebrate ? lift : 0.0;
    canvas.save();
    canvas.translate(74, 58);
    canvas.rotate(-liftR);
    canvas.drawOval(Rect.fromCenter(center: const Offset(2, 10), width: 14, height: 26), paint);
    canvas.restore();
  }

  /// Draws the round body and the belly.
  void _body(Canvas canvas) {
    const body = Rect.fromLTWH(22, 30, 56, 56);
    canvas.drawOval(
      body,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.5),
          radius: 0.95,
          colors: [Color(0xFF9AA6FF), _indigo, _indigoShade],
          stops: [0, 0.55, 1],
        ).createShader(body),
    );
    // Clay highlight.
    canvas.drawOval(const Rect.fromLTWH(32, 35, 18, 8), Paint()..color = const Color(0x55FFFFFF));
    // Belly.
    canvas.drawOval(
      const Rect.fromLTWH(34, 56, 32, 26),
      Paint()
        ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_belly, Color(0xFFC5CBFF)])
            .createShader(const Rect.fromLTWH(34, 56, 32, 26)),
    );
  }

  /// Draws the eyes (blinking, looking around in [PicoMood.search]), the cheeks and the beak.
  void _face(Canvas canvas) {
    // Blink every cycle (eyes closed for a short slice), always closed asleep.
    final blink = mood == PicoMood.sleep || (t > 0.46 && t < 0.5);
    final look = switch (mood) {
      PicoMood.search => math.sin(_phase) * 2.2,
      PicoMood.listen => 1.5,
      _ => 0.0,
    };
    for (final x in [40.0, 60.0]) {
      if (blink) {
        canvas.drawArc(Rect.fromCenter(center: Offset(x, 50), width: 10, height: 6), 0.2, math.pi - 0.4, false,
            Paint()
              ..color = _ink
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round);
      } else {
        canvas.drawCircle(Offset(x, 49), 7, Paint()..color = Colors.white);
        canvas.drawCircle(Offset(x + look, 50), 3.6, Paint()..color = _ink);
        canvas.drawCircle(Offset(x + look + 1.2, 48.6), 1.1, Paint()..color = Colors.white);
      }
    }
    if (mood == PicoMood.celebrate || mood == PicoMood.wave) {
      // Rosy cheeks.
      for (final x in [33.0, 67.0]) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, 58), width: 7, height: 4), Paint()..color = const Color(0x55FF7A9A));
      }
    }
    // Beak: tangerine, pointing down.
    final open = mood == PicoMood.celebrate ? 2.0 : (mood == PicoMood.listen ? 0.0 : 0.0);
    final beak = Path()
      ..moveTo(44, 56)
      ..quadraticBezierTo(50, 53, 56, 56)
      ..quadraticBezierTo(53, 64 + open, 50, 67 + open)
      ..quadraticBezierTo(47, 64 + open, 44, 56)
      ..close();
    canvas.drawPath(beak, Paint()..color = _tangerine);
    canvas.drawPath(
        beak,
        Paint()
          ..color = _tangerineDeep
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  /// Draws the crest on top of the head (hidden under the B1 and C1 hats).
  void _crest(Canvas canvas) {
    if (level == Level.b1 || level == Level.c1) return; // the hat sits there
    final sway = math.sin(_phase * 2) * 1.5;
    final crest = Path()
      ..moveTo(47, 32)
      ..cubicTo(44 + sway, 20, 52 + sway, 14, 56 + sway, 20)
      ..cubicTo(58 + sway, 24, 54 + sway, 26, 52 + sway, 23);
    canvas.drawPath(
        crest,
        Paint()
          ..color = _tangerine
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeCap = StrokeCap.round);
  }

  /// Draws the hat of [level] (none without a level).
  void _accessory(Canvas canvas) {
    switch (level) {
      case Level.b1: // cap
        canvas.drawArc(const Rect.fromLTWH(34, 24, 32, 20), math.pi, math.pi, true, Paint()..color = const Color(0xFF3CC8A4));
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(48, 32, 24, 4), const Radius.circular(2)), Paint()..color = const Color(0xFF2A9A7E));
        canvas.drawCircle(const Offset(50, 24), 2, Paint()..color = const Color(0xFF2A9A7E));
      case Level.b2: // bow tie
        final tie = Paint()..color = const Color(0xFF5BB8FF);
        canvas.drawPath(Path()..moveTo(50, 84)..lineTo(42, 79)..lineTo(42, 89)..close(), tie);
        canvas.drawPath(Path()..moveTo(50, 84)..lineTo(58, 79)..lineTo(58, 89)..close(), tie);
        canvas.drawCircle(const Offset(50, 84), 2.4, Paint()..color = const Color(0xFF2F8FDB));
      case Level.c1: // mortarboard
        final board = Paint()..color = const Color(0xFF2A2140);
        canvas.drawRect(const Rect.fromLTWH(40, 26, 20, 7), board);
        canvas.drawPath(Path()..moveTo(50, 18)..lineTo(68, 25)..lineTo(50, 31)..lineTo(32, 25)..close(), Paint()..color = const Color(0xFF3A2D58));
        canvas.drawLine(const Offset(50, 25), const Offset(64, 30), Paint()..color = const Color(0xFFE07BC0)..strokeWidth = 1.2);
        canvas.drawCircle(const Offset(64, 31), 1.8, Paint()..color = const Color(0xFFE07BC0));
      case null:
        break;
    }
  }

  /// Draws three rising, fading "z" while asleep ([scale] = pixels per unit).
  void _zzz(Canvas canvas, double scale) {
    final letter = TextPainter(textDirection: TextDirection.ltr);
    for (var i = 0; i < 3; i++) {
      final progress = (t + i / 3) % 1.0;
      letter.text = TextSpan(text: 'z', style: TextStyle(fontSize: (8 + progress * 6) * scale, fontWeight: FontWeight.w700, color: Color.fromRGBO(157, 176, 255, 1 - progress)));
      letter.layout();
      letter.paint(canvas, Offset((70 + progress * 14) * scale, (34 - progress * 24) * scale));
    }
  }

  /// Draws falling confetti, the same pattern every cycle ([scale] = pixels per unit).
  void _confetti(Canvas canvas, double scale) {
    const colors = [_indigo, _tangerine, Color(0xFF3DDC97), Color(0xFFFFC24B)];
    final random = math.Random(7);
    for (var i = 0; i < 14; i++) {
      final x0 = random.nextDouble() * 100;
      final speed = 0.6 + random.nextDouble() * 0.6;
      final y = ((t * speed + random.nextDouble()) % 1.0) * 100;
      canvas.save();
      canvas.translate(x0 * scale, y * scale);
      canvas.rotate(t * 6 + i);
      canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: 4 * scale, height: 2 * scale), Paint()..color = colors[i % colors.length]);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(PicoPainter old) => old.t != t || old.mood != mood || old.level != level;
}
