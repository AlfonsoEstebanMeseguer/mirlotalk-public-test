// Agenda tab (D-085: second tab, after Mirlo). It shows the exams people
// propose and my own proposals; the conversations live in the Chat tab and
// proposing a time is done from Mirlo. One scroll:
//   - a hero in the accent colour with my name, the next exam (countdown,
//     partner, the one action that makes sense now) and three counters;
//   - this week at a glance (a dot per meeting; a day filters "Find a slot");
//   - "Find a slot" (the board, the free times right on each card) or "My
//     proposals" (each window with who booked which slot).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/appearance.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pico.dart';
import '../../core/ui/placeholder_screen.dart';
import '../../core/ui/text_scale.dart';
import '../../core/ui/ui_sounds.dart';
import '../../core/theming/preferences.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../data/safety/safety_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../home/home_screen.dart' show levelName, targetLevelProvider;
import '../home/mirlo_home.dart' show MirloHero, NextExamTile;
import '../profile/avatar/user_avatar.dart';
import '../safety/safety_sheet.dart';
import 'accept_offer_sheet.dart';
import 'agenda_common.dart';

/// The Agenda tab (see the file header).
class AgendaScreen extends ConsumerStatefulWidget {
  const AgendaScreen({super.key});
  @override
  ConsumerState<AgendaScreen> createState() => _AgendaScreenState();
}

class _AgendaScreenState extends ConsumerState<AgendaScreen> {
  /// Where the Agenda opens: "My proposals" the first time, then wherever the
  /// user left it (D-086).
  static const _tabKey = 'agenda_tab';

  /// 0 = "Find a slot", 1 = "My proposals".
  late int _tab = ref.read(sharedPreferencesProvider).getInt(_tabKey) == 0 ? 0 : 1;

  // "Find a slot" filters and the board they read.
  Level? _level;
  bool _adjacent = false;
  DateTime? _day; // local midnight, null = every day
  Future<List<Offer>>? _board;

  /// The board's level: the one picked here, or my target level.
  Level get _boardLevel => _level ?? ref.read(targetLevelProvider);

