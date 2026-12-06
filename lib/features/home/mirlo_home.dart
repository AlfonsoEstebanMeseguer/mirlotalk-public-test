// The Mirlo home after Alfonso's reference "Interfaz MirloTalk con mascota y
// progreso" (2026-12-05, D-111/D-112): its own dark look whatever the theme,
// in the hue of the chosen accent (the reference is the violet one), darker
// than the reference for contrast; Figtree; Pico big and waving; the level
// pill in the hero; the two rendered blobs; the next exam and my progress.
// Sizes are measured on the reference (852 px wide = 393 pt).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/preferences.dart' show themeModeProvider;
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../data/auth/auth_repository.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/streak.dart';
import '../../domain/exam/models.dart';
import '../agenda/agenda_screen.dart' show AgendaSummary, countdownText;
import '../profile/avatar/user_avatar.dart';
import '../profile/streak_line.dart' show streakProvider;

/// The colours of the Mirlo look for one accent.
class MirloPalette {
  const MirloPalette({
    required this.bgTop,
    required this.bg,
    required this.bgBlob,
    required this.heroLight,
    required this.heroMid,
    required this.heroDark,
    required this.accent,
    required this.accentSoft,
    required this.talk,
    required this.spark,
    required this.card,
    required this.cardBorder,
    required this.tile,
    required this.pill,
    required this.pillBadge,
    required this.muted,
    required this.tabBar,
    required this.tabBorder,
    required this.tabActive,
    required this.tabIcon,
    required this.ringTrack,
    required this.ringFrom,
    required this.ringTo,
    required this.bars,
    required this.blobA,
    required this.blobB,
    required this.sparkA,
    required this.sparkB,
    required this.ink,
    required this.text,
  });

  final Color bgTop, bg, bgBlob, heroLight, heroMid, heroDark;
  final Color accent, accentSoft, talk, spark;
  final Color card, cardBorder, tile, pill, pillBadge, muted;
  final Color tabBar, tabBorder, tabActive, tabIcon;
  final Color ringTrack, ringFrom, ringTo;
  final List<Color> bars;

  /// The selected action's fill (A) and the unselected one's outline and
  /// content (B), after the 2026-12-05 navy reference.
  final List<Color> blobA, blobB;
  final Color sparkA, sparkB, ink;

  /// Text on the page and the cards.
  final Color text;

  /// Navy and indigo, after Alfonso's 2026-12-05 reference.
  static const dark = MirloPalette(
    bgTop: Color(0xFF10131D),
    bg: Color(0xFF10131D),
    bgBlob: Color(0xFF161A28),
    heroLight: Color(0xFF34416A),
    heroMid: Color(0xFF232D4C),
    heroDark: Color(0xFF161C30),
    accent: Color(0xFF8C93F0),
    accentSoft: Color(0xFFA3A9F5),
    talk: Color(0xFF9A98F2),
    spark: Color(0xFF8C93F0),
    card: Color(0xFF181C29),
    cardBorder: Color(0xFF2A2F42),
    tile: Color(0xFF262B45),
    pill: Color(0xFF0E1220),
    pillBadge: Color(0xFF262B45),
    muted: Color(0xFF9AA0C8),
    tabBar: Color(0xFF151926),
    tabBorder: Color(0xFF262B3C),
    tabActive: Color(0xFF8C93F0),
    tabIcon: Color(0xFF8A90A8),
    ringTrack: Color(0xFF262B3E),
    ringFrom: Color(0xFF5C68E0),
    ringTo: Color(0xFF9CA6FF),
    bars: [Color(0xFF3A4170), Color(0xFF333A60), Color(0xFF2E3454)],
    blobA: [Color(0xFF4452B8), Color(0xFF3B48A8)],
    blobB: [Color(0xFFA3AAF5), Color(0xFFA3AAF5)],
    sparkA: Color(0xFFFFFFFF),
    sparkB: Color(0xFFA3AAF5),
    ink: Color(0xFFFFFFFF),
    text: Color(0xFFFFFFFF),
  );

