// Row watches over private Realtime channels (D-073). The server only lets a
// participant join the topic (RLS on realtime.messages), and the change
// payload is never trusted for content: every change, and every
// (re)subscribe, re-reads through [fetch] with the columns the client may see.
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Watches one row (or set of rows) over the private Realtime [topic].
///
/// Emits what [fetch] returns: once on (re)subscribe and again after every
/// [event] on [table] where [column] = [value]. A null fetch result is skipped.
/// The channel is closed when the stream's listener cancels.
Stream<T> watchPrivate<T>(
  sb.SupabaseClient client, {
  required String topic,
  required String table,
  required String column,
  required String value,
  required Future<T?> Function() fetch,
  sb.PostgresChangeEvent event = sb.PostgresChangeEvent.all,
}) {
  late final StreamController<T> out;
  sb.RealtimeChannel? channel;
  var closed = false;
  // Numbers every read, so only the newest one may emit.
  var latestRead = 0;

  // Re-reads the row and emits it. Reads can overlap; only the most recent one
  // may emit, so an older answer never overwrites a newer one.
  Future<void> refresh() async {
    final read = ++latestRead;
    try {
      final value = await fetch();
      if (value != null && !closed && read == latestRead) out.add(value);
    } catch (e, st) {
      if (!closed && read == latestRead) out.addError(e, st);
    }
  }

  out = StreamController<T>(
    onListen: () {
      channel = client
          .channel(topic, opts: const sb.RealtimeChannelConfig(private: true))
          .onPostgresChanges(
            event: event,
            schema: 'public',
            table: table,
            filter: sb.PostgresChangeFilter(type: sb.PostgresChangeFilterType.eq, column: column, value: value),
            callback: (_) => refresh(),
          )
          .subscribe((status, _) {
            // (Re)subscribed: catch up with anything missed while offline.
            if (status == sb.RealtimeSubscribeStatus.subscribed) refresh();
          });
      refresh();
    },
    onCancel: () async {
      closed = true;
      final subscribed = channel;
      if (subscribed != null) await client.removeChannel(subscribed);
    },
  );
  return out.stream;
}
