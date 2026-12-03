// Agenda data: reads through RLS (+ private Realtime for the chat), every write except
// sending a chat message goes through `meeting-actions` (CLAUDE.md §8).
// Companions use their own RPCs (companion_add/remove, my_companions), which
// only ever touch rows of the caller (D-046).
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/account/account.dart';
import '../../domain/agenda/agenda.dart';
import '../../domain/exam/models.dart';
import '../realtime/private_watch.dart';
import '../profile/public_profiles.dart';
import '../remote/server_calls.dart';

/// Messages a chat shows: the newest ones (see [AgendaRepository.watchMessages]).
const chatPageSize = 200;

/// The Agenda (CLAUDE.md §8, D-046): offers, meetings, chats and companions.
/// Writes that change a meeting go through `meeting-actions`; the server checks
/// every rule. Failures are thrown as [AppFailure] with the server's code.
abstract class AgendaRepository {
  /// The signed-in user's id.
  String get me;
  /// My open offers.
  Future<List<Offer>> myOffers();
  /// Other people's open offers at [levels], with each one's taken slots, soonest first.
  Future<List<Offer>> board(List<Level> levels);
  /// My chats with the partner's profile, the last message and how many
  /// messages I have not read (D-085), newest first.
  /// With [chatId], only that chat (an empty list when it is not mine).
  Future<List<ChatSummary>> chats({String? chatId});
  /// Marks [chatId] read up to now (the Chat tab's badges, D-085).
  Future<void> markRead(String chatId);
  /// My meetings that are still relevant (pending, confirmed, or recently over).
  Future<List<Meeting>> myMeetings();
  /// One meeting, live: emits it now and again on every change.
  Stream<Meeting> watchMeeting(String meetingId);
  /// The newest [chatPageSize] messages of a chat, oldest first, live.
  Stream<List<ChatMessage>> watchMessages(String chatId);
  /// Ticks whenever one of my meetings changes (the partner cancels, moves or
  /// books) or one of my chats gets a message (the unread badges).
  Stream<void> watchMyMeetings();
  /// Sends a text message. [clientId] makes a retry idempotent: the server keeps
  /// one message per client id. Throws an [AppFailure] `send_failed`.
  Future<void> send(String chatId, String body, String clientId);
  /// Someone's public profile, or null when the account is gone.
  Future<PublicProfile?> profile(String userId);

  /// Publishes an offer for [level] between [start] and [end]; returns its id.
  Future<String> createOffer(Level level, DateTime start, DateTime end);
  /// Withdraws one of my offers.
  Future<void> cancelOffer(String offerId);
  /// Books a slot of someone's offer: the meeting is born confirmed (D-046).
  Future<({String meetingId, String chatId})> accept(String offerId, DateTime at);

  /// Invites a mutual companion; they confirm with one tap.
  Future<({String meetingId, String chatId})> invite(String partnerId, DateTime at, Level level);
  /// Moves a meeting to [at] and/or changes its [level]. It goes back to pending
  /// with my tick; the partner confirms again.
  Future<void> modify(String meetingId, DateTime at, Level level);
  /// The window of the offer a meeting booked: its new time must stay inside
  /// (D-087). Null for an invitation, or when it cannot be read.
  Future<({DateTime start, DateTime end})?> meetingWindow(String meetingId);
  /// Confirms a pending meeting; returns its new status.
  Future<String> confirm(String meetingId);
  /// Cancels a meeting (either participant may).
  Future<void> cancel(String meetingId);
  /// Enters the room of a confirmed meeting; returns the exam session id. The
  /// server creates the session the first time and returns the same one after.
  Future<String> enter(String meetingId, int contentVersion);

  /// Debug builds only: open a room now, skipping the time window (D-029).
  Future<String> enterNow(String meetingId, int contentVersion);

  /// My companions (D-046), with the exams we did together.
  Future<List<Companion>> companions();

  /// Adds the partner of a session that reached the feedback.
  Future<void> addCompanion(String sessionId);
  /// Removes [userId] from my companions (my side only).
  Future<void> removeCompanion(String userId);
}

/// [AgendaRepository] on Supabase.
class SupabaseAgendaRepository implements AgendaRepository {
  /// The repository on [_client].
  SupabaseAgendaRepository(this._client);
  final sb.SupabaseClient _client;

  @override
  String get me => _client.auth.currentUser!.id;

  /// Calls `meeting-actions` with [body]; throws an [AppFailure] with its code.
  Future<Map<String, dynamic>> _call(Map<String, Object?> body) => invokeFunction(_client, 'meeting-actions', body);