  /// The same look on a light page: indigo hero, white cards.
  static const light = MirloPalette(
    bgTop: Color(0xFFF2F3F9),
    bg: Color(0xFFF2F3F9),
    bgBlob: Color(0xFFE6E9F6),
    heroLight: Color(0xFF6370DA),
    heroMid: Color(0xFF4553BF),
    heroDark: Color(0xFF2F3A94),
    accent: Color(0xFF4452B8),
    accentSoft: Color(0xFF6E7AD6),
    talk: Color(0xFFC9CEFF),
    spark: Color(0xFF4452B8),
    card: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFE1E4F0),
    tile: Color(0xFFE9ECFA),
    pill: Color(0xFF232C73),
    pillBadge: Color(0xFF3A46A8),
    muted: Color(0xFF5E6488),
    tabBar: Color(0xFFFFFFFF),
    tabBorder: Color(0xFFE1E4F0),
    tabActive: Color(0xFF4452B8),
    tabIcon: Color(0xFF7B80A0),
    ringTrack: Color(0xFFE6E9F5),
    ringFrom: Color(0xFF4452B8),
    ringTo: Color(0xFF8C96F0),
    bars: [Color(0xFFB9C0EE), Color(0xFFA3ABE6), Color(0xFF8C96DE)],
    blobA: [Color(0xFF4452B8), Color(0xFF3B48A8)],
    blobB: [Color(0xFF4452B8), Color(0xFF4452B8)],
    sparkA: Color(0xFFFFFFFF),
    sparkB: Color(0xFF4452B8),
    ink: Color(0xFFFFFFFF),
    text: Color(0xFF151A30),
  );


}

/// The Mirlo look of the chosen accent.
final mirloPaletteProvider = Provider<MirloPalette>((ref) {
  final mode = ref.watch(themeModeProvider);
  final dark = mode == ThemeMode.dark || (mode == ThemeMode.system && WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark);
  return dark ? MirloPalette.dark : MirloPalette.light;
});

/// Figtree, the reference's rounded geometric face.
TextStyle mirloText(double size, FontWeight weight, Color color, {double? height}) =>
    TextStyle(fontFamily: 'Figtree', fontSize: size, fontWeight: weight, color: color, height: height, letterSpacing: -0.1);

const _dir = 'assets/images/ui';

/// The page behind everything: the dark tone with a soft blob top right.
class MirloBackground extends ConsumerWidget {
  const MirloBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: const Alignment(0, -0.2), colors: [p.bgTop, p.bg]),
      ),
      child: Stack(children: [
        Positioned(
          right: -90,
          top: -150,
          child: Container(width: 330, height: 330, decoration: BoxDecoration(color: p.bgBlob, shape: BoxShape.circle)),
        ),
        child,
      ]),
    );
  }
}

