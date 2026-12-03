// Chat with the pinned meeting card (D-046). Card and messages are live
// (Realtime); card actions go through meeting-actions, messages are inserted
// directly (RLS checks sender, participation and that the meeting is still
// alive: the chat closes 2 h after its time).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/app_sheet.dart';
import '../../core/ui/kit.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/ui_sounds.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../onboarding/onboarding_screen.dart' show languageName;
import '../profile/avatar/user_avatar.dart';
import '../../data/safety/safety_repository.dart';
import '../safety/safety_sheet.dart';
import 'agenda_common.dart';
import 'invite_sheet.dart' show SlotPicker;

final _meetingProvider = StreamProvider.autoDispose.family<Meeting, String>(
  (ref, meetingId) => ref.watch(agendaRepositoryProvider)!.watchMeeting(meetingId),
);

final _messagesProvider = StreamProvider.autoDispose.family<List<ChatMessage>, String>(
  (ref, chatId) => ref.watch(agendaRepositoryProvider)!.watchMessages(chatId),
);

/// One chat and its pinned meeting card (see the file header).
class ChatScreen extends ConsumerWidget {
  const ChatScreen({super.key, required this.chatId});
  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final chat = ref.watch(chatSummaryProvider(chatId));
    return chat.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: Padding(padding: const EdgeInsets.all(AppSpace.screen), child: SkeletonList(label: l10n.loadingLabel, count: 2)),
      ),
      error: (_, _) => Scaffold(appBar: AppBar(), body: Center(child: Text(l10n.errorGeneric))),
      data: (summary) => summary == null
          ? Scaffold(appBar: AppBar(), body: Center(child: Text(l10n.errorGeneric)))
          : _ChatView(summary: summary),
    );
  }
}

