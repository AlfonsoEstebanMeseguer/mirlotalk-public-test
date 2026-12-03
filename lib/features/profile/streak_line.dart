// The daily streak in Profile (D-099): a line of ten segments and ten points.
// Each day of the streak lights a segment and puts an emoji on its point; the
// tenth is an explosion. No numbers on screen; screen readers hear the count.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../data/account/account_repository.dart';
import '../../domain/account/streak.dart';
import '../agenda/agenda_common.dart' show agendaClockProvider;

/// The emoji of a streak day, and of the tenth.
const streakDayEmoji = '🔥';
const streakGoalEmoji = '💥';

/// My current streak (0 offline or on error: a missing line is worse than an empty one).
final streakProvider = FutureProvider.autoDispose<int>((ref) async {
  final repo = ref.watch(accountRepositoryProvider);
  if (repo == null) return 0;
  final now = ref.watch(agendaClockProvider)();
  try {
    return dailyStreak(await repo.finishedExamTimes(since: now.subtract(streakLookback)), now);
  } catch (_) {
    return 0;
  }
});

/// The streak card (see the file header).
class StreakLine extends ConsumerWidget {
  const StreakLine({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final streak = ref.watch(streakProvider).value ?? 0;
    final lit = shownStreak(streak);
    final hint = lit == 0 ? l10n.streakStart : (lit < streakGoal ? l10n.streakKeep : l10n.streakFull);
    return Tile(
      key: const Key('streak'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Semantics(
        label: l10n.streakA11y(streak),
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l10n.streakTitle, style: AppType.footnote.copyWith(color: palette.textSecondary)),
          const SizedBox(height: 8),
          Row(children: [
            for (var day = 1; day <= streakGoal; day++)
              Expanded(
                child: Column(children: [
                  SizedBox(
                    height: 26,
                    child: day <= lit
                        ? Center(
                            key: Key('streak-day-$day'),
                            child: Text(day == streakGoal ? streakGoalEmoji : streakDayEmoji, style: const TextStyle(fontSize: 17, height: 1)),
                          )
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Row(children: [
                    Expanded(
                      child: Container(
                        height: 4,
                        decoration: BoxDecoration(color: day <= lit ? palette.brand : palette.surfaceMuted, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    Container(
                      width: day == streakGoal ? 12 : 9,
                      height: day == streakGoal ? 12 : 9,
                      decoration: BoxDecoration(
                        color: day <= lit ? palette.brand : palette.background,
                        shape: BoxShape.circle,
                        border: Border.all(color: day <= lit ? palette.brand : palette.textTertiary, width: 1.5),
                      ),
                    ),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 10),
          Text(hint, key: const Key('streak-hint'), style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w400)),
        ]),
      ),
    );
  }
}