/// The hero: wordmark, bell, avatar, the level pill, Pico waving and the
/// three counters. Mirlo and the Agenda both open with it.
class MirloHero extends ConsumerWidget {
  const MirloHero({super.key, required this.summary});
  final AgendaSummary summary;


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    final l10n = context.l10n;
    final profile = ref.watch(myProfileProvider).value;
    final userId = ref.watch(authUserProvider).value?.id;
    final top = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(12, top + 4, 12, 0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [BoxShadow(color: Color(0x2E000000), blurRadius: 24, spreadRadius: -4, offset: Offset(0, 8))],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _HeroPainter(p))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const SizedBox(width: 2),
                  const Icon(AppIcons.wave, size: 21, color: Colors.white),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        header: true,
                        child: Text.rich(
                          TextSpan(children: [
                            const TextSpan(text: 'Mirlo'),
                            TextSpan(text: 'Talk', style: TextStyle(color: p.talk)),
                          ]),
                          style: mirloText(22, FontWeight.w700, Colors.white),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Pico | notifications | profile (2026-12-05).
                  const SizedBox(width: 46, height: 46, child: PicoWave()),
                  const SizedBox(width: 4),
                  _HeroButton(
                    key: const Key('home-bell'),
                    label: l10n.statPending,
                    onTap: () => context.go('/agenda'),
                    child: Stack(clipBehavior: Clip.none, children: [
                      const Icon(AppIcons.bell, size: 25, color: Colors.white),
                      if (summary.needsMe > 0)
                        Positioned(
                          right: -5,
                          top: -5,
                          child: Container(width: 9, height: 9, decoration: BoxDecoration(color: p.tabActive, shape: BoxShape.circle)),
                        ),
                    ]),
                  ),
                  Container(width: 1, height: 22, margin: const EdgeInsets.only(left: 4, right: 10), color: Colors.white.withValues(alpha: 0.18)),
                  // Flush with the counters' right edge (2026-12-05).
                  Semantics(
                    button: true,
                    label: profile?.username ?? '',
                    child: Pressable(
                      key: const Key('home-avatar'),
                      onTap: () => context.go('/profile'),
                      child: UserAvatar(
                        name: profile?.username ?? '',
                        userId: userId,
                        avatarKey: profile?.avatarKey,
                        size: 36,
                        background: Colors.white.withValues(alpha: 0.16),
                        foreground: Colors.white,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: 14),
                SizedBox(
                  height: 48,
                  child: Row(children: [
                    Expanded(child: _Counter(value: summary.needsMe, label: l10n.statPending, icon: AppIcons.bell)),
                    const SizedBox(width: 6),
                    Expanded(child: _Counter(value: summary.upcoming, label: l10n.statUpcoming, icon: AppIcons.calendarCheck)),
                    const SizedBox(width: 6),
                    Expanded(child: _Counter(value: summary.offers, label: l10n.statOffers, icon: AppIcons.calendarCheck)),
                  ]),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Pico drawn in code (2026-12-05, D-113: no rendered art), waving on
/// appear and again on every tap.
class PicoWave extends StatefulWidget {
  const PicoWave({super.key});
  @override
  State<PicoWave> createState() => _PicoWaveState();
}

class _PicoWaveState extends State<PicoWave> {
  int _waves = 0;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => setState(() => _waves++),
        child: LayoutBuilder(
          builder: (context, box) => Pico(key: ValueKey(_waves), size: box.maxWidth, mood: PicoMood.wave, cycles: 3),
        ),
      );
}

/// The hero's light: lighter top left, a darker swoop from the left edge
/// down to the bottom, the right side deep.
class _HeroPainter extends CustomPainter {
  const _HeroPainter(this.p);
  final MirloPalette p;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.heroLight, p.heroMid, p.heroDark],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..lineTo(w * 0.62, 0)
        ..cubicTo(w * 0.52, h * 0.3, w * 0.32, h * 0.42, 0, h * 0.62)
        ..close(),
      Paint()..color = Colors.white.withValues(alpha: 0.05),
    );
    canvas.drawPath(
      Path()
        ..moveTo(0, h * 0.66)
        ..cubicTo(w * 0.28, h * 0.52, w * 0.4, h * 0.6, w * 0.56, h * 0.42)
        ..cubicTo(w * 0.68, h * 0.28, w * 0.8, h * 0.18, w, h * 0.2)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
  }

  @override
  bool shouldRepaint(_HeroPainter old) => old.p != p;
}

class _HeroButton extends StatelessWidget {
  const _HeroButton({super.key, required this.child, required this.onTap, required this.label});
  final Widget child;
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Pressable(onTap: onTap, child: SizedBox(width: 44, height: 44, child: Center(child: child))),
      );
}

/// A glass counter on the hero.
class _Counter extends StatelessWidget {
  const _Counter({required this.value, required this.label, required this.icon});
  final int value;
  final String label;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 6, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
        ),
        child: Row(children: [
          Icon(icon, size: 19, color: Colors.white.withValues(alpha: 0.92)),
          const SizedBox(width: 9),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('$value', style: mirloText(16, FontWeight.w600, Colors.white, height: 1.1)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(label, maxLines: 1, softWrap: false, style: mirloText(10.5, FontWeight.w500, Colors.white.withValues(alpha: 0.8))),
              ),
            ]),
          ),
        ]),
      );
}

/// The level as a card under the practice tile (2026-12-05): "C1  Avanzado ⌄".
class MirloLevelPill extends ConsumerWidget {
  const MirloLevelPill({super.key, required this.level, required this.label});
  final Level level;
  final String label;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.cardBorder)),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: p.tile, borderRadius: BorderRadius.circular(14)),
          child: Text(level.code, style: mirloText(16, FontWeight.w800, p.accent)),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: mirloText(16, FontWeight.w700, p.text))),
        Icon(AppIcons.caretDown, size: 16, color: p.muted),
      ]),
    );
  }
}

/// Matchmaking or Time slot (2026-12-05 reference): the selected one is
/// filled indigo, the other an outline. The first tap selects, a tap on
/// the selected one acts. Selecting sends ripples out of the shape, like
/// the old search circles.
class ActionBlob extends ConsumerStatefulWidget {
  const ActionBlob({super.key, required this.label, required this.icon, required this.selected, required this.onTap, this.mirror = false, this.iconSize = 46});
  final String label;
  final IconData icon;
  final double iconSize;
  final bool selected;