  @override
  void initState() {
    super.initState();
    if (_tab == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _board == null) _loadBoard();
      });
    }
  }

  /// Reads the board at the chosen level (and the adjacent ones when asked).
  void _loadBoard() {
    final repo = ref.read(agendaRepositoryProvider);
    if (repo == null) return;
    final board = repo.board([_boardLevel, if (_adjacent) ...AgendaRules.adjacent(_boardLevel)]);
    setState(() {
      _board = board;
    });
  }

  void _showTab(int tab) {
    if (tab == _tab) return;
    ref.read(uiSoundsProvider).play(UiSound.select);
    setState(() => _tab = tab);
    unawaited(ref.read(sharedPreferencesProvider).setInt(_tabKey, tab));
    if (tab == 0 && _board == null) _loadBoard();
  }

  /// Pull-to-refresh: every agenda list, and the board when it is on screen.
  Future<void> _refresh() async {
    refreshAgenda(ref);
    if (_tab == 0) _loadBoard();
    await Future.wait([ref.read(chatsProvider.future), ?_board]);
  }

  /// Books [at] in [offer], then opens the new chat.
  Future<void> _book(Offer offer, DateTime at) async {
    final chatId = await showBookSlotSheet(context, offer, at);
    if (chatId == null || !mounted) return;
    refreshAgenda(ref);
    _loadBoard();
    unawaited(context.push('/chat/$chatId'));
  }

  /// A day of the week strip: "Find a slot" on that day (again = every day).
  void _pickDay(DateTime day) {
    setState(() => _day = _day == day ? null : day);
    _showTab(0);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (ref.watch(agendaRepositoryProvider) == null) {
      return PlaceholderScreen(title: l10n.agendaTitle);
    }
    final me = ref.watch(agendaRepositoryProvider)!.me;
    final chats = ref.watch(chatsProvider).value;
    final offers = ref.watch(myOffersProvider).value;
    ref.watch(agendaLiveProvider);
    ref.watch(agendaTickProvider); // countdowns and the enter button move with the clock
    final now = ref.watch(agendaClockProvider)();
    final buckets = chats == null ? null : AgendaBuckets.of(chats, me, now);
    final next = buckets == null ? null : ([...buckets.needsMe, ...buckets.upcoming]..sort((a, b) => a.meeting.scheduledAt.compareTo(b.meeting.scheduledAt))).firstOrNull;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _refresh,
        edgeOffset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          slivers: [
            // The same hero as Mirlo (2026-12-05), then the next exam.
            if (ref.watch(agendaSummaryProvider) case final summary?) ...[
              SliverToBoxAdapter(
                child: MirloHero(
                  key: const Key('agenda-hero'),
                  summary: summary,
                ),
              ),
              if (next != null)
                SliverToBoxAdapter(
                  child: Padding(padding: const EdgeInsets.fromLTRB(AppSpace.screen, 26, AppSpace.screen, 0), child: NextExamTile(summary: summary)),
                ),
            ],
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.screen, 18, AppSpace.screen, 0),
                child: _WeekStrip(now: now, meetings: [for (final chat in [...?buckets?.needsMe, ...?buckets?.upcoming]) chat.meeting], selected: _day, onPick: _pickDay),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpace.screen, 18, AppSpace.screen, 14),
                child: AppSegmented<int>(
                  height: 48,
                  items: [
                    SegmentItem(0, l10n.agendaBoard, key: const Key('agenda-tab-board')),
                    SegmentItem(1, (offers?.isNotEmpty ?? false) ? l10n.agendaMyOffersCount(offers!.length) : l10n.agendaMyOffers, key: const Key('agenda-tab-mine')),
                  ],
                  selected: _tab,
                  onChanged: _showTab,
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(AppSpace.screen, 0, AppSpace.screen, 120 + bottom),
              sliver: SliverToBoxAdapter(
                // Proposals and time slots a good step smaller (D-086).
                child: SmallerText(
                  factor: 0.85,
                  child: AnimatedSwitcher(
                  duration: AppMotion.smooth,
                  switchInCurve: AppMotion.curve,
                  child: _tab == 1
                      ? const _MyOffersTab(key: ValueKey('mine'))
                      : _BoardTab(
                          key: const ValueKey('board'),
                          board: _board,
                          level: _boardLevel,
                          adjacent: _adjacent,
                          day: _day,
                          onLevel: (level) {
                            _level = level;
                            _loadBoard();
                          },
                          onAdjacent: (value) {
                            _adjacent = value;
                            _loadBoard();
                          },
                          onClearDay: () => setState(() => _day = null),
                          onBook: _book,
                          onBlocked: _refresh,
                        ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "in 2 h 15 min", "in 3 days", "started 4 min ago".
String countdownText(AppLocalizations l10n, DateTime at, DateTime now) {
  final secs = at.difference(now).inSeconds;
  if (secs < 0) return l10n.startedMinutesAgo(-secs ~/ 60);
  final minutes = (secs / 60).ceil();
  if (minutes < 60) return l10n.inMinutes(minutes);
  if (minutes < 24 * 60) return l10n.inHours(minutes ~/ 60, minutes % 60);
  return l10n.inDays((minutes / (24 * 60)).round());
}

/// What the heroes show: the soonest meeting and the three counters; null
/// without the agenda backend.
typedef AgendaSummary = ({ChatSummary? next, String me, DateTime now, bool loading, int needsMe, int upcoming, int offers});

/// See [AgendaSummary]. Moves with the agenda clock (countdowns).
final agendaSummaryProvider = Provider.autoDispose<AgendaSummary?>((ref) {
  final repo = ref.watch(agendaRepositoryProvider);
  if (repo == null) return null;
  final chats = ref.watch(chatsProvider).value;
  final offers = ref.watch(myOffersProvider).value;
  ref.watch(agendaLiveProvider);
  ref.watch(agendaTickProvider);
  final now = ref.watch(agendaClockProvider)();
  final buckets = chats == null ? null : AgendaBuckets.of(chats, repo.me, now);
  final next = buckets == null ? null : ([...buckets.needsMe, ...buckets.upcoming]..sort((a, b) => a.meeting.scheduledAt.compareTo(b.meeting.scheduledAt))).firstOrNull;
  return (
    next: next,
    me: repo.me,
    now: now,
    loading: chats == null,
    needsMe: buckets?.needsMe.length ?? 0,
    upcoming: buckets?.upcoming.length ?? 0,
    offers: offers?.length ?? 0,
  );
});

// ----------------------------------------------------------------- Week strip
/// Seven days from today: weekday, date and a dot per meeting. A day opens
/// "Find a slot" on that day.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.now, required this.meetings, required this.selected, required this.onPick});
  final DateTime now;
  final List<Meeting> meetings;
  final DateTime? selected;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final today = localDay(now);
    return Row(children: [
      for (var offset = 0; offset < 7; offset++)
        Expanded(
          child: Builder(builder: (context) {
            final day = today.add(Duration(days: offset));
            final count = meetings.where((m) => localDay(m.scheduledAt) == day).length;
            final isSelected = selected == day;
            final isToday = offset == 0;
            final fg = isSelected ? palette.onBrand : palette.textPrimary;
            return Padding(
              padding: EdgeInsetsDirectional.only(start: offset == 0 ? 0 : 3, end: offset == 6 ? 0 : 3),
              child: Pressable(
                key: Key('week-day-$offset'),
                semanticLabel: DateFormat.MMMMEEEEd(locale).format(day),
                selected: isSelected,
                pressedScale: 0.92,
                onTap: () => onPick(day),
                child: AnimatedContainer(
                  duration: AppMotion.smooth,
                  curve: AppMotion.curve,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: isSelected
                      ? BoxDecoration(color: palette.brand, borderRadius: BorderRadius.circular(18), boxShadow: [BoxShadow(color: palette.brand.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))])
                      : context.styleSpec.card(palette, radius: 18, border: isToday ? palette.brand.withValues(alpha: 0.5) : null),
                  child: Column(children: [
                    Text(intlDay(day, locale).substring(0, intlDay(day, locale).length.clamp(0, 3)),
                        style: AppType.overline.copyWith(fontSize: 10, letterSpacing: 0.4, color: isSelected ? palette.onBrand : palette.textSecondary)),
                    const SizedBox(height: 2),
                    Text('${day.day}', style: AppType.title2.copyWith(fontSize: 19, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
                    const SizedBox(height: 4),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < count.clamp(0, 3); i++)
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(color: isSelected ? palette.onBrand : palette.roleB, shape: BoxShape.circle),
                        ),
                      if (count == 0) const SizedBox(height: 5),
                    ]),
                  ]),
                ),
              ),
            );
          }),
        ),
    ]);
  }
}

