// Chat tab (D-085): every conversation of my exams, which used to live in the
// Agenda's "My exams": what waits for me, what is coming, companions and the
// past. Each card opens its chat (confirm, change the time, cancel, talk) and
// carries a bubble with its unread messages; the tab shows their total.
// `/chats?invite=<user>` opens the invitation to that companion ("Repeat
// with…" at the end of an exam).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/placeholder_screen.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../agenda/agenda_common.dart';
import '../agenda/invite_sheet.dart';
import '../profile/avatar/user_avatar.dart';

/// The Chat tab (see the file header). [invite] comes from the route's query.
class ChatsScreen extends ConsumerStatefulWidget {
  const ChatsScreen({super.key, this.invite});

  /// A companion to invite as soon as the list is loaded ("Repeat with…").
  final String? invite;
  @override
  ConsumerState<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends ConsumerState<ChatsScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.invite != null) WidgetsBinding.instance.addPostFrameCallback((_) => _invite(widget.invite!));
  }

  @override
  void didUpdateWidget(ChatsScreen old) {
    super.didUpdateWidget(old);
    if (widget.invite != null && widget.invite != old.invite) WidgetsBinding.instance.addPostFrameCallback((_) => _invite(widget.invite!));
  }

  /// Invites [partnerId] when they are a mutual companion ("Repeat with…").
  Future<void> _invite(String partnerId) async {
    final list = await ref.read(companionsProvider.future);
    final companion = list.where((companion) => companion.partnerId == partnerId && companion.mutual).firstOrNull;
    if (companion == null || !mounted) return;
    await inviteAndOpenChat(context, ref, companion);
  }

  /// Pull-to-refresh: the chats and the companions.
  Future<void> _refresh() async {
    refreshAgenda(ref);
    await ref.read(chatsProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final repo = ref.watch(agendaRepositoryProvider);
    if (repo == null) return PlaceholderScreen(title: l10n.chatTitle);
    final me = repo.me;
    ref.watch(agendaLiveProvider);
    ref.watch(agendaTickProvider); // statuses and the enter button move with the clock
    final now = ref.watch(agendaClockProvider)();
    final chats = ref.watch(chatsProvider);
    final companions = ref.watch(companionsProvider).value ?? const <Companion>[];
    return LargeTitleList(
      title: l10n.chatTitle,
      onRefresh: _refresh,
      children: [
        const SizedBox(height: 14),
        ...chats.when(
          loading: () => [SkeletonList(label: l10n.loadingLabel)],
          error: (_, _) => [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.errorGeneric, textAlign: TextAlign.center, style: AppType.body.copyWith(color: palette.textSecondary)),
            ),
          ],
          data: (list) {
            final buckets = AgendaBuckets.of(list, me, now);
            return [
              if (buckets.needsMe.isNotEmpty) ...[
                SectionTitle(icon: AppIcons.bell, title: l10n.sectionNeedsYou, color: palette.roleB, count: buckets.needsMe.length),
                for (final chat in buckets.needsMe) MeetingTile(chat: chat, me: me, now: now),
                const SizedBox(height: 8),
              ],
              if (buckets.upcoming.isNotEmpty) ...[
                SectionTitle(icon: AppIcons.calendarCheck, title: l10n.sectionUpcoming, color: palette.brand, count: buckets.upcoming.length),
                for (final chat in buckets.upcoming) MeetingTile(chat: chat, me: me, now: now),
                const SizedBox(height: 8),
              ],
              if (companions.isNotEmpty) ...[
                SectionTitle(icon: AppIcons.users, title: l10n.companionsTitle, color: palette.roleA),
                _CompanionStrip(companions: companions),
                const SizedBox(height: 18),
              ],
              if (buckets.isEmpty) _EmptyChats(hint: companions.isEmpty ? l10n.companionsEmpty : null),
              if (buckets.past.isNotEmpty)
                Theme(
                  data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    key: const Key('chats-past'),
                    tilePadding: EdgeInsets.zero,
                    leading: Icon(AppIcons.clock, color: palette.textTertiary, size: 20),
                    title: Text(l10n.pastCount(buckets.past.length), style: AppType.headline.copyWith(color: palette.textSecondary)),
                    children: [for (final chat in buckets.past) MeetingTile(chat: chat, me: me, now: now)],
                  ),
                ),
            ];
          },
        ),
      ],
    );
  }
}

