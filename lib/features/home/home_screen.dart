// Mirlo tab, the home of the app again (D-085): pick the level, then the two
// ways to get an exam, side by side and both pulsing: "Find a partner" now
// (live matching, candidate A's colour) and "Offer a time slot" (the proposal
// sheet, candidate B's colour), which only exist here. Below, the simulated
// partner. Without backend only the first button shows, and it starts the
// offline practice. `/?create=1` opens the proposal sheet (from the 15 s prompt
// of the live search). Above the buttons, the daily exam hour card (D-089).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/env.dart';
import '../../core/config/features.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/preferences.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/ui_sounds.dart';
import '../exam/exam_prefetch.dart';
import '../exam_hour/exam_hour_card.dart';
import '../exam_hour/exam_hour_reminder.dart';
import '../../data/profile/profile_repository.dart';
import '../../domain/exam/models.dart';
import '../matchmaking/matchmaking_controller.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../agenda/agenda_common.dart';
import '../agenda/agenda_screen.dart' show agendaSummaryProvider;
import 'mirlo_home.dart';
import '../agenda/create_offer_sheet.dart';
import '../../data/session/session_repository.dart' show activeSessionProvider;
import 'search_pulse.dart';

/// The level the Practise tab searches at: the profile's target level until the
/// user picks another, then that choice, stored on the device.
class TargetLevelController extends Notifier<Level> {
  static const _key = 'target_level';
  @override
  Level build() {
    final stored = ref.read(sharedPreferencesProvider).getString(_key);
    return Level.values.firstWhere((level) => level.code == stored, orElse: () => Level.b2);
  }

  /// Selects [level] and remembers it.
  Future<void> set(Level level) async {
    state = level;
    await ref.read(sharedPreferencesProvider).setString(_key, level.code);
  }
}

/// The level selected on the Practise tab.
final targetLevelProvider = NotifierProvider<TargetLevelController, Level>(TargetLevelController.new);

/// The translated name of [level].
String levelName(AppLocalizations l10n, Level level) => switch (level) {
      Level.b1 => l10n.levelB1,
      Level.b2 => l10n.levelB2,
      Level.c1 => l10n.levelC1,
    };