// ----------------------------------------------------------------- My proposals
/// My open proposals, each with who booked which slot; empty, the way to Mirlo.
class _MyOffersTab extends ConsumerWidget {
  const _MyOffersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = ref.watch(agendaClockProvider)();
    final chats = ref.watch(chatsProvider).value ?? const <ChatSummary>[];
    final offers = ref.watch(myOffersProvider);
    return offers.when(
      loading: () => SkeletonList(label: l10n.loadingLabel),
      error: (_, _) => _Message(text: l10n.errorGeneric),
      data: (list) {
        if (list.isEmpty) {
          return Tile(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
            child: Column(children: [
              Icon(AppIcons.calendarPlus, size: 40, color: palette.roleB),
              const SizedBox(height: 10),
              Text(l10n.myOffersEmpty, textAlign: TextAlign.center, style: AppType.headline.copyWith(color: palette.textPrimary)),
              const SizedBox(height: 16),
              FilledButton.icon(
                key: const Key('offers-mirlo'),
                onPressed: () => context.go('/'),
                icon: const Icon(AppIcons.mirloOn, size: 18),
                label: Text(l10n.goToMirlo),
              ),
            ]),
          );
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionTitle(icon: AppIcons.calendarPlus, title: l10n.myOffersCount(list.length), color: palette.success),
          for (final offer in list)
            _MyOfferTile(
              offer: offer,
              now: now,
              bookings: [
                for (final chat in chats)
                  if (chat.meeting.offerId == offer.id && AgendaRules.isLive(chat.meeting, now)) chat,
              ]..sort((a, b) => a.meeting.scheduledAt.compareTo(b.meeting.scheduledAt)),
            ),
        ]);
      },
    );
  }
}