  /// The public profiles of [ids] in one read.
  Future<Map<String, PublicProfile>> _profiles(Iterable<String?> ids) => fetchPublicProfiles(_client, ids);

  /// Builds an [Offer] from a `meeting_offers` [row] plus what other reads
  /// added: the [creator]'s profile, how many booked it ([interested]) and
  /// the slots already [taken].
  Offer _offer(Map<String, dynamic> row, {PublicProfile? creator, int interested = 0, List<DateTime> taken = const []}) => Offer(
        id: row['id'] as String,
        creatorId: row['creator_id'] as String,
        level: LevelCode.parse(row['level'] as String),
        windowStart: DateTime.parse(row['window_start'] as String),
        windowEnd: DateTime.parse(row['window_end'] as String),
        status: OfferStatus.values.byName(row['status'] as String),
        creatorName: creator?.username,
        creatorAvatarKey: creator?.avatarKey,
        creatorLanguages: creator?.languages ?? const [],
        interested: interested,
        taken: taken,
      );

  @override
  Future<List<Offer>> myOffers() async {
    final rows = await _client
        .from('meeting_offers')
        .select('id, creator_id, level, window_start, window_end, status')
        .eq('creator_id', me)
        .eq('status', 'open')
        .gt('window_end', isoUtc(DateTime.now()))
        .order('window_start');
    if (rows.isEmpty) return const [];
    // The creator is a participant of every booking, so RLS lets us count them.
    final bookings = await _client
        .from('meetings')
        .select('offer_id')
        .inFilter('offer_id', [for (final row in rows) row['id'] as String])
        .inFilter('status', ['pending', 'confirmed']);
    final counts = <String, int>{};
    for (final booking in bookings) {
      counts.update(booking['offer_id'] as String, (count) => count + 1, ifAbsent: () => 1);
    }
    return [for (final row in rows) _offer(row, interested: counts[row['id']] ?? 0)];
  }

  @override
  Future<List<Offer>> board(List<Level> levels) async {
    final rows = await _client
        .from('meeting_offers')
        .select('id, creator_id, level, window_start, window_end, status')
        .eq('status', 'open')
        .neq('creator_id', me)
        .inFilter('level', [for (final level in levels) level.code])
        .gt('window_end', isoUtc(DateTime.now()))
        .order('window_start')
        .limit(100);
    if (rows.isEmpty) return const [];
    // Creators and booked slots are independent reads: in parallel.
    // Booked slots: only times come back, never who booked them.
    final (people, slots) = await bothAtOnce(
      _profiles(rows.map((row) => row['creator_id'] as String)),
      rpcRows(_client, 'offer_taken_slots', {'p_offers': [for (final row in rows) row['id'] as String]}),
    );
    final taken = <String, List<DateTime>>{};
    for (final slot in slots) {
      taken.putIfAbsent(slot['offer_id'] as String, () => []).add(DateTime.parse(slot['scheduled_at'] as String));
    }
    // An offer whose creator has no public profile (deleted account) is not shown.
    return [
      for (final row in rows)
        if (people[row['creator_id']] case final PublicProfile creator)
          _offer(row, creator: creator, taken: taken[row['id']] ?? const []),
    ];
  }

  static const _meetingCols = 'id, offer_id, creator_id, acceptor_id, level, scheduled_at, creator_confirmed, acceptor_confirmed, status, origin';

  @override
  Future<List<ChatSummary>> chats({String? chatId}) async {
    var query = _client.from('chats').select('id, meeting_id, user_a, user_b, last_message_at, meetings($_meetingCols)');
    if (chatId != null) query = query.eq('id', chatId);
    final rows = await query.order('last_message_at', ascending: false).limit(100);
    if (rows.isEmpty) return const [];
    final meetings = {for (final row in rows) row['id'] as String: Meeting.fromJson((row['meetings'] as Map).cast<String, dynamic>())};
    // Partners, last messages and unread counts are independent reads: in
    // parallel. The RPCs return one row per chat instead of up to 400 messages.
    final ids = meetings.keys.toList();
    final (people, (lastRows, unreadRows)) = await bothAtOnce(
      _profiles(meetings.values.map((meeting) => meeting.partnerOf(me))),
      bothAtOnce(rpcRows(_client, 'chat_last_messages', {'p_chats': ids}), _unreadRows(ids)),
    );
    final lastMessages = {for (final message in lastRows) message['chat_id'] as String: ChatMessage.fromJson(message)};
    final unread = {for (final row in unreadRows) row['chat_id'] as String: (row['unread'] as num).toInt()};
    return [
      for (final row in rows) _chatSummary(row['id'] as String, meetings[row['id']]!, people, lastMessages, unread[row['id']] ?? 0),
    ];
  }

