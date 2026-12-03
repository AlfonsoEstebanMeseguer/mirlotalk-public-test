// "Looking for a partner" (Design 2.0) + the 15 s prompt: concentric rings that
// search, you (A) next to a dashed "?" for whoever comes, the waiting clock, an
// exam tip on the obsidian card, and the quiet ways out. During the exam hour
// (D-089) a line says how many are taking the exam, and the prompt waits 60 s;
// outside it, the prompt also offers "Come back at 20:00" (turns the reminder on).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/errors.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/exam/models.dart';
import '../agenda/agenda_common.dart' show hm;
import '../exam/widgets/exam_widgets.dart' show formatMs;
import '../exam_hour/exam_hour.dart';
import '../exam_hour/exam_hour_card.dart' show turnOnExamHourReminder;
import '../exam_hour/exam_hour_reminder.dart';
import 'matchmaking_controller.dart';
import '../../core/telemetry/telemetry.dart';

/// "Looking for a partner" and the 15 s prompt (see the file header).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final search = ref.watch(matchmakingProvider);
    final ctrl = ref.read(matchmakingProvider.notifier);
    final name = ref.watch(myProfileProvider).value?.username ?? '?';
    final elapsed = search.startedAt == null ? 0 : DateTime.now().difference(search.startedAt!).inMilliseconds;
    // (part, tip): the part is shown above the tip; 0 = any part.
    final tips = [(2, l10n.tip1), (3, l10n.tip2), (0, l10n.tip3), (1, l10n.tip4)];
    final (tipPart, tip) = tips[(elapsed ~/ 12000) % tips.length];
    // While I search I am the one waiting, so only the crowd counts here.
    final inExam = search.inExamHour && search.level != null ? ref.watch(liveActivityProvider(search.level!)).value?.inExam : null;
    final hour = ref.watch(examHourProvider).value;

    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpace.screen, 16, AppSpace.screen, 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (search.level != null)
                      Center(
                        child: Container(
                          padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 16, 6),
                          decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(30)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            LevelBadge(search.level!, size: 13),
                            const SizedBox(width: 10),
                            Text(l10n.fullExamOf(search.level!.code),
                                style: AppType.headline.copyWith(fontSize: 15, color: palette.textPrimary)),
                          ]),
                        ),
                      ),
                    SizedBox(height: 300, child: _Searching(initial: name.characters.first.toUpperCase())),
                    Text(l10n.searchingPartner, textAlign: TextAlign.center, style: AppType.title1.copyWith(fontSize: 28, color: palette.textPrimary)),
                    const SizedBox(height: 4),
                    Text(formatMs(elapsed), textAlign: TextAlign.center, style: AppType.timer.copyWith(fontSize: 22, color: palette.textSecondary)),
                    const SizedBox(height: 2),
                    Text(l10n.searchKeepsGoing, textAlign: TextAlign.center,
                        style: AppType.subhead.copyWith(color: palette.textTertiary)),
                    if (search.inExamHour)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          inExam != null && inExam >= liveCountMin ? l10n.examHourInExam(inExam) : l10n.examHourSearchFirst,
                          key: const Key('search-exam-hour'),
                          textAlign: TextAlign.center,
                          style: AppType.subhead.copyWith(color: palette.link, fontWeight: FontWeight.w600),
                        ),
                      ),
                    if (search.error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(errorText(l10n, AppFailure(search.error!)), textAlign: TextAlign.center, style: AppType.body.copyWith(color: palette.danger)),
                      ),
                    const SizedBox(height: 20),
                    PaperCard(
                      label: tipPart == 0 ? l10n.tipLabel : l10n.tipForPart(tipPart),
                      child: Text(tip, style: AppType.question.copyWith(fontSize: 20, height: 1.35, color: palette.onPaper)),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      key: const Key('search-practice'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                      onPressed: () async {
                        final level = search.level ?? Level.b2;
                        await ctrl.cancel();
                        if (context.mounted) context.go('/practice/${level.code}?vip=1'); // the one simulated practice (2026-11-29)
                      },
                      child: Text(l10n.practiceSimulated),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      key: const Key('search-cancel'),
                      style: TextButton.styleFrom(foregroundColor: palette.textSecondary),
                      onPressed: () async {
                        await ctrl.cancel();
                        if (context.mounted) context.go('/');
                      },
                      child: Text(l10n.cancelSearch),
                    ),
                  ]),
                ),
              ),
            ),
          ),
          // The 15 s prompt drops in from the top and leaves the same way
          // (only a cross-fade under reduced motion).
          Positioned(
            left: 12,
            right: 12,
            top: 8,
            child: DirectionalSwitcher(
              from: const Offset(0, -0.4),
              passThrough: false,
              child: !search.showPrompt
                  ? const SizedBox.shrink()
                  : Glass(
                key: const Key('search-prompt'),
                radius: AppRadii.card,
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(AppIcons.agenda, color: palette.roleB),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l10n.nobodySearchingTitle, style: AppType.headline.copyWith(color: palette.textPrimary)),
                        const SizedBox(height: 2),
                        Text(l10n.nobodySearchingBody, style: AppType.subhead.copyWith(color: palette.textSecondary)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        key: const Key('prompt-no'),
                        style: OutlinedButton.styleFrom(backgroundColor: palette.overlay),
                        onPressed: ctrl.dismissPrompt,
                        child: Text(l10n.noLabel),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        key: const Key('prompt-yes'),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                        onPressed: () {
                          ctrl.dismissPrompt();
                          Telemetry.instance.track(AppEvent.matchmakingPromptAccepted);
                          context.go('/?create=1');
                        },
                        child: Text(l10n.yesSchedule),
                      ),
                    ),
                  ]),
                  // Outside the exam hour: come back when more people search.
                  if (!search.inExamHour && hour != null)
                    TextButton(
                      key: const Key('prompt-exam-hour'),
                      onPressed: () async {
                        ctrl.dismissPrompt();
                        final time = hm(hour.startsAt);
                        final on = ref.read(examHourReminderProvider) || await turnOnExamHourReminder(context, ref);
                        await ctrl.cancel();
                        if (!context.mounted) return;
                        if (on) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.examHourBackSet(time))));
                        context.go('/');
                      },
                      child: Text(l10n.examHourBackAt(hm(hour.startsAt))),
                    ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Rings that expand every 2 s around you (A) and the dashed "?" (B to come).
