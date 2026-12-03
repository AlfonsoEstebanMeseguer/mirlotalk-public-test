// Settings › Next goals (D-102): the roadmap Alfonso set on 2026-11-30, one
// card per goal, no dates. The long version, with what each one needs, is in
// docs/plans/2026-11-30-siguientes-objetivos.md. No exam brand is named here
// (D-067): "other formats" stands for the international tests.
import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';

/// One goal of the roadmap.
typedef NextGoal = ({String id, IconData icon, String title, String body});

/// The goals in Alfonso's order.
List<NextGoal> nextGoals(AppLocalizations l) => [
      (id: 'voices', icon: AppIcons.speaker, title: l.goalVoicesTitle, body: l.goalVoicesBody),
      (id: 'preferences', icon: AppIcons.users, title: l.goalPreferencesTitle, body: l.goalPreferencesBody),
      (id: 'teachers', icon: AppIcons.handshake, title: l.goalTeachersTitle, body: l.goalTeachersBody),
      (id: 'formats', icon: AppIcons.books, title: l.goalFormatsTitle, body: l.goalFormatsBody),
      (id: 'exams', icon: AppIcons.bookOpen, title: l.goalExamsTitle, body: l.goalExamsBody),
      (id: 'trio', icon: AppIcons.search, title: l.goalTrioTitle, body: l.goalTrioBody),
      (id: 'custom', icon: AppIcons.paintBrush, title: l.goalCustomTitle, body: l.goalCustomBody),
      (id: 'languages', icon: AppIcons.globe, title: l.goalLanguagesTitle, body: l.goalLanguagesBody),
    ];

/// The Next goals screen (see the file header).
class NextGoalsScreen extends StatelessWidget {
  const NextGoalsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.nextGoalsTitle)),
      body: ListView(padding: const EdgeInsets.fromLTRB(AppSpace.screen, 8, AppSpace.screen, 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
          child: Text(l10n.nextGoalsIntro, key: const Key('next-goals-intro'), style: AppType.body.copyWith(color: palette.textSecondary)),
        ),
        for (final goal in nextGoals(l10n))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Tile(
              key: Key('goal-${goal.id}'),
              padding: const EdgeInsets.all(14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: palette.brandSoft, shape: BoxShape.circle),
                  child: Icon(goal.icon, size: 20, color: palette.onBrandSoft),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(goal.title, style: AppType.headline.copyWith(color: palette.textPrimary)),
                    const SizedBox(height: 2),
                    Text(goal.body, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}