  /// One entry of the chat list: the chat's [meeting], the partner's public
  /// profile out of [people] and its newest message out of [lastMessages].
  ChatSummary _chatSummary(
    String chatId,
    Meeting meeting,
    Map<String, PublicProfile> people,
    Map<String, ChatMessage> lastMessages,
    int unread,
  ) {
    final partnerId = meeting.partnerOf(me);
    final partner = people[partnerId];
    return ChatSummary(
      chatId: chatId,
      meeting: meeting,
      partnerId: partnerId,
      partnerName: partner?.username,
      partnerLanguages: partner?.languages ?? const [],
      partnerAvatarKey: partner?.avatarKey,
      lastMessage: lastMessages[chatId],
      unread: unread,
    );
  }

  /// Unread counts per chat. Badges are a nicety: when the read fails the chats
  /// still show, without them.
  Future<List<Map<String, dynamic>>> _unreadRows(List<String> chatIds) async {
    try {
      return await rpcRows(_client, 'chat_unread_counts', {'p_chats': chatIds});
    } on sb.PostgrestException {
      return const [];
    }
  }

  @override
  Future<void> markRead(String chatId) async {
    try {
      await _client.rpc('mark_chat_read', params: {'p_chat': chatId});
    } on sb.PostgrestException {
      // A missed mark only leaves a badge until the next one.
    }
  }

  @override
  Future<List<Meeting>> myMeetings() async {
    final from = DateTime.now().subtract(AgendaRules.courtesy);
    final rows = await _client
        .from('meetings')
        .select(_meetingCols)
        .eq('status', 'confirmed')
        .gte('scheduled_at', isoUtc(from))
        .order('scheduled_at');
    return [for (final row in rows) Meeting.fromJson(row)];
  }

  @override
  Stream<Meeting> watchMeeting(String meetingId) => watchPrivate(
        _client,
        topic: 'meeting:$meetingId',
        table: 'meetings',
        column: 'id',
        value: meetingId,
        fetch: () async {
          final row = await _client.from('meetings').select(_meetingCols).eq('id', meetingId).maybeSingle();
          return row == null ? null : Meeting.fromJson(row);
        },
      );

  @override
  Stream<void> watchMyMeetings() {
    late final StreamController<void> out;
    sb.RealtimeChannel? channel;
    void changed(sb.PostgresChangePayload _) => out.add(null);
    sb.PostgresChangeFilter mine(String column) =>
        sb.PostgresChangeFilter(type: sb.PostgresChangeFilterType.eq, column: column, value: me);
    out = StreamController<void>(
      onListen: () {
        // Private topic agenda:<me>: only I may join it (D-073).
        channel = _client
            .channel('agenda:$me', opts: const sb.RealtimeChannelConfig(private: true))
            .onPostgresChanges(
                event: sb.PostgresChangeEvent.all, schema: 'public', table: 'meetings', filter: mine('creator_id'), callback: changed)
            .onPostgresChanges(
                event: sb.PostgresChangeEvent.all, schema: 'public', table: 'meetings', filter: mine('acceptor_id'), callback: changed)
            // A new message touches its chat's last_message_at: the unread badges move.
            .onPostgresChanges(event: sb.PostgresChangeEvent.update, schema: 'public', table: 'chats', filter: mine('user_a'), callback: changed)
            .onPostgresChanges(event: sb.PostgresChangeEvent.update, schema: 'public', table: 'chats', filter: mine('user_b'), callback: changed)
            .subscribe();
      },
      onCancel: () async {
        final subscribed = channel;
        if (subscribed != null) await _client.removeChannel(subscribed);
      },
    );
    return out.stream;
  }

  @override
  Stream<List<ChatMessage>> watchMessages(String chatId) => watchPrivate(
        _client,
        topic: 'chat:$chatId',
        table: 'chat_messages',
        column: 'chat_id',
        value: chatId,
        fetch: () async {
          // Re-read on every new message: only the newest page, never the whole
          // history. A chat lives 2 h past its meeting, so this is all of it in
          // practice; the limit only caps a runaway conversation.
          final rows = await _client
              .from('chat_messages')
              .select('id, chat_id, sender_id, kind, body, system_code, system_args, client_id, created_at')
              .eq('chat_id', chatId)
              .order('created_at', ascending: false)
              .limit(chatPageSize);
          // Oldest first: the list is drawn bottom-up.
          return [for (final row in rows.reversed) ChatMessage.fromJson(row)];
        },
      );

