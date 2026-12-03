// Agenda domain: offers, meetings, chat. Pure rules mirrored from SQL
// (svc_offer_*, svc_meeting_*) so the UI never offers what the server rejects.
import '../exam/models.dart';

/// The life of an offer on the board.
enum OfferStatus { open, filled, cancelled, expired }

/// The life of a meeting (CLAUDE.md §8). `noShow` is stored as `no_show`.
enum MeetingStatus { pending, confirmed, cancelled, closed, done, noShow }

/// How a meeting was born: booking a slot of an offer, or inviting a companion (D-046).
enum MeetingOrigin { offer, invite }

/// Parses a `meetings.status` value.
MeetingStatus meetingStatusFrom(String value) => value == 'no_show' ? MeetingStatus.noShow : MeetingStatus.values.byName(value);

/// An offer: a time window and a level in which its creator is free to meet.
class Offer {
  /// An offer as the board or "My proposals" shows it.
  const Offer({
    required this.id,
    required this.creatorId,
    required this.level,
    required this.windowStart,
    required this.windowEnd,
    required this.status,
    this.creatorName,
    this.creatorLanguages = const [],
    this.creatorAvatarKey,
    this.interested = 0,
    this.taken = const [],
  });
  /// The offer id.
  final String id;

  /// Who published it.
  final String creatorId;

  /// The exam level.
  final Level level;

  /// The first possible start time.
  final DateTime windowStart;

  /// When the last meeting must have ended.
  final DateTime windowEnd;

  /// Where it is in its life.
  final OfferStatus status;

  /// The creator's public name (board only).
  final String? creatorName;

  /// The languages the creator speaks (board only).
  final List<String> creatorLanguages;

  /// The R2 key of the creator's photo (board only).
  final String? creatorAvatarKey;

  /// Live bookings of my own offer.
  final int interested;

  /// Board only: start times already booked in this offer (the creator is busy then).
  final List<DateTime> taken;
}

/// A meeting between two people at one exact time.
class Meeting {
  /// A `meetings` row.
  const Meeting({
    required this.id,
    required this.offerId,
    required this.creatorId,
    required this.acceptorId,
    required this.level,
    required this.scheduledAt,
    required this.creatorConfirmed,
    required this.acceptorConfirmed,
    required this.status,
    this.origin = MeetingOrigin.offer,
  });
  /// The meeting id.
  final String id;

  /// The offer it booked; null for an invitation.
  final String? offerId;

  /// Who published the offer (or sent the invitation); null when the account is gone.
  final String? creatorId;

  /// Who booked it (or was invited); null when the account is gone.
  final String? acceptorId;

  /// The exam level.
  final Level level;

  /// When it starts.
  final DateTime scheduledAt;

  /// Whether the creator has confirmed.
  final bool creatorConfirmed;

  /// Whether the acceptor has confirmed.
  final bool acceptorConfirmed;

  /// Where it is in its life.
  final MeetingStatus status;

  /// How it was born.
  final MeetingOrigin origin;

  /// The other participant, from [me]'s side; null when their account is gone.
  String? partnerOf(String me) => me == creatorId ? acceptorId : creatorId;
  /// Whether [user] has confirmed; false for someone outside the meeting.
  bool confirmedBy(String? user) => user == creatorId ? creatorConfirmed : (user == acceptorId ? acceptorConfirmed : false);

  /// Parses a `meetings` row.
  factory Meeting.fromJson(Map<String, dynamic> row) => Meeting(
        id: row['id'] as String,
        offerId: row['offer_id'] as String?,
        creatorId: row['creator_id'] as String?,
        acceptorId: row['acceptor_id'] as String?,
        level: LevelCode.parse(row['level'] as String),
        scheduledAt: DateTime.parse(row['scheduled_at'] as String),
        creatorConfirmed: row['creator_confirmed'] as bool? ?? false,
        acceptorConfirmed: row['acceptor_confirmed'] as bool? ?? false,
        status: meetingStatusFrom(row['status'] as String),
        origin: row['origin'] == 'invite' ? MeetingOrigin.invite : MeetingOrigin.offer,
      );
}