class _ChatView extends ConsumerStatefulWidget {
  const _ChatView({required this.summary});
  final ChatSummary summary;
  @override
  ConsumerState<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_ChatView> {
  final _text = TextEditingController();
  bool _sending = false;
  late final ProviderContainer _container;

  @override
  void initState() {
    super.initState();
    // Kept for dispose, where `ref` can no longer be used.
    _container = ProviderScope.containerOf(context, listen: false);
    _markRead();
  }

  @override
  void dispose() {
    _text.dispose();
    // Leaving: read up to here, then the Chat tab's badges (D-085).
    final container = _container;
    unawaited(container.read(agendaRepositoryProvider)?.markRead(widget.summary.chatId).then((_) => container.invalidate(chatsProvider)));
    super.dispose();
  }

  /// Marks the chat read up to now (on opening and whenever a message arrives).
  void _markRead() => unawaited(_container.read(agendaRepositoryProvider)?.markRead(widget.summary.chatId));

  /// Sends the typed text. The client id makes a retry idempotent; a failure
  /// is shown as a snackbar.
  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ref.read(agendaRepositoryProvider)!.send(widget.summary.chatId, body, newClientId());
      ref.read(uiSoundsProvider).play(UiSound.sent);
      _text.clear();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final summary = widget.summary;
    final me = ref.watch(agendaRepositoryProvider)!.me;
    ref.watch(agendaTickProvider);
    final now = ref.watch(agendaClockProvider)();
    final name = summary.partnerName ?? l10n.deletedUser;
    final meeting = ref.watch(_meetingProvider(summary.meeting.id)).value ?? summary.meeting;
    final messages = ref.watch(_messagesProvider(summary.chatId));
    // A message that arrives while the chat is open is read already.
    ref.listen(_messagesProvider(summary.chatId), (_, _) => _markRead());
    final canWrite = summary.partnerId != null && AgendaRules.chatOpen(meeting, now);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        actions: [
          if (summary.partnerId != null && ref.watch(safetyRepositoryProvider) != null)
            IconButton(
              key: const Key('chat-report'),
              tooltip: l10n.reportOrBlock,
              icon: const Icon(AppIcons.report),
              onPressed: () async {
                final blocked = await showSafetySheet(context, userId: summary.partnerId!, name: name, where: ReportContext.chat, chatId: summary.chatId);
                if (blocked && context.mounted) {
                  refreshAgenda(ref);
                  context.pop();
                }
              },
            ),
        ],
        title: Row(children: [
          UserAvatar(name: name, userId: summary.partnerId, avatarKey: summary.partnerAvatarKey, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: AppType.headline.copyWith(color: palette.textPrimary)),
              if (summary.partnerLanguages.isNotEmpty)
                Text(l10n.speaksLangs(summary.partnerLanguages.map((e) => languageName(l10n, e)).join(', ')),
                    style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
            ]),
          ),
        ]),
      ),
      body: Column(children: [
        MeetingCard(meeting: meeting, me: me, partnerName: name, now: now),
        Expanded(
          child: messages.when(
            loading: () => Padding(padding: const EdgeInsets.all(AppSpace.screen), child: SkeletonList(label: l10n.loadingLabel, count: 2)),
            error: (_, _) => Center(child: Text(l10n.errorGeneric)),
            data: (list) => ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(12),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final message = list[list.length - 1 - i];
                if (message.isSystem) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(systemText(context, message, me, name, now),
                        textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textTertiary)),
                  );
                }
                final mine = message.senderId == me;
                return Align(
                  alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
                    decoration: BoxDecoration(
                      color: mine ? palette.brand : palette.surfaceMuted,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(18),
                        topRight: const Radius.circular(18),
                        bottomLeft: Radius.circular(mine ? 18 : 6),
                        bottomRight: Radius.circular(mine ? 6 : 18),
                      ),
                    ),
                    child: Text(message.body ?? '', style: AppType.body.copyWith(color: mine ? palette.onBrand : palette.textPrimary)),
                  ),
                );
              },
            ),
          ),
        ),
        if (!canWrite)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Text(l10n.chatClosed, textAlign: TextAlign.center, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
            ),
          ),
        if (canWrite)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 8, 8),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    maxLength: AgendaRules.maxMessage,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: l10n.messageHint,
                      counterText: '',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide(color: palette.brand, width: 1.5)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                RoundIconButton(
                  tooltip: l10n.sendLabel,
                  onPressed: _sending ? null : _send,
                  icon: AppIcons.send,
                  background: palette.brand,
                  color: palette.onBrand,
                ),
              ]),
            ),
          ),
      ]),
    );
  }
}

/// The pinned card (D-087): only day, time, level and the two ticks. Tapping it
/// opens [MeetingDetails] with every action (confirm, change the time, cancel,
/// enter the room).
class MeetingCard extends StatelessWidget {
  const MeetingCard({super.key, required this.meeting, required this.me, required this.partnerName, required this.now});
  final Meeting meeting;
  final String me;
  final String partnerName;
  final DateTime now;