/// The Mirlo tab (see the file header). [openCreate] comes from the route's query.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, this.openCreate = false});
  final bool openCreate;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  /// The selected action: 0 Matchmaking, 1 Time slot (first tap selects).
  int _picked = 0;

  void _pick(int i) {
    ref.read(uiSoundsProvider).play(UiSound.toggle);
    setState(() => _picked = i);
  }

  static const _approxMinutes = {Level.b1: 12, Level.b2: 14, Level.c1: 15};

  @override
  void initState() {
    super.initState();
    if (widget.openCreate) WidgetsBinding.instance.addPostFrameCallback((_) => _propose());
  }

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    if (widget.openCreate && !old.openCreate) WidgetsBinding.instance.addPostFrameCallback((_) => _propose());
  }

  /// "Offer a time slot": the proposal sheet; once published, the Agenda shows it.
  Future<void> _propose() async {
    if (!mounted || ref.read(agendaRepositoryProvider) == null) return;
    final created = await showCreateOfferSheet(context);
    if (created != true || !mounted) return;
    refreshAgenda(ref);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(context.l10n.offerPublished),
      action: SnackBarAction(label: context.l10n.viewLabel, onPressed: () => context.go('/agenda')),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    // Only the greeting uses the profile: other profile changes do not rebuild Mirlo.
    final username = ref.watch(myProfileProvider.select((profile) => profile.value?.username));
    final level = ref.watch(targetLevelProvider);
    final offline = !Env.fromDefines.hasBackend;
    // The next exams of this level, downloaded before the match (D-080).
    if (!offline) ref.watch(examPrefetchProvider(level));
    // The exam hour reminders follow the server's window (D-089).
    if (!offline) ref.watch(examHourReminderSyncProvider);
    // Back into a live exam after the app was closed (60 s of grace, CLAUDE.md §6).
    ref.listen(activeSessionProvider, (_, next) {
      final id = next.value;
      if (id != null) context.go('/session/$id');
    });
    void practise({bool vip = false}) => context.go('/practice/${level.code}${vip ? '?vip=1' : ''}');
    void search() {
      ref.read(matchmakingProvider.notifier).start(level);
      context.go('/search');
    }
    // Offline (development) one button: the simulated practice.
    final offlinePractice = SearchPulse(
      key: const Key('home-search'),
      label: l10n.practiceSimulated,
      circle: palette.roleA,
      onCircle: palette.onRole,
      rings: palette.roleA,
      sound: UiSound.search,
      tapDelay: const Duration(milliseconds: 420), // let the burst be seen
      onTap: practise,
    );
    final picker = LevelPicker(level: level, onChanged: (v) => ref.read(targetLevelProvider.notifier).set(v));
    final content = <Widget>[
          if (offline)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Tile(
                color: palette.brandSoft,
                padding: const EdgeInsets.all(14),
                child: Text(l10n.offlineBanner, style: AppType.subhead.copyWith(color: palette.onBrandSoft)),
              ),
            ),
          const SizedBox(height: 8),
          if (!offline) ExamHourCard(level: level, onSearch: search),
          // The two ways in, side by side, both pulsing (D-085).
          LayoutBuilder(builder: (context, box) {
            if (offline) return Center(child: offlinePractice);
            // Each pulse is 1.3 × its size wide; two must fit the row.
            final size = (box.maxWidth / 2 / 1.3).clamp(100.0, 170.0);
            return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              SearchPulse(
                key: const Key('home-search'),
                label: l10n.mirloPartner,
                size: size,
                circle: palette.roleA,
                onCircle: palette.onRole,
                rings: palette.roleA,
                sound: UiSound.search,
                tapDelay: const Duration(milliseconds: 420), // let the burst be seen
                onTap: search,
              ),
              SearchPulse(
                key: const Key('home-propose'),
                label: l10n.mirloSlot,
                icon: AppIcons.calendarPlus,
                size: size,
                circle: palette.roleB,
                onCircle: palette.onRole,
                rings: palette.roleB,
                sound: UiSound.propose,
                onTap: _propose,
              ),
            ]);
          }),
          Text(l10n.examOfLevel(level.code), textAlign: TextAlign.center, style: AppType.headline.copyWith(color: palette.textPrimary)),
          const SizedBox(height: 2),
          Text(l10n.examSummary(_approxMinutes[level]!),
              textAlign: TextAlign.center, style: AppType.subhead.copyWith(color: palette.textSecondary)),
          if (!offline) ...[
            const SizedBox(height: 6),
            Text(l10n.mirloProposeHint, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
          ],
          const SizedBox(height: 24),
          // One way to practise alone (2026-11-29): the simulated partner, with
          // the leader's controls but the real exam's times.
          // Offline the big button already opens it.
          if (Features.premiumPractice && !offline)
            _SoloTile(
              key: const Key('practice-vip'),
              icon: AppIcons.robot,
              iconColor: palette.roleB,
              title: l10n.practiceVip,
              body: l10n.practiceVipBody,
              onTap: () => practise(vip: true),
            ),
        ];
    // With the agenda backend Mirlo opens with the Agenda's hero (my name,
    // Pico, the next exam and the counters; 2026-12-05), the level picker
    // under my name. Without it, the plain large-title page.
    if (ref.watch(agendaSummaryProvider) == null) {
      return LargeTitleList(
        title: l10n.tabMirlo,
        above: username, // just the name, no "Hola" (D-107)
        trailing: picker,
        children: content,
      );
    }
    // A strict copy of the reference (D-111): its own dark violet look,
    // whatever the theme.
    final summary = ref.watch(agendaSummaryProvider)!;
    final sounds = ref.read(uiSoundsProvider);
    final mirloPicker = LevelPicker(level: level, mirlo: true, onChanged: (v) => ref.read(targetLevelProvider.notifier).set(v));
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: ref.watch(mirloPaletteProvider).bg,
        body: MirloBackground(
          child: ListView(
            padding: EdgeInsets.only(bottom: 120 + MediaQuery.paddingOf(context).bottom),
            children: [
              Semantics(header: true, label: l10n.tabMirlo, child: const SizedBox.shrink()),
              MirloHero(key: const Key('home-hero'), summary: summary),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  // Only in the exam hour (it hides the rest of the time).
                  Padding(padding: const EdgeInsets.only(top: 12), child: ExamHourCard(level: level, onSearch: search)),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                      child: ActionBlob(
                        key: const Key('home-search'),
                        label: l10n.mirloPartner,
                        icon: AppIcons.users,
                        selected: _picked == 0,
                        onTap: () {
                          if (_picked != 0) return _pick(0);
                          sounds.play(UiSound.search);
                          search();
                        },
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ActionBlob(
                        key: const Key('home-propose'),
                        label: l10n.mirloSlot,
                        icon: AppIcons.calendarPlus,
                        iconSize: 42,
                        selected: _picked == 1,
                        mirror: true,
                        onTap: () {
                          if (_picked != 1) return _pick(1);
                          sounds.play(UiSound.propose);
                          _propose();
                        },
                      ),
                    ),
                  ]),
                  const SizedBox(height: 34),
                  NextExamTile(summary: summary),
                  const SizedBox(height: 14),
                  PracticeTile(key: const Key('home-practice'), label: l10n.practiceSimulated, onTap: () => practise(vip: true)),
                  const SizedBox(height: 14),
                  mirloPicker,
                  const SizedBox(height: 22),
                  const ProgressCard(),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "C1 Avanzado ▾" pill.
/// Public: the Agenda's hero shows it too (2026-12-05).
class LevelPicker extends StatelessWidget {
  const LevelPicker({super.key, required this.level, required this.onChanged, this.mirlo = false});
  final Level level;
  final ValueChanged<Level> onChanged;

  /// The reference's dark pill, inside the Mirlo hero (D-111).
  final bool mirlo;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    String short(Level option) => levelName(l10n, option).split(' ').skip(1).join(' '); // the badge already says B1/B2/C1
    return PopupMenuButton<Level>(
      key: const Key('home-level'),
      initialValue: level,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      itemBuilder: (_) => [
        for (final option in Level.values)
          PopupMenuItem(value: option, child: Row(children: [LevelBadge(option, size: 13), const SizedBox(width: 10), Text(short(option))])),
      ],
      child: mirlo
          ? MirloLevelPill(level: level, label: short(level))
          : Container(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 12, 6),
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(30)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          LevelBadge(level, size: 14),
          const SizedBox(width: 10),
          // CEFR names are longer than the old exam names (D-067): never push the title off.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(short(level), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.headline.copyWith(color: palette.textPrimary)),
          ),
          const SizedBox(width: 6),
          Icon(AppIcons.caretDown, size: 14, color: palette.textSecondary),
        ]),
      ),
    );
  }
}