/// Invite sheet -> the new chat. Shared by the companion strip and "Repeat with…".
Future<void> inviteAndOpenChat(BuildContext context, WidgetRef ref, Companion companion) async {
  final chatId = await showInviteSheet(context, companion);
  if (chatId == null || !context.mounted) return;
  refreshAgenda(ref);
  unawaited(context.push('/chat/$chatId'));
}


/// No conversations yet: where they come from (booking in the Agenda, offering in Mirlo).
class _EmptyChats extends StatelessWidget {
  const _EmptyChats({this.hint});
  final String? hint;
  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    return Tile(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      child: Column(children: [
        Icon(AppIcons.chat, size: 40, color: palette.roleA),
        const SizedBox(height: 12),
        Text(l10n.chatEmpty, textAlign: TextAlign.center, style: AppType.headline.copyWith(color: palette.textPrimary)),
        if (hint != null) ...[
          const SizedBox(height: 6),
          Text(hint!, textAlign: TextAlign.center, style: AppType.body.copyWith(color: palette.textSecondary)),
        ],
        const SizedBox(height: 18),
        Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(key: const Key('chats-find'), onPressed: () => context.go('/agenda'), icon: const Icon(AppIcons.find, size: 18), label: Text(l10n.agendaBoard)),
          OutlinedButton(key: const Key('chats-mirlo'), onPressed: () => context.go('/'), child: Text(l10n.goToMirlo)),
        ]),
      ]),
    );
  }
}