  @override
  Future<void> send(String chatId, String body, String clientId) async {
    try {
      await _client.from('chat_messages').insert({'chat_id': chatId, 'body': body, 'client_id': clientId});
    } on sb.PostgrestException {
      throw const AppFailure('send_failed');
    }
  }

  @override
  Future<PublicProfile?> profile(String userId) async => (await _profiles([userId]))[userId];

  @override
  Future<String> createOffer(Level level, DateTime start, DateTime end) async =>
      (await _call({'action': 'create_offer', 'level': level.code, 'windowStart': isoUtc(start), 'windowEnd': isoUtc(end)}))['offerId'] as String;

  @override
  Future<void> cancelOffer(String offerId) => _call({'action': 'cancel_offer', 'offerId': offerId});

  @override
  Future<({String meetingId, String chatId})> accept(String offerId, DateTime at) async {
    return _booking(await _call({'action': 'accept', 'offerId': offerId, 'scheduledAt': isoUtc(at)}));
  }

  @override
  Future<({String meetingId, String chatId})> invite(String partnerId, DateTime at, Level level) async {
    return _booking(await _call({'action': 'invite', 'partnerId': partnerId, 'scheduledAt': isoUtc(at), 'level': level.code}));
  }

  /// The meeting and chat a booking created, from the server's answer.
  static ({String meetingId, String chatId}) _booking(Map<String, dynamic> answer) =>
      (meetingId: answer['meeting_id'] as String, chatId: answer['chat_id'] as String);

  @override
  Future<({DateTime start, DateTime end})?> meetingWindow(String meetingId) async {
    try {
      final rows = await rpcRows(_client, 'meeting_window', {'p_meeting': meetingId});
      if (rows.isEmpty) return null;
      return (start: DateTime.parse(rows.first['window_start'] as String), end: DateTime.parse(rows.first['window_end'] as String));
    } on sb.PostgrestException {
      return null; // older backend: the server still checks the window
    }
  }

  @override
  Future<void> modify(String meetingId, DateTime at, Level level) =>
      _call({'action': 'modify', 'meetingId': meetingId, 'scheduledAt': isoUtc(at), 'level': level.code});

  @override
  Future<String> confirm(String meetingId) async => (await _call({'action': 'confirm', 'meetingId': meetingId}))['status'] as String;

  @override
  Future<void> cancel(String meetingId) => _call({'action': 'cancel', 'meetingId': meetingId});

  @override
  Future<String> enter(String meetingId, int contentVersion) async =>
      (await _call({'action': 'enter', 'meetingId': meetingId, 'contentVersion': contentVersion}))['sessionId'] as String;

  @override
  Future<String> enterNow(String meetingId, int contentVersion) async =>
      (await _call({'action': 'enter_now', 'meetingId': meetingId, 'contentVersion': contentVersion}))['sessionId'] as String;

  /// Calls the SQL function [fn]; throws an [AppFailure] with its code.
  Future<void> _rpc(String fn, Map<String, Object?> params) => callRpc(_client, fn, params);

  @override
  Future<List<Companion>> companions() async {
    final rows = await rpcRows(_client, 'my_companions', const {});
    final people = await _profiles(rows.map((row) => row['partner_id'] as String));
    return [
      for (final row in rows)
        // A deleted account has no public profile: it simply disappears from the list.
        if (people[row['partner_id']] case final PublicProfile who)
          Companion(
            partnerId: who.id,
            iAdded: row['i_added'] as bool,
            theyAdded: row['they_added'] as bool,
            name: who.username,
            avatarKey: who.avatarKey,
            languages: who.languages,
            sessionsTogether: row['sessions_together'] as int? ?? 0,
            lastSessionId: row['last_session_id'] as String?,
          ),
    ];
  }

  @override
  Future<void> addCompanion(String sessionId) => _rpc('companion_add', {'p_session': sessionId});

  @override
  Future<void> removeCompanion(String userId) => _rpc('companion_remove', {'p_user': userId});
}

/// The agenda repository; null in offline mode.
final agendaRepositoryProvider = Provider<AgendaRepository?>((ref) => withBackend(SupabaseAgendaRepository.new));
