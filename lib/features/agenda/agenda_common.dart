// Shared bits of the Agenda and Chat tabs: providers, date/time wording,
// status lines, system-message text, section titles and the "Enter the room"
// and "open a chat" actions.
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/l10n/errors.dart';

export '../../core/l10n/errors.dart' show showError;
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/theming/tokens.dart';
import '../../core/ui/kit.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/profile/public_profiles.dart';
import '../../domain/agenda/agenda.dart';

/// My open offers (empty offline).
final myOffersProvider = FutureProvider.autoDispose<List<Offer>>((ref) async {
  return await ref.watch(agendaRepositoryProvider)?.myOffers() ?? const [];
});

/// My chats, newest first (empty offline). Invalidate it after any change to a meeting.
final chatsProvider = FutureProvider.autoDispose<List<ChatSummary>>((ref) async {
  return await ref.watch(agendaRepositoryProvider)?.chats() ?? const [];
});

/// One chat's summary. Opened from the Agenda list it is already loaded, so
/// no second read and no skeleton; a deep link or a push reads it.
final chatSummaryProvider = FutureProvider.autoDispose.family<ChatSummary?, String>((ref, chatId) async {
  // Only if the list is alive: reading it otherwise would start (and throw
  // away) a full chats() load, e.g. when the chat opens from a push.
  // Watched, not read: a refresh of the list (a deleted partner) reaches the open chat.
  final known = ref.read(chatsProvider.exists) ? ref.watch(chatsProvider).value?.where((chat) => chat.chatId == chatId).firstOrNull : null;
  if (known != null) return known;
  final list = await ref.watch(agendaRepositoryProvider)?.chats(chatId: chatId) ?? const [];
  return list.firstOrNull;
});

/// My meetings (empty offline).
final myMeetingsProvider = FutureProvider.autoDispose<List<Meeting>>((ref) async {
  return await ref.watch(agendaRepositoryProvider)?.myMeetings() ?? const [];
});

/// The start times of my confirmed meetings: what a new booking or invitation
/// must not overlap. Empty while they load.
final myBusyTimesProvider = Provider.autoDispose<List<DateTime>>(
  (ref) => [for (final meeting in ref.watch(myMeetingsProvider).value ?? const <Meeting>[]) meeting.scheduledAt],
);

/// My companions (empty offline).
final companionsProvider = FutureProvider.autoDispose<List<Companion>>((ref) async {
  return await ref.watch(agendaRepositoryProvider)?.companions() ?? const [];
});

/// The public profile of [userId]. Widgets that rebuild on a clock (the
/// next-meeting card) must not re-read it, so it stays alive for
/// [publicProfileTtl] after the last listener leaves: going back and forth
/// between screens reuses it (the read itself goes through publicProfileCache).
final publicProfileProvider = FutureProvider.autoDispose.family<PublicProfile?, String>((ref, userId) async {
  final link = ref.keepAlive();
  Timer? expiry;
  ref.onCancel(() => expiry = Timer(publicProfileTtl, link.close));
  ref.onResume(() => expiry?.cancel());
  ref.onDispose(() => expiry?.cancel());
  return ref.watch(agendaRepositoryProvider)?.profile(userId);
});

/// Keeps the agenda lists fresh while a screen shows them: a change to any
/// of my meetings made on the other phone re-reads them.
final agendaLiveProvider = Provider.autoDispose<void>((ref) {
  final repo = ref.watch(agendaRepositoryProvider);
  if (repo == null) return;
  final sub = repo.watchMyMeetings().listen((_) {
    ref.invalidate(myOffersProvider);
    ref.invalidate(chatsProvider);
    ref.invalidate(myMeetingsProvider);
  });
  ref.onDispose(sub.cancel);
});

/// Every agenda list after a write: cheap, and the lists are small.
void refreshAgenda(WidgetRef ref) {
  ref.invalidate(myOffersProvider);
  ref.invalidate(chatsProvider);
  ref.invalidate(myMeetingsProvider);
  ref.invalidate(companionsProvider);
}

/// Test seam for "now" (minute-level wording, the enter window).
final agendaClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// How often minute-level wording ("starts in 4 min") is refreshed.
const agendaTickEvery = Duration(seconds: 15);

/// Rebuilds whoever watches it every [agendaTickEvery], so "starts in 4 min"
/// and the enter button move with the clock without any other change.
final agendaTickProvider = StreamProvider.autoDispose<int>(
  (ref) => Stream.periodic(agendaTickEvery, (i) => i),
);

/// [time] as a local 24-hour time, `18:30`.
String hm(DateTime time) => DateFormat.Hm().format(time.toLocal());