  /// Opens the details sheet; it follows the meeting live.
  void _open(BuildContext context) => showAppSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => Consumer(builder: (context, ref, _) {
          ref.watch(agendaTickProvider);
          final live = ref.watch(_meetingProvider(meeting.id)).value ?? meeting;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: MeetingDetails(meeting: live, me: me, partnerName: partnerName, now: ref.watch(agendaClockProvider)()),
            ),
          );
        }),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final at = meeting.scheduledAt.toLocal();
    final partner = meeting.partnerOf(me);
    final ticks = (meeting.confirmedBy(me) ? 1 : 0) + (partner != null && meeting.confirmedBy(partner) ? 1 : 0);
    final live = meeting.status == MeetingStatus.pending || meeting.status == MeetingStatus.confirmed;
    final tickColor = meeting.status == MeetingStatus.confirmed ? palette.success : palette.textTertiary;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Semantics(
        button: true,
        label: '${whenText(context, meeting.scheduledAt, now)} · ${meeting.level.code} · ${meetingStatusText(context, meeting, me, partnerName)}',
        hint: l10n.meetingCardHint,
        excludeSemantics: true,
        child: Pressable(
          key: const Key('meeting-card'),
          semanticButton: false,
          pressedScale: 0.98,
          onTap: () => _open(context),
          child: Tile(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 10, 10),
            child: Row(children: [
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(color: palette.surfaceMuted, borderRadius: BorderRadius.circular(AppRadii.input)),
                child: Text(DateFormat('EEE d', locale).format(at).replaceAll('.', '').toUpperCase(),
                    textAlign: TextAlign.center, style: AppType.overline.copyWith(fontSize: 11, color: palette.roleB)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${hm(meeting.scheduledAt)} · ${meeting.level.code}',
                    style: AppType.headline.copyWith(color: palette.textPrimary, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
              if (live)
                Icon(ticks == 2 ? Icons.done_all_rounded : Icons.done_rounded,
                    key: Key('meeting-ticks-$ticks'), size: 22, color: ticks == 0 ? palette.textTertiary : tickColor),
              const SizedBox(width: 6),
              Icon(AppIcons.caretRight, size: 16, color: palette.textTertiary),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Everything about the meeting: date, time, level, ✓/○ per person and the actions.
class MeetingDetails extends ConsumerStatefulWidget {
  const MeetingDetails({super.key, required this.meeting, required this.me, required this.partnerName, required this.now});
  final Meeting meeting;
  final String me;
  final String partnerName;
  final DateTime now;
  @override
  ConsumerState<MeetingDetails> createState() => _MeetingDetailsState();
}

class _MeetingDetailsState extends ConsumerState<MeetingDetails> {
  bool _busy = false;

  /// Runs one card [action], then refreshes the lists; a failure is shown as a snackbar.
  Future<void> _run(Future<void> Function(AgendaRepository repo) action) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(agendaRepositoryProvider)!);
      refreshAgenda(ref);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks for confirmation, then cancels the meeting.
  Future<void> _cancel() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.cancelMeetingTitle),
        content: Text(l10n.cancelMeetingBody(widget.partnerName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.keepMeeting)),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.cancelLabel)),
        ],
      ),
    );
    if (ok != true) return;
    await _run((repo) => repo.cancel(widget.meeting.id));
    if (mounted) await Navigator.of(context).maybePop();
  }

  /// Lets the user pick a new time, then moves the meeting (the partner confirms again).
  Future<void> _modify() async {
    final window = widget.meeting.offerId == null ? null : await ref.read(agendaRepositoryProvider)!.meetingWindow(widget.meeting.id);
    if (!mounted) return;
    final at = await showAppSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ModifySheet(meeting: widget.meeting, now: widget.now, window: window),
    );
    if (at != null) await _run((repo) => repo.modify(widget.meeting.id, at, widget.meeting.level));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    final meeting = widget.meeting;
    final me = widget.me;
    final partner = meeting.partnerOf(me);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final at = meeting.scheduledAt.toLocal();
    final pending = meeting.status == MeetingStatus.pending;
    final confirmed = meeting.status == MeetingStatus.confirmed;
    final iConfirmed = meeting.confirmedBy(me);
    final partnerConfirmed = partner != null && meeting.confirmedBy(partner);
    final canEnter = AgendaRules.canEnter(meeting, widget.now);
    // Proposed -> partner -> me: a dot per step, filled when done.
    Widget step(bool done, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? palette.success : Colors.transparent,
              border: Border.all(color: done ? palette.success : palette.textTertiary, width: 1.5),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(done ? '$label ✓' : label,
                overflow: TextOverflow.ellipsis,
                style: AppType.footnote.copyWith(color: done ? palette.success : palette.textSecondary, fontWeight: FontWeight.w600)),
          ),
        ]);
    Widget line() => Expanded(child: Container(height: 1.5, margin: const EdgeInsets.symmetric(horizontal: 6), color: palette.border));
    final Widget primary = switch (meeting.status) {
      MeetingStatus.pending when !iConfirmed => FilledButton(
          key: const Key('card-confirm'),
          onPressed: _busy ? null : () => _run((repo) => repo.confirm(meeting.id)),
          child: Text(l10n.confirmLabel),
        ),
      MeetingStatus.pending => FilledButton(onPressed: null, child: Text(l10n.statusAwaitingPartner(widget.partnerName))),
      MeetingStatus.confirmed when canEnter => FilledButton(onPressed: () => enterMeeting(context, ref, meeting), child: Text(l10n.enterRoom)),
      _ => const SizedBox.shrink(),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Container(
              width: 68,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(color: palette.surfaceMuted, borderRadius: BorderRadius.circular(AppRadii.input)),
              child: Column(children: [
                Text(DateFormat('EEE d', locale).format(at).replaceAll('.', '').toUpperCase(),
                    style: AppType.overline.copyWith(fontSize: 11, color: palette.roleB)),
                Text(hm(meeting.scheduledAt), style: AppType.timer.copyWith(fontSize: 17, height: 1.3, color: palette.textPrimary)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${whenText(context, meeting.scheduledAt, widget.now)} · ${meeting.level.code}', style: AppType.headline.copyWith(color: palette.textPrimary)),
                if (!pending) ...[
                  const SizedBox(height: 8),
                  Text(meetingStatusText(context, meeting, me, widget.partnerName),
                      style: AppType.footnote.copyWith(color: confirmed ? palette.success : palette.textSecondary)),
                ],
              ]),
            ),
          ]),
          if (pending) ...[
            const SizedBox(height: 14),
            Row(children: [
              step(true, l10n.stepProposed),
              line(),
              Flexible(child: step(partnerConfirmed, widget.partnerName)),
              line(),
              step(iConfirmed, l10n.you),
            ]),
          ],
          if (pending || (confirmed && canEnter)) ...[const SizedBox(height: 12), primary],
          if (confirmed && !canEnter)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l10n.roomOpensBefore, style: AppType.footnote.copyWith(color: palette.textSecondary, fontWeight: FontWeight.w400)),
            ),
          if ((pending || confirmed) && partner != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              // Secondary actions as plain links: they must not compete with the main one.
              child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                TextButton(key: const Key('card-modify'), onPressed: _busy ? null : _modify, child: Text(l10n.modifyLabel)),
                Text('·', style: TextStyle(color: palette.textTertiary)),
                TextButton(
                  key: const Key('card-cancel'),
                  style: TextButton.styleFrom(foregroundColor: palette.textSecondary),
                  onPressed: _busy ? null : _cancel,
                  child: Text(l10n.cancelLabel),
                ),
              ]),
            ),
          if (kDebugMode && (pending || confirmed))
            // Debug builds only (never in a release): skip the 5-minute wait.
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: palette.textTertiary),
              onPressed: () => enterMeeting(context, ref, meeting, now: true),
              icon: const Icon(Icons.bolt),
              label: Text(l10n.debugEnterNow),
            ),
        ]);
  }
}