/// My open proposal: the window as a bar with the booked times on it, who
/// booked which slot (each opens its chat) and "Withdraw".
class _MyOfferTile extends ConsumerWidget {
  const _MyOfferTile({required this.offer, required this.bookings, required this.now});
  final Offer offer;
  final List<ChatSummary> bookings;
  final DateTime now;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final span = offer.windowEnd.difference(offer.windowStart).inMinutes.clamp(1, 100000);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            LevelBadge(offer.level, size: 12),
            const SizedBox(width: 10),
            Expanded(child: Text(windowText(context, offer.windowStart, offer.windowEnd, now), style: AppType.headline.copyWith(color: palette.textPrimary))),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: palette.danger),
              onPressed: () async {
                try {
                  await ref.read(agendaRepositoryProvider)!.cancelOffer(offer.id);
                  refreshAgenda(ref);
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
              child: Text(l10n.withdrawOffer),
            ),
          ]),
          // The window as a bar; each booking is a mark on it.
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(0, 6, 8, 10),
            child: SizedBox(
              height: 10,
              child: LayoutBuilder(builder: (context, box) {
                return Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(child: DecoratedBox(decoration: ShapeDecoration(color: palette.success.withValues(alpha: 0.18), shape: const StadiumBorder()))),
                  for (final booking in bookings)
                    Positioned(
                      left: (box.maxWidth * booking.meeting.scheduledAt.difference(offer.windowStart).inMinutes / span).clamp(0, box.maxWidth - 30),
                      width: (box.maxWidth * 30 / span).clamp(8, box.maxWidth),
                      top: 0,
                      bottom: 0,
                      child: DecoratedBox(decoration: ShapeDecoration(color: palette.success, shape: const StadiumBorder())),
                    ),
                ]);
              }),
            ),
          ),
          if (bookings.isEmpty)
            Text(l10n.noBookingsYet, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400))
          else
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final booking in bookings)
                ActionChip(
                  avatar: UserAvatar(name: booking.partnerName ?? l10n.deletedUser, userId: booking.partnerId, avatarKey: booking.partnerAvatarKey, size: 22),
                  label: Text('${booking.partnerName ?? l10n.deletedUser} · ${hm(booking.meeting.scheduledAt)}'),
                  onPressed: () => openChat(context, ref, booking.chatId),
                ),
            ]),
        ]),
      ),
    );
  }
}