/// Local midnight of the day [time] falls on.
DateTime localDay(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// "Today" / "Tomorrow" / "Thu 16".
String dayWord(BuildContext context, DateTime time, DateTime now) {
  final l10n = context.l10n;
  final diff = localDay(time).difference(localDay(now)).inDays;
  if (diff == 0) return l10n.todayLabel;
  if (diff == 1) return l10n.tomorrowLabel;
  final label = DateFormat('EEE d', Localizations.localeOf(context).toLanguageTag()).format(time.toLocal());
  return label[0].toUpperCase() + label.substring(1).replaceAll('.', '');
}

/// "Hoy · 18:00–21:00"
String windowText(BuildContext context, DateTime start, DateTime end, DateTime now) =>
    '${dayWord(context, start, now)} · ${hm(start)}–${hm(end)}';

/// "Tomorrow · 18:30"
String whenText(BuildContext context, DateTime time, DateTime now) => '${dayWord(context, time, now)} · ${hm(time)}';

/// The status line under a chat ("Hoy 19:00 · C1 · Confirmada ✓✓").
String meetingStatusText(BuildContext context, Meeting meeting, String me, String partnerName) {
  final l10n = context.l10n;
  return switch (meeting.status) {
    MeetingStatus.confirmed => l10n.statusConfirmed,
    MeetingStatus.pending => meeting.confirmedBy(me) ? l10n.statusAwaitingPartner(partnerName) : l10n.statusAwaitingYou,
    MeetingStatus.closed => l10n.statusClosed,
    MeetingStatus.cancelled => l10n.statusCancelled,
    MeetingStatus.done => l10n.statusDone,
    MeetingStatus.noShow => l10n.statusNoShow,
  };
}

/// System messages are stored as codes + args and worded here (ES/EN).
String systemText(BuildContext context, ChatMessage msg, String me, String partnerName, DateTime now) {
  final l10n = context.l10n;
  final by = msg.systemArgs['by'] as String? ?? msg.systemArgs['user'] as String?;
  final mine = by == me;
  final at = msg.systemArgs['scheduled_at'] is String ? DateTime.tryParse(msg.systemArgs['scheduled_at'] as String) : null;
  final when = at == null ? '' : whenText(context, at, now);
  return switch (msg.systemCode) {
    // 'meeting_proposed' = acceptances before direct booking (D-046).
    'meeting_booked' || 'meeting_proposed' => mine ? l10n.sysBookedByMe(when) : l10n.sysBooked(partnerName, when),
    'meeting_invited' => mine ? l10n.sysInvitedByMe(when) : l10n.sysInvited(partnerName, when),
    'meeting_modified' => mine ? l10n.sysModifiedByMe(when) : l10n.sysModified(partnerName, when),
    'meeting_confirmed_by' => mine ? l10n.sysConfirmedByMe : l10n.sysConfirmedBy(partnerName),
    'meeting_confirmed' => l10n.sysConfirmed,
    'meeting_partner_overlap' => l10n.sysPartnerOverlap(partnerName),
    'meeting_unavailable' => l10n.sysUnavailable,
    'meeting_cancelled' => mine ? l10n.sysCancelledByMe : l10n.sysCancelled(partnerName),
    'meeting_expired' => l10n.sysExpired,
    'partner_deleted_account' => l10n.sysPartnerDeleted,
    _ => l10n.sysUpdate,
  };
}

/// Text preview of any message for the chat list.
String previewText(BuildContext context, ChatMessage? msg, String me, String partnerName, DateTime now) {
  if (msg == null) return '';
  return msg.isSystem ? systemText(context, msg, me, partnerName, now) : (msg.body ?? '');
}

/// RFC 4122 v4, for chat `client_id` (idempotent resend).
String newClientId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// The theme makes buttons full width; inside a Row they need a finite size.
final inlineButton = ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(0, 40)));

/// "Enter the room": the server creates (or returns) the meeting's session.
///
/// [now] skips the time window (debug builds, D-029). Navigates to the
/// session; a failure is shown as a snackbar.
Future<void> enterMeeting(BuildContext context, WidgetRef ref, Meeting meeting, {bool now = false}) async {
  final repo = ref.read(agendaRepositoryProvider);
  if (repo == null) return;
  try {
    final version = (await ref.read(contentIndexProvider.future)).version;
    final id = now ? await repo.enterNow(meeting.id, version) : await repo.enter(meeting.id, version);
    if (context.mounted) context.go('/session/$id');
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

/// Selectable pill used by the filters and the create sheet.
class Pill extends StatelessWidget {
  const Pill({super.key, required this.label, required this.selected, required this.onTap, this.enabled = true});
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: enabled ? (_) => onTap() : null,
      selectedColor: palette.brand,
      labelStyle: TextStyle(color: selected ? palette.onBrand : palette.textPrimary, fontWeight: FontWeight.w600),
      showCheckmark: false,
    );
  }
}

/// Opens the chat [chatId] and refreshes the lists when the user comes back.
Future<void> openChat(BuildContext context, WidgetRef ref, String chatId) async {
  await context.push('/chat/$chatId');
  refreshAgenda(ref);
}

/// A section title: an icon in a soft disc, the label, and an optional count.
class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.icon, required this.title, required this.color, this.count});
  final IconData icon;
  final String title;
  final Color color;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      child: Row(children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.14), shape: BoxShape.circle),
          child: Icon(icon, size: 15, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(child: Overline(title, color: palette.textPrimary)),
        if (count != null)
          DecoratedBox(
            decoration: ShapeDecoration(color: color, shape: const StadiumBorder()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              // Light role colours (dark theme) carry black text, deep ones white.
              child: Text('$count',
                  style: AppType.footnote.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : Colors.black)),
            ),
          ),
      ]),
    );
  }
}


/// Unread messages over all my chats: the Chat tab's badge (D-085).
final unreadTotalProvider = Provider.autoDispose<int>((ref) {
  final chats = ref.watch(chatsProvider).value ?? const <ChatSummary>[];
  return chats.fold(0, (sum, chat) => sum + chat.unread);
});

/// The round count on an unread chat (and on the Chat tab): "3", "99+".
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count, this.size = 22});
  final int count;
  final double size;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final text = count > 99 ? '99+' : '$count';
    return Semantics(
      label: context.l10n.unreadMessages(count),
      excludeSemantics: true,
      child: Container(
        constraints: BoxConstraints(minWidth: size, minHeight: size),
        padding: EdgeInsets.symmetric(horizontal: size * 0.28),
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: palette.danger, shape: const StadiumBorder()),
        child: Text(text,
            style: AppType.footnote.copyWith(fontSize: size * 0.55, height: 1, fontWeight: FontWeight.w700, color: palette.onDanger, fontFeatures: const [FontFeature.tabularFigures()])),
      ),
    );
  }
}
