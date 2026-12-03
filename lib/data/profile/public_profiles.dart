// Other people's public profile (CLAUDE.md §3): username, languages and avatar,
// readable by any signed-in user through the `public_profiles` view.
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// What anyone may see about a user.
class PublicProfile {
  /// A profile as the app knows it.
  const PublicProfile({required this.id, required this.username, required this.languages, this.avatarKey});

  /// A `public_profiles` row (id, username, languages, avatar_key).
  factory PublicProfile.fromRow(Map<String, dynamic> row) => PublicProfile(
        id: row['id'] as String,
        username: row['username'] as String,
        languages: (row['languages'] as List<dynamic>).cast<String>(),
        avatarKey: row['avatar_key'] as String?,
      );

  /// The user id.
  final String id;

  /// The unique public name.
  final String username;

  /// The languages they speak (ISO 639-1 codes).
  final List<String> languages;

  /// The R2 key of their photo; null when they have none.
  final String? avatarKey;
}

/// How long a public profile stays fresh in memory. A name or photo changed
/// on another phone shows up here at most this late; in exchange, lists that
/// rebuild (chats, the board, the next-meeting card) do not re-read the view.
const publicProfileTtl = Duration(minutes: 5);

/// Public profiles in memory, each kept for [ttl] from the read that brought it.
///
/// Only rows that exist are kept: an id with no row (a deleted account) is
/// asked again next time.
class PublicProfileCache {
  /// A cache whose entries last [ttl]; [clock] is overridden in tests.
  PublicProfileCache({this.ttl = publicProfileTtl, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// How long an entry lasts.
  final Duration ttl;
  final DateTime Function() _clock;
  final _entries = <String, ({PublicProfile profile, DateTime readAt})>{};

  /// [id]'s profile while it is fresh; null when absent or expired.
  PublicProfile? get(String id) {
    final entry = _entries[id];
    if (entry == null) return null;
    if (_clock().difference(entry.readAt) >= ttl) {
      _entries.remove(id);
      return null;
    }
    return entry.profile;
  }

  /// Keeps [profiles], read just now.
  void putAll(Iterable<PublicProfile> profiles) {
    final now = _clock();
    for (final profile in profiles) {
      _entries[profile.id] = (profile: profile, readAt: now);
    }
  }

  /// Drops [id] (my own profile after I edit it).
  void forget(String id) => _entries.remove(id);

  /// Drops everything (sign-out: other people's data leaves the phone).
  void clear() => _entries.clear();
}

/// The app-wide cache behind [fetchPublicProfiles].
final publicProfileCache = PublicProfileCache();

/// The public profiles of [ids], from [cache] when fresh and otherwise in one
/// read of the view.
///
/// Nulls and repeats are dropped; an id with no row (a deleted account) is
/// simply missing from the result.
Future<Map<String, PublicProfile>> fetchPublicProfiles(
  sb.SupabaseClient client,
  Iterable<String?> ids, {
  PublicProfileCache? cache,
}) async {
  final store = cache ?? publicProfileCache;
  final wanted = ids.whereType<String>().toSet();
  final out = <String, PublicProfile>{};
  final missing = <String>[];
  for (final id in wanted) {
    if (store.get(id) case final PublicProfile hit) {
      out[id] = hit;
    } else {
      missing.add(id);
    }
  }
  if (missing.isEmpty) return out;
  final rows = await client.from('public_profiles').select('id, username, languages, avatar_key').inFilter('id', missing);
  final read = [for (final row in rows) PublicProfile.fromRow(row)];
  store.putAll(read);
  return {...out, for (final profile in read) profile.id: profile};
}