// ----------------------------------------------------------------- Find a slot
class _BoardTab extends ConsumerWidget {
  const _BoardTab({
    super.key,
    required this.board,
    required this.level,
    required this.adjacent,
    required this.day,
    required this.onLevel,
    required this.onAdjacent,
    required this.onClearDay,
    required this.onBook,
    required this.onBlocked,
  });
  final Future<List<Offer>>? board;
  final Level level;
  final bool adjacent;
  final DateTime? day;
  final ValueChanged<Level> onLevel;
  final ValueChanged<bool> onAdjacent;
  final VoidCallback onClearDay;
  final void Function(Offer offer, DateTime at) onBook;
  final Future<void> Function() onBlocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final now = ref.watch(agendaClockProvider)();
    final busy = ref.watch(myBusyTimesProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // Level: three coloured choices, plus the adjacent levels.
      Row(children: [
        for (final option in Level.values) ...[
          Expanded(child: _LevelChoice(level: option, selected: option == level, onTap: () => onLevel(option))),
          const SizedBox(width: 8),
        ],
      ]),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        FilterChip(
          key: const Key('board-adjacent'),
          avatar: Icon(AppIcons.plus, size: 14, color: adjacent ? palette.onBrandSoft : palette.textSecondary),
          label: Text(l10n.seeAlsoLevel(AgendaRules.adjacent(level).map((e) => e.code).join(', '))),
          selected: adjacent,
          onSelected: onAdjacent,
        ),
        if (day != null)
          InputChip(
            key: const Key('board-day'),
            label: Text(DateFormat.MMMEd(Localizations.localeOf(context).toLanguageTag()).format(day!)),
            onDeleted: onClearDay,
            deleteIcon: const Icon(AppIcons.close, size: 14),
            selected: true,
            showCheckmark: false,
          ),
      ]),
      const SizedBox(height: 16),
      FutureBuilder<List<Offer>>(
        future: board,
        builder: (context, snap) {
          if (snap.hasError) return _Message(text: l10n.errorGeneric);
          // Pico looks for a time while the board loads.
          if (!snap.hasData) return const Padding(padding: EdgeInsets.all(24), child: Center(child: Pico(size: 96, mood: PicoMood.search)));
          final offers = [
            for (final offer in snap.data!)
              if (day == null || (offer.windowStart.toLocal().isBefore(day!.add(const Duration(days: 1))) && offer.windowEnd.toLocal().isAfter(day!)))
                // Nothing I can book (taken, gone, or clashing with my exams) = not on the board.
                if (AgendaRules.firstFree(offer, now, busy) != null) offer,
          ];
          if (offers.isEmpty) {
            // Proposing lives in Mirlo (D-085): the empty board points there.
            return Tile(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              child: Column(children: [
                const Pico(size: 84, mood: PicoMood.search),
                const SizedBox(height: 8),
                Text(l10n.noOffers, textAlign: TextAlign.center, style: AppType.headline.copyWith(color: palette.textPrimary)),
                const SizedBox(height: 4),
                Text(l10n.noOffersHint, textAlign: TextAlign.center, style: AppType.subhead.copyWith(color: palette.textSecondary)),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const Key('board-mirlo'),
                  onPressed: () => context.go('/'),
                  icon: const Icon(AppIcons.mirloOn, size: 18),
                  label: Text(l10n.goToMirlo),
                ),
              ]),
            );
          }
          final byDay = <DateTime, List<Offer>>{};
          for (final offer in offers) {
            byDay.putIfAbsent(localDay(offer.windowStart), () => []).add(offer);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Icon(AppIcons.sparkle, size: 16, color: palette.roleB),
                const SizedBox(width: 6),
                Expanded(child: Text(l10n.boardCount(offers.length), style: AppType.subhead.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w600))),
              ]),
            ),
            for (final MapEntry(key: day, value: list) in byDay.entries) ...[
              _DayHeader(day: day, now: now, count: list.length),
              for (final offer in list) _OfferCard(offer: offer, now: now, busy: busy, onBook: (at) => onBook(offer, at), onBlocked: onBlocked),
              const SizedBox(height: 6),
            ],
          ]);
        },
      ),
    ]);
  }
}