  /// The second shape leans the other way.
  final bool mirror;
  final VoidCallback onTap;

  @override
  ConsumerState<ActionBlob> createState() => _ActionBlobState();
}

class _ActionBlobState extends ConsumerState<ActionBlob> with TickerProviderStateMixin {
  late final AnimationController _ripple = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));

  /// The second tap: a pop and a filled burst, then the action.
  late final AnimationController _fire = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  Future<void> _tap() async {
    if (!widget.selected || MediaQuery.disableAnimationsOf(context)) return widget.onTap();
    await _fire.forward(from: 0).orCancel.catchError((_) {});
    if (!mounted) return;
    widget.onTap();
    _fire.value = 0;
  }

  @override
  void initState() {
    super.initState();
    if (widget.selected) WidgetsBinding.instance.addPostFrameCallback((_) => _pulse());
  }

  @override
  void didUpdateWidget(ActionBlob old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _pulse();
  }

  /// Two ripples, then rest (no endless loop).
  Future<void> _pulse() async {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    for (var i = 0; i < 2 && mounted; i++) {
      await _ripple.forward(from: 0).orCancel.catchError((_) {});
    }
  }

  @override
  void dispose() {
    _ripple.dispose();
    _fire.dispose();
    super.dispose();
  }

  Widget _shape(String name, Color color) => Transform.flip(
        flipX: widget.mirror,
        child: Image.asset('$_dir/$name.webp', fit: BoxFit.fill, color: color, colorBlendMode: BlendMode.srcIn, excludeFromSemantics: true),
      );

  @override
  Widget build(BuildContext context) {
    final p = ref.watch(mirloPaletteProvider);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      excludeSemantics: true,
      child: Pressable(
        onTap: _tap,
        pressedScale: 0.95,
        child: AnimatedBuilder(
          animation: _fire,
          builder: (context, child) => Transform.scale(scale: 1 + 0.07 * math.sin(math.pi * _fire.value), child: child),
          child: SizedBox(
          height: 124,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: widget.selected ? 1 : 0),
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            builder: (context, v, _) {
              final ink = Color.lerp(p.blobB.first, Colors.white, v)!;
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _ripple,
                    builder: (context, _) => _ripple.isAnimating
                        ? Transform.scale(
                            scale: 1 + 0.16 * Curves.easeOut.transform(_ripple.value),
                            child: Opacity(opacity: (1 - _ripple.value) * 0.7, child: _shape('blob_ring', p.blobA.first)),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
                // The burst of the second tap.
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _fire,
                    builder: (context, _) => _fire.value == 0
                        ? const SizedBox.shrink()
                        : Transform.scale(
                            scale: 1 + 0.4 * Curves.easeOutCubic.transform(_fire.value),
                            child: Opacity(opacity: 0.55 * (1 - _fire.value), child: _shape('blob_fill', p.blobA.first)),
                          ),
                  ),
                ),
                Positioned.fill(child: _shape('blob_fill', Color.lerp(p.card, p.blobA.first, v)!)),
                if (v < 1) Positioned.fill(child: Opacity(opacity: 1 - v, child: _shape('blob_ring', p.blobB.first))),
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(widget.icon, size: widget.iconSize, color: ink),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(widget.label, maxLines: 1, softWrap: false, style: mirloText(17, FontWeight.w700, ink)),
                      ),
                    ]),
                  ),
                ),
              ]);
            },
          ),
        ),
        ),
      ),
    );
  }
}