/// "Practise alone": the secondary way in, explained (spec §1: it looked like debug).
class _SoloTile extends StatelessWidget {
  const _SoloTile({super.key, required this.icon, required this.title, required this.body, required this.onTap, this.iconColor});
  final IconData icon;
  final Color? iconColor;
  final String title;
  final String body;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Tile(
      onTap: onTap,
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(color: (iconColor ?? palette.link).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadii.input)),
          child: Icon(icon, color: iconColor ?? palette.link, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: AppType.headline.copyWith(color: palette.textPrimary)),
            const SizedBox(height: 2),
            Text(body, style: AppType.subhead.copyWith(color: palette.textSecondary)),
          ]),
        ),
        Icon(AppIcons.caretRight, color: palette.textTertiary, size: 18),
      ]),
    );
  }
}

/// "TODAY 19:00 · Meeting with marta_x · C1 · the room opens 5 min before · View".
class NextMeetingCard extends ConsumerWidget {
  const NextMeetingCard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final repo = ref.watch(agendaRepositoryProvider);
    if (repo == null) return const SizedBox.shrink();
    ref.watch(agendaTickProvider);
    ref.watch(agendaLiveProvider);
    final now = ref.watch(agendaClockProvider)();
    final list = ref.watch(myMeetingsProvider).value ?? const <Meeting>[];
    final next = list.where((meeting) => meeting.scheduledAt.add(AgendaRules.courtesy).isAfter(now)).firstOrNull;
    if (next == null) return const SizedBox.shrink();
    final partner = next.partnerOf(repo.me);
    // Read once per partner, not on every 15 s tick of this card.
    final partnerName = partner == null ? null : ref.watch(publicProfileProvider(partner)).value?.username;
    final canEnter = AgendaRules.canEnter(next, now);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Container(
            width: 76,
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: palette.surfaceMuted, borderRadius: BorderRadius.circular(AppRadii.input)),
            child: Column(children: [
              Text(dayWord(context, next.scheduledAt, now).toUpperCase(), style: AppType.overline.copyWith(color: palette.roleB)),
              Text(hm(next.scheduledAt), style: AppType.timer.copyWith(fontSize: 19, height: 1.3, color: palette.textPrimary)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                l10n.meetingWithName(partnerName ?? (partner == null ? l10n.aPartner : '…')),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.headline.copyWith(color: palette.textPrimary),
              ),
              const SizedBox(height: 2),
              Text('${next.level.code} · ${l10n.roomOpensBefore.toLowerCase()}',
                  style: AppType.subhead.copyWith(color: palette.textSecondary)),
            ]),
          ),
          const SizedBox(width: 8),
          canEnter
              ? FilledButton(style: inlineButton, onPressed: () => enterMeeting(context, ref, next), child: Text(l10n.enterRoom))
              : FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44), backgroundColor: palette.brandSoft, foregroundColor: palette.onBrandSoft),
                  onPressed: () => context.go('/agenda'),
                  child: Text(l10n.viewLabel),
                ),
        ]),
      ),
    );
  }
}