/// "B2 · Intermedio alto": a level to filter the board by.
class _LevelChoice extends StatelessWidget {
  const _LevelChoice({required this.level, required this.selected, required this.onTap});
  final Level level;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final l10n = context.l10n;
    final color = palette.level(level);
    final name = levelName(l10n, level).split(' ').skip(1).join(' ');
    return Pressable(
      key: Key('board-level-${level.code}'),
      semanticLabel: levelName(l10n, level),
      selected: selected,
      pressedScale: 0.95,
      onTap: onTap,
      child: AnimatedContainer(
        duration: AppMotion.smooth,
        curve: AppMotion.curve,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: selected
            ? BoxDecoration(color: color, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 5))])
            : context.styleSpec.card(palette, radius: 16),
        child: Column(children: [
          Text(level.code, style: AppType.title2.copyWith(fontSize: 19, height: 1.1, color: selected ? Colors.white : color)),
          Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(fontSize: 11, color: selected ? Colors.white : palette.textSecondary)),
        ]),
      ),
    );
  }
}

/// "TODAY · Thursday 15": the day a group of offers falls on.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.day, required this.now, required this.count});
  final DateTime day;
  final DateTime now;
  final int count;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Row(children: [
        Overline(dayWord(context, day, now).toUpperCase(), color: palette.textPrimary),
        const SizedBox(width: 8),
        Text(DateFormat.MMMd(locale).format(day), style: AppType.footnote.copyWith(color: palette.textTertiary)),
        const SizedBox(width: 10),
        Expanded(child: Container(height: 1, color: palette.border)),
        const SizedBox(width: 10),
        Text('$count', style: AppType.footnote.copyWith(color: palette.textTertiary, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _OfferCard extends ConsumerWidget {
  const _OfferCard({required this.offer, required this.now, required this.busy, required this.onBook, required this.onBlocked});
  final Offer offer;
  final DateTime now;
  final List<DateTime> busy;
  final void Function(DateTime at) onBook;
  final Future<void> Function() onBlocked;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final name = offer.creatorName ?? l10n.deletedUser;
    // The board shows the exam and its window, not every slot (D-087): booking
    // takes the first free time and the two agree on the final one in the chat.
    final first = AgendaRules.firstFree(offer, now, busy);
    final color = palette.level(offer.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Tile(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // A band in the level's colour across the top.
          Container(height: 5, color: color),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 8, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                DecoratedBox(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: color, width: 2.5)),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: UserAvatar(name: name, userId: offer.creatorId, avatarKey: offer.creatorAvatarKey, size: 44, background: palette.surfaceMuted, foreground: palette.textPrimary),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: AppType.headline.copyWith(fontSize: 17, color: palette.textPrimary)),
                    const SizedBox(height: 2),
                    Text(l10n.speaksLangs(offer.creatorLanguages.map((e) => e.toUpperCase()).join(' · ')), style: AppType.subhead.copyWith(color: palette.textSecondary)),
                  ]),
                ),
                LevelBadge(offer.level),
                if (ref.watch(safetyRepositoryProvider) != null)
                  SizedBox(
                    width: 36,
                    height: 32,
                    child: IconButton(
                      key: Key('offer-report-${offer.id}'),
                      padding: EdgeInsets.zero,
                      tooltip: l10n.reportOrBlock,
                      icon: Icon(AppIcons.menu, size: 20, color: palette.textTertiary),
                      onPressed: () async {
                        final blocked = await showSafetySheet(context, userId: offer.creatorId, name: name, where: ReportContext.offer);
                        if (blocked) await onBlocked();
                      },
                    ),
                  )
                else
                  const SizedBox(width: 8),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Icon(AppIcons.clock, size: 15, color: palette.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(l10n.freeFromTo(hm(first ?? offer.windowStart), hm(offer.windowEnd)),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.subhead.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: Key('book-${offer.id}'),
                  // Inline, not full width like the theme's buttons.
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 18)),
                  onPressed: first == null ? null : () => onBook(first),
                  child: Text(l10n.bookThisSlot),
                ),
                const SizedBox(width: 8),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The short weekday of [d] in [locale], upper case and without a dot (`JUE`, `THU`).
String intlDay(DateTime d, String locale) => DateFormat('EEE', locale).format(d).replaceAll('.', '').toUpperCase();

class _Message extends StatelessWidget {
  const _Message({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.palette.textSecondary)),
      );
}