/// "Next exam": level and date, the countdown and "Prepare".
class NextExamTile extends ConsumerWidget {
  const NextExamTile({super.key, required this.summary});
  final AgendaSummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    final l10n = context.l10n;
    final next = summary.next;
    final at = next?.meeting.scheduledAt.toLocal();
    final locale = Localizations.localeOf(context).toLanguageTag();
    void open() => context.push('/chat/${next!.chatId}');
    return Stack(clipBehavior: Clip.none, children: [
      Pressable(
        onTap: next == null ? null : open,
        pressedScale: 0.98,
        child: Container(
          key: const Key('home-next-exam'),
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(24), border: Border.all(color: p.cardBorder)),
          child: Row(children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: p.tile, borderRadius: BorderRadius.circular(16)),
              child: Icon(const IconData(0xe712, fontFamily: 'PhosphorRegular'), color: p.accentSoft, size: 27),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l10n.homeNextExam, style: mirloText(13, FontWeight.w600, p.accentSoft)),
                const SizedBox(height: 2),
                if (next == null || at == null)
                  Text(l10n.homeNoExam, style: mirloText(15.5, FontWeight.w700, p.text))
                else ...[
                  Text('${next.meeting.level.code} • ${DateFormat.yMMMd(locale).format(at)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: mirloText(16, FontWeight.w700, p.text)),
                  const SizedBox(height: 3),
                  Row(children: [
                    Icon(AppIcons.clock, size: 15, color: p.accentSoft),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(countdownText(l10n, next.meeting.scheduledAt, summary.now),
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: mirloText(13, FontWeight.w500, p.accentSoft)),
                    ),
                  ]),
                ],
              ]),
            ),
            if (next != null) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                child: Pressable(
                  key: const Key('home-prepare'),
                  onTap: open,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 11),
                    decoration: BoxDecoration(
                      color: Color.lerp(p.card, p.text, 0.05),
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: Color.lerp(p.cardBorder, p.text, 0.12)!),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(l10n.homePrepare, style: mirloText(12.5, FontWeight.w600, p.text)),
                      const SizedBox(width: 6),
                      Icon(AppIcons.caretRight, size: 11, color: p.text),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        ),
      ),
    ]);
  }
}

/// "Your progress": the exam streak as a ring towards its goal (D-099), the
/// cheer, and three bars.
class ProgressCard extends ConsumerWidget {
  const ProgressCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    final l10n = context.l10n;
    final streak = shownStreak(ref.watch(streakProvider).value ?? 0);
    final progress = streak / streakGoal;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(l10n.homeYourProgress, style: mirloText(19.5, FontWeight.w700, p.text))),
        Pressable(
          key: const Key('home-progress-details'),
          onTap: () => context.go('/profile'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(l10n.homeSeeDetails, style: mirloText(13.5, FontWeight.w600, p.accent)),
              const SizedBox(width: 8),
              Icon(AppIcons.caretRight, size: 13, color: p.accent),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 12),
      Container(
        key: const Key('home-progress'),
        padding: const EdgeInsets.fromLTRB(20, 14, 18, 14),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(26), border: Border.all(color: p.cardBorder)),
        child: Row(children: [
          SizedBox.square(
            dimension: 90,
            child: CustomPaint(
              painter: _Ring(progress, p),
              child: Center(child: Text('${(progress * 100).round()}%', style: mirloText(23, FontWeight.w800, p.text))),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(l10n.homeExamStreak, maxLines: 1, softWrap: false, style: mirloText(14.5, FontWeight.w600, p.text)),
              ),
              const SizedBox(height: 4),
              Text(streak == 0 ? l10n.homeStreakStart : '${l10n.homeStreakGoing} 🎉', style: mirloText(13.5, FontWeight.w500, p.accentSoft)),
            ]),
          ),
          const SizedBox(width: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (i, height) in const [20.0, 34.0, 50.0].indexed) ...[
              if (i > 0) const SizedBox(width: 7),
              Container(width: 14, height: height, decoration: BoxDecoration(color: p.bars[i], borderRadius: BorderRadius.circular(7))),
            ],
          ]),
        ]),
      ),
    ]);
  }
}

class _Ring extends CustomPainter {
  _Ring(this.progress, this.p);
  final double progress;
  final MirloPalette p;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = p.ringTrack);
    if (progress <= 0) return;
    paint.shader = SweepGradient(colors: [p.ringFrom, p.ringTo], transform: const GradientRotation(-math.pi / 2)).createShader(rect);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * progress.clamp(0, 1), false, paint);
  }

  @override
  bool shouldRepaint(_Ring old) => old.progress != progress || old.p != p;
}

/// "Practise with a simulated partner" in the Mirlo look (back on 2026-12-05).
class PracticeTile extends ConsumerWidget {
  const PracticeTile({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(mirloPaletteProvider);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        pressedScale: 0.97,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: p.cardBorder)),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(color: p.tile, borderRadius: BorderRadius.circular(14)),
              child: Icon(AppIcons.robot, size: 26, color: p.accent),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(label, maxLines: 2, style: mirloText(16, FontWeight.w700, p.text))),
            Icon(AppIcons.caretRight, size: 18, color: p.muted),
          ]),
        ),
      ),
    );
  }
}