/// "Suggest another time": the same quarter-hour grid as booking, inside the
/// offer's [window] when it came from one (the server refuses others).
class _ModifySheet extends ConsumerStatefulWidget {
  const _ModifySheet({required this.meeting, required this.now, this.window});
  final Meeting meeting;
  final DateTime now;
  final ({DateTime start, DateTime end})? window;
  @override
  ConsumerState<_ModifySheet> createState() => _ModifySheetState();
}

class _ModifySheetState extends ConsumerState<_ModifySheet> {
  DateTime? _at;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final palette = context.palette;
    // The meeting being moved does not block its own new time (by id: another
    // meeting at the same instant still does).
    final busy = [
      for (final meeting in ref.watch(myMeetingsProvider).value ?? const <Meeting>[])
        if (meeting.id != widget.meeting.id) meeting.scheduledAt,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(l10n.modifyTitle, style: AppType.title2.copyWith(color: palette.textPrimary)),
          const SizedBox(height: 12),
          SlotPicker(now: widget.now, busy: busy, window: widget.window, value: _at, onChanged: (time) => setState(() => _at = time)),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('modify-save'),
            onPressed: _at == null ? null : () => Navigator.pop(context, _at),
            child: Text(l10n.saveLabel),
          ),
        ]),
      ),
    );
  }
}