class _Searching extends StatefulWidget {
  const _Searching({required this.initial});
  final String initial;
  @override
  State<_Searching> createState() => _SearchingState();
}

class _SearchingState extends State<_Searching> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(seconds: 2))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final reduce = reduceMotion(context);
    const d = 96.0;
    return ExcludeSemantics(
      child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (_, _) => CustomPaint(painter: _Rings(reduce ? 0.5 : _controller.value, palette.brand, palette.overlay)),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(d * 0.36, 0),
          child: CustomPaint(
            foregroundPainter: _DashedCircle(palette.roleB),
            child: Container(
              width: d,
              height: d,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: palette.roleBSoft),
              child: Text('?', style: AppType.largeTitle.copyWith(fontSize: 40, color: palette.roleB)),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(-d * 0.36, 0),
          child: Container(
            width: d,
            height: d,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: palette.roleA.withValues(alpha: 0.92)),
            child: Text(widget.initial, style: AppType.largeTitle.copyWith(fontSize: 40, color: palette.onRole)),
          ),
        ),
        // Pico on the lookout above the pair.
        Transform.translate(
          offset: const Offset(0, -d * 0.98),
          child: const Pico(key: Key('search-pico'), size: 84, mood: PicoMood.search),
        ),
      ]),
    );
  }
}

class _Rings extends CustomPainter {
  _Rings(this.t, this.color, this.rest);
  final double t;
  final Color color, rest;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final base = size.height * 0.36;
    for (final radius in [base, base * 1.38]) {
      canvas.drawCircle(center, radius, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = rest);
    }
    final pulse = base * (0.6 + t * 0.95);
    canvas.drawCircle(center, pulse, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = color.withValues(alpha: 0.55 * (1 - t)));
  }

  @override
  bool shouldRepaint(_Rings old) => old.t != t || old.color != color;
}

class _DashedCircle extends CustomPainter {
  _DashedCircle(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final rect = Offset.zero & size;
    const dashes = 22;
    for (var i = 0; i < dashes; i++) {
      final start = i * 2 * 3.141592653589793 / dashes;
      canvas.drawArc(rect.deflate(1.25), start, 0.16, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}