/// One chat message: a user's text or a system notice ([systemCode] with its
/// [systemArgs], rendered through i18n).
class ChatMessage {
  /// A `chat_messages` row.
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.kind,
    required this.createdAt,
    this.body,
    this.systemCode,
    this.systemArgs = const {},
  });
  /// The message id.
  final String id;

  /// Who wrote it; null for a system notice or a deleted account.
  final String? senderId;

  /// `user` or `system`.
  final String kind;

  /// When the server stored it.
  final DateTime createdAt;

  /// The text of a user message.
  final String? body;

  /// The i18n code of a system notice.
  final String? systemCode;

  /// The values the system notice's text needs (a time, a level…).
  final Map<String, dynamic> systemArgs;

  /// Whether this is a system notice rather than a user's text.
  bool get isSystem => kind == 'system';

  /// Parses a `chat_messages` row.
  factory ChatMessage.fromJson(Map<String, dynamic> row) => ChatMessage(
        id: row['id'] as String,
        senderId: row['sender_id'] as String?,
        kind: row['kind'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
        body: row['body'] as String?,
        systemCode: row['system_code'] as String?,
        systemArgs: (row['system_args'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
}

/// A chat as the list shows it: its meeting, the partner and the last message.
class ChatSummary {
  /// One entry of the chat list.
  const ChatSummary({
    required this.chatId,
    required this.meeting,
    required this.partnerId,
    this.partnerName,
    this.partnerLanguages = const [],
    this.partnerAvatarKey,
    this.lastMessage,
    this.unread = 0,
  });

  /// The chat id.
  final String chatId;

  /// The meeting the chat belongs to.
  final Meeting meeting;

  /// The other participant; null when their account is gone.
  final String? partnerId;

  /// Their public name; null when unknown.
  final String? partnerName;

  /// The languages they speak.
  final List<String> partnerLanguages;

  /// The R2 key of their photo.
  final String? partnerAvatarKey;

  /// The newest message; null for an empty chat.
  final ChatMessage? lastMessage;

  /// Messages I have not read yet (not mine; system ones count), at most 100.
  final int unread;
}

/// Someone I finished an exam with. Only mutual companions can invite each other.
class Companion {
  /// A companion as `my_companions` returns it, with their public profile.
  const Companion({
    required this.partnerId,
    required this.iAdded,
    required this.theyAdded,
    this.name,
    this.avatarKey,
    this.languages = const [],
    this.sessionsTogether = 0,
    this.lastSessionId,
  });
  /// Their user id.
  final String partnerId;

  /// Whether I added them.
  final bool iAdded;

  /// Whether they added me.
  final bool theyAdded;

  /// Their public name.
  final String? name;

  /// The R2 key of their photo.
  final String? avatarKey;

  /// The languages they speak.
  final List<String> languages;

  /// How many exams we finished together.
  final int sessionsTogether;

  /// The last exam we finished together: proves we met, to add someone back.
  final String? lastSessionId;

  /// Both have added each other: they can invite each other directly.
  bool get mutual => iAdded && theyAdded;
}

/// Where I stand with the partner of an exam: not added, waiting for them, or companions.
enum CompanionLink { none, waiting, mutual }

/// "My exams": what waits for me, what is coming, and the rest.
class AgendaBuckets {
  /// The three lists of "My exams".
  const AgendaBuckets({required this.needsMe, required this.upcoming, required this.past});

  /// Pending meetings waiting for my confirmation, soonest first.
  final List<ChatSummary> needsMe;

  /// Pending or confirmed meetings still ahead, soonest first.
  final List<ChatSummary> upcoming;

  /// Everything else, newest first.
  final List<ChatSummary> past;

  /// Nothing waits for me and nothing is coming (the past does not count).
  bool get isEmpty => needsMe.isEmpty && upcoming.isEmpty;

  /// Sorts [chats] into the three lists for [me] at [now].
  factory AgendaBuckets.of(List<ChatSummary> chats, String me, DateTime now) {
    final needsMe = <ChatSummary>[], upcoming = <ChatSummary>[], past = <ChatSummary>[];
    for (final chat in chats) {
      final meeting = chat.meeting;
      if (!AgendaRules.isLive(meeting, now)) {
        past.add(chat);
      } else if (meeting.status == MeetingStatus.pending && !meeting.confirmedBy(me) && chat.partnerId != null) {
        needsMe.add(chat);
      } else if (meeting.status == MeetingStatus.pending || meeting.status == MeetingStatus.confirmed) {
        upcoming.add(chat);
      } else {
        past.add(chat);
      }
    }
    int byTime(ChatSummary a, ChatSummary b) => a.meeting.scheduledAt.compareTo(b.meeting.scheduledAt);
    needsMe.sort(byTime);
    upcoming.sort(byTime);
    past.sort((a, b) => byTime(b, a));
    return AgendaBuckets(needsMe: needsMe, upcoming: upcoming, past: past);
  }
}

/// A start time inside an offer: free, clashing with one of my meetings, or
/// already booked by someone else.
enum SlotState { free, busy, taken }

/// The agenda rules, mirrored from SQL so the UI never offers what the server
/// would reject.
abstract final class AgendaRules {
  /// How long a meeting takes; no two of mine may overlap.
  static const meetingBlock = Duration(minutes: 30);

  /// Meetings start on this UTC grid (D-087: quarter hours).
  static const slotStep = Duration(minutes: 15);

  /// Nobody books, invites or moves a meeting to a time closer than this (time
  /// to get ready; private.min_start).
  static const minNotice = Duration(minutes: 10);

  /// The first start a meeting may have at [now].
  static DateTime earliestStart(DateTime now) => now.add(minNotice);

  /// Open offers one user may have at once.
  static const maxOpenOffers = 2;

  /// How far ahead offers and meetings may go.
  static const horizon = Duration(days: 7);

  /// How early "Enter the room" appears.
  static const enterBefore = Duration(minutes: 5);

  /// How late someone may still enter before it is a no-show.
  static const courtesy = Duration(minutes: 10);

  /// An hour after its time a meeting is over whatever its status: it leaves
  /// "Coming up", "Your turn", "My proposals" and the home card. Only the chat stays
  /// (in "Past"). The server closes it too (private.close_stale_meetings).
  static const staleAfter = Duration(hours: 1);
  /// Whether [meeting] still belongs in the lists at [now] (see [staleAfter]).
  static bool isLive(Meeting meeting, DateTime now) =>
      (meeting.status == MeetingStatus.pending || meeting.status == MeetingStatus.confirmed) &&
      now.isBefore(meeting.scheduledAt.add(staleAfter));

  /// The chat stays writable until 2 h after the meeting's time (chat_messages_meeting_alive).
  static const chatAfter = Duration(hours: 2);

  /// The longest chat message, in characters.
  static const maxMessage = 500;

  /// Pending invitations one user may have sent at once.
  static const maxInvites = 3;

  /// B1<->B2, B2<->C1 (board filter only; live matching is exact level).
  static List<Level> adjacent(Level level) => switch (level) {
        Level.b1 => [Level.b2],
        Level.b2 => [Level.b1, Level.c1],
        Level.c1 => [Level.b2],
      };

  /// Whether two meetings starting at [a] and [b] would overlap (each takes a
  /// [meetingBlock]).
  static bool overlaps(DateTime a, DateTime b) => a.isBefore(b.add(meetingBlock)) && b.isBefore(a.add(meetingBlock));

  /// Start times inside a window: every quarter hour on the UTC grid, the whole
  /// 30-min meeting must fit, at least [minNotice] ahead (a time that already
  /// started is gone). `busy` = my confirmed meetings, `taken` = already booked
  /// in this offer (same checks as svc_offer_accept).
  static List<({DateTime at, SlotState state})> slots(DateTime windowStart, DateTime windowEnd, DateTime now, List<DateTime> busy,
      [List<DateTime> taken = const []]) {
    final slots = <({DateTime at, SlotState state})>[];
    final first = earliestStart(now);
    var start = _ceilToStep(windowStart.isAfter(first) ? windowStart : first);
    while (!start.add(meetingBlock).isAfter(windowEnd)) {
      final state = taken.any((booked) => overlaps(booked, start))
          ? SlotState.taken
          : (busy.any((mine) => overlaps(mine, start)) ? SlotState.busy : SlotState.free);
      slots.add((at: start, state: state));
      start = start.add(slotStep);
    }
    return slots;
  }

  /// The time booking an offer suggests: its first free start (D-087; the two
  /// then agree on the final time in the chat). Null when nothing is free.
  static DateTime? firstFree(Offer offer, DateTime now, List<DateTime> busy) {
    for (final slot in slots(offer.windowStart, offer.windowEnd, now, busy, offer.taken)) {
      if (slot.state == SlotState.free) return slot.at;
    }
    return null;
  }

  /// Quarter-hour start times of one local day that are still bookable
  /// (invitations, changing the time).
  static List<DateTime> dayGrid(DateTime localMidnight, DateTime now) => [
        for (var start = _ceilToStep(localMidnight);
            start.isBefore(localMidnight.add(const Duration(days: 1)));
            start = start.add(slotStep))
          if (!start.isBefore(earliestStart(now)) && !start.isAfter(now.add(horizon))) start,
      ];

  /// Whether [time] sits on the quarter-hour UTC grid every meeting uses.
  static bool onGrid(DateTime time) {
    final utc = time.toUtc();
    return utc.second == 0 && utc.millisecond == 0 && utc.minute % 15 == 0;
  }

  /// Can I still write in this chat? (mirrors the RLS policy)
  static bool chatOpen(Meeting meeting, DateTime now) =>
      const {MeetingStatus.pending, MeetingStatus.confirmed, MeetingStatus.done, MeetingStatus.noShow}.contains(meeting.status) &&
      now.isBefore(meeting.scheduledAt.add(chatAfter));

  /// The first quarter hour of the UTC grid at or after [time].
  static DateTime _ceilToStep(DateTime time) {
    final utc = time.toUtc(); // never reinterpret a local wall time as UTC
    var slot = DateTime.utc(utc.year, utc.month, utc.day, utc.hour);
    while (slot.isBefore(utc)) {
      slot = slot.add(slotStep);
    }
    return slot;
  }

  /// The next quarter hour after [now]: the earliest start of a new offer
  /// (D-087), in local time.
  static DateTime nextQuarter(DateTime now) => _ceilToStep(now.add(const Duration(seconds: 1))).toLocal();

  /// "Enter the room": from 5 min before until the end of the 10-min courtesy.
  static bool canEnter(Meeting meeting, DateTime now) =>
      meeting.status == MeetingStatus.confirmed &&
      !now.isBefore(meeting.scheduledAt.subtract(enterBefore)) &&
      !now.isAfter(meeting.scheduledAt.add(courtesy));

  /// How many more offers I may publish with [openOffers] open.
  static int offersLeft(int openOffers) => (maxOpenOffers - openOffers).clamp(0, maxOpenOffers);

  /// Window validity, same as svc_offer_create: [busy] are my confirmed
  /// meetings, and the window needs at least one free time for me.
  static String? offerWindowError(DateTime start, DateTime end, DateTime now, [List<DateTime> busy = const []]) {
    if (end.isBefore(start.add(meetingBlock))) return 'window_too_short';
    if (start.isBefore(now.subtract(const Duration(minutes: 1))) || end.isAfter(now.add(horizon))) return 'window_out_of_range';
    if (!slots(start, end, now, busy).any((slot) => slot.state == SlotState.free)) return 'overlap';
    return null;
  }
}