/// One meeting = one card: a date block in the level's colour, with whom,
/// where it stands, the one action that makes sense now. Tapping it opens the chat.
class MeetingTile extends ConsumerWidget {
  const MeetingTile({super.key, required this.chat, required this.me, required this.now});
  final ChatSummary chat;
  final String me;
  final DateTime now;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final meeting = chat.meeting;
    final name = chat.partnerName ?? l10n.deletedUser;
    final live = AgendaRules.isLive(meeting, now);
    final needsMe = meeting.status == MeetingStatus.pending && !meeting.confirmedBy(me) && chat.partnerId != null;
    final canEnter = AgendaRules.canEnter(meeting, now);
    final secs = meeting.scheduledAt.difference(now).inSeconds;
    final (String status, Color color) = switch (meeting.status) {
      _ when canEnter => (secs >= 0 ? l10n.startsInMinutes((secs / 60).ceil()) : l10n.startedMinutesAgo(-secs ~/ 60), palette.link),
      MeetingStatus.confirmed => (l10n.statusConfirmed, palette.success),
      MeetingStatus.pending => needsMe ? (l10n.statusAwaitingYou, palette.roleB) : (l10n.statusAwaitingPartner(name), palette.textSecondary),
      MeetingStatus.done || MeetingStatus.noShow => (meetingStatusText(context, meeting, me, name), palette.textSecondary),
      _ => ('${l10n.statusGone} · ${meetingStatusText(context, meeting, me, name)}', palette.textTertiary),
    };
    final level = palette.level(meeting.level);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Opacity(
        opacity: live ? 1 : 0.6,
        child: Tile(
          key: Key('meeting-${meeting.id}'),
          padding: EdgeInsets.zero,
          border: needsMe ? palette.roleB.withValues(alpha: 0.6) : null,
          onTap: () => openChat(context, ref, chat.chatId),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // The date block, in the level's colour.
              Container(
                width: 78,
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                decoration: BoxDecoration(color: palette.levelSoft(meeting.level)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FittedBox(child: Text(dayWord(context, meeting.scheduledAt, now).toUpperCase(), style: AppType.overline.copyWith(fontSize: 11, color: level))),
                  const SizedBox(height: 2),
                  FittedBox(child: Text(hm(meeting.scheduledAt), style: AppType.timer.copyWith(fontSize: 22, height: 1.2, color: palette.textPrimary))),
                  const SizedBox(height: 4),
                  LevelBadge(meeting.level, size: 11),
                ]),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Row(children: [
                      UserAvatar(name: name, userId: chat.partnerId, avatarKey: chat.partnerAvatarKey, size: 26),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(l10n.examWith(meeting.level.code, name), maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.headline.copyWith(color: palette.textPrimary)),
                      ),
                      if (canEnter)
                        FilledButton(style: inlineButton, onPressed: () => enterMeeting(context, ref, meeting), child: Text(l10n.enterRoom))
                      else if (chat.unread > 0)
                        UnreadBadge(key: Key('unread-${chat.chatId}'), count: chat.unread)
                      else if (!needsMe)
                        Icon(AppIcons.caretRight, color: palette.textTertiary, size: 18),
                    ]),
                    if (chat.lastMessage != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        previewText(context, chat.lastMessage, me, name, now),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.subhead.copyWith(
                          color: chat.unread > 0 ? palette.textPrimary : palette.textSecondary,
                          fontWeight: chat.unread > 0 ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(color: color.withValues(alpha: 0.12), shape: const StadiumBorder()),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          child: Text(status, maxLines: 2, style: AppType.footnote.copyWith(color: color, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                    if (needsMe && !canEnter) ...[
                      const SizedBox(height: 10),
                      FilledButton(
                        key: Key('confirm-${meeting.id}'),
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 42), backgroundColor: palette.roleB, foregroundColor: palette.onRole),
                        onPressed: () async {
                          try {
                            await ref.read(agendaRepositoryProvider)!.confirm(meeting.id);
                            refreshAgenda(ref);
                          } catch (e) {
                            if (context.mounted) showError(context, e);
                          }
                        },
                        child: Text(l10n.confirmLabel),
                      ),
                    ],
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}


/// Companions in a row: mutual ones can be invited; the rest show where they stand.
class _CompanionStrip extends ConsumerWidget {
  const _CompanionStrip({required this.companions});
  final List<Companion> companions;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final palette = context.palette;
    final sorted = [...companions]..sort((a, b) => (b.mutual ? 1 : 0).compareTo(a.mutual ? 1 : 0));
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: sorted.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final companion = sorted[i];
          final name = companion.name ?? l10n.deletedUser;
          final (String action, Color color) = companion.mutual
              ? (l10n.inviteLabel, palette.link)
              : (companion.theyAdded ? (l10n.addBack, palette.link) : (l10n.companionPendingShort, palette.textTertiary));
          return SizedBox(
            width: 108,
            child: Tile(
              key: Key('companion-${companion.partnerId}'),
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
              onTap: () => _companionSheet(context, ref, companion),
              child: Column(children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: companion.mutual ? palette.roleA : palette.border, width: 2.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: UserAvatar(name: name, userId: companion.partnerId, avatarKey: companion.avatarKey, size: 46),
                  ),
                ),
                const SizedBox(height: 8),
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(color: palette.textPrimary, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(action, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppType.footnote.copyWith(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
              ]),
            ),
          );
        },
      ),
    );
  }

  /// The actions on one companion: invite, add back, remove.
  Future<void> _companionSheet(BuildContext context, WidgetRef ref, Companion companion) async {
    final l10n = context.l10n;
    final palette = context.palette;
    final name = companion.name ?? l10n.deletedUser;
    final repo = ref.read(agendaRepositoryProvider)!;
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
        refreshAgenda(ref);
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    final choice = await showAppSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  UserAvatar(name: name, userId: companion.partnerId, avatarKey: companion.avatarKey, size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: AppType.title2.copyWith(color: palette.textPrimary)),
                        Text(
                          l10n.examsTogether(companion.sessionsTogether),
                          style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400),
                        ),
                        if (!companion.mutual) Text(companion.theyAdded ? l10n.companionAddedYou : l10n.companionPendingShort, style: AppType.footnote.copyWith(color: palette.link)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (companion.mutual) FilledButton(onPressed: () => Navigator.pop(ctx, 'invite'), child: Text(l10n.inviteLabel)),
              if (companion.theyAdded && !companion.iAdded && companion.lastSessionId != null) FilledButton(onPressed: () => Navigator.pop(ctx, 'add'), child: Text(l10n.addBack)),
              if (companion.iAdded) ...[
                const SizedBox(height: 8),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: palette.danger),
                  onPressed: () => Navigator.pop(ctx, 'remove'),
                  child: Text(l10n.removeCompanion),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'invite':
        await inviteAndOpenChat(context, ref, companion);
      case 'add':
        await run(() => repo.addCompanion(companion.lastSessionId!));
      case 'remove':
        await run(() => repo.removeCompanion(companion.partnerId));
    }
  }
}

