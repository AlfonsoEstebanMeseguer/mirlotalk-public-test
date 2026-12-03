// Profile photo in R2 (vault ADR 0010/0012/0013): the server picks the key and
// signs a PUT, the client uploads the bytes straight to R2, and the server
// checks the magic bytes before writing profiles.avatar_key.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../domain/account/account.dart';
import '../remote/server_calls.dart';
import 'avatar_cache.dart';
import 'public_profiles.dart';

/// Never buffer more than this from a peer's avatar (security audit 2026-11, C7);
/// the server refuses uploads above 512 KB and the app compresses to 300 KB.
const maxAvatarDownloadBytes = 512 * 1024;

/// My photo (upload, remove) and other people's (download).
abstract class AvatarRepository {
  /// [mimeType] must describe the bytes for real: it is signed into the PUT.
  Future<void> upload(Uint8List bytes, String mimeType);
  /// Removes my photo; I go back to the initial.
  Future<void> remove();

  /// The photo bytes of [userId], or null if they have none.
  Future<AvatarDownload?> download(String userId);
}

/// A downloaded photo and the key of the object it came from, which may be
/// newer than the key the caller knew (the owner changed it meanwhile).
typedef AvatarDownload = ({Uint8List bytes, String key});

/// [AvatarRepository] on the avatar Edge Functions and R2 signed URLs.
class SupabaseAvatarRepository implements AvatarRepository {
  /// The repository on [_client].
  SupabaseAvatarRepository(this._client);
  final sb.SupabaseClient _client;
  final HttpClient _http = HttpClient()..connectionTimeout = downloadConnectTimeout;

  /// Calls the Edge Function [fn]; throws an [AppFailure] with its code.
  Future<Map<String, dynamic>> _invoke(String fn, Map<String, Object?> body) => invokeFunction(_client, fn, body);

  @override
  Future<void> upload(Uint8List bytes, String mimeType) async {
    // Type AND size are signed into the PUT (security audit 2026-11, C6).
    final signed = await _invoke('avatar-upload-url', {'mimeType': mimeType, 'sizeBytes': bytes.length});
    final request = await _http.putUrl(Uri.parse(signed['url'] as String));
    request.headers.set(HttpHeaders.contentTypeHeader, mimeType);
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close();
    await response.drain<void>();
    if (response.statusCode != 200) throw const AppFailure('upload_failed');
    await _invoke('avatar-confirm', {'key': signed['key']});
    _forgetMe();
  }

  @override
  Future<void> remove() async {
    await _invoke('avatar-confirm', {'remove': true});
    _forgetMe();
  }

  /// My photo changed: my cached public profile is stale.
  void _forgetMe() {
    if (_client.auth.currentUser?.id case final String me) publicProfileCache.forget(me);
  }

  @override
  Future<AvatarDownload?> download(String userId) async {
    final String url;
    try {
      url = (await _invoke('media-view-url', {'kind': 'avatar', 'userId': userId}))['url'] as String;
    } on AppFailure catch (e) {
      if (e.code == 'not_found') return null;
      rethrow;
    }
    final response = await (await _http.getUrl(Uri.parse(url))).close();
    if (response.statusCode != 200) {
      await response.drain<void>();
      return null;
    }
    if (response.contentLength > maxAvatarDownloadBytes) {
      await response.drain<void>().catchError((_) {});
      return null;
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      bytes.add(chunk);
      if (bytes.length > maxAvatarDownloadBytes) return null; // the subscription is cancelled on return
    }
    // The signed URL is <origin>/<bucket>/<key>?...: the key it was signed for.
    return (bytes: bytes.takeBytes(), key: Uri.parse(url).pathSegments.skip(1).join('/'));
  }
}

/// The avatar repository; null in offline mode.
final avatarRepositoryProvider = Provider<AvatarRepository?>((ref) => withBackend(SupabaseAvatarRepository.new));

/// Who to draw: the key is part of the cache key, so a new photo refetches on
/// its own while an unchanged one is read from disk (or downloaded once).
typedef AvatarSource = ({String userId, String? key});

/// The on-disk avatar cache.
final avatarDiskCacheProvider = FutureProvider<AvatarDiskCache>((ref) => AvatarDiskCache.platform());

/// Forgets every avatar, on disk and in memory, and the cached public
/// profiles: other people's data stays on the phone only while someone is
/// signed in. Called on sign-out (app.dart).
Future<void> clearAvatarCaches(WidgetRef ref) async {
  publicProfileCache.clear();
  ref.invalidate(avatarBytesProvider);
  await (await ref.read(avatarDiskCacheProvider.future)).clear();
}

/// Photo bytes, cached for as long as the key stays the same: in memory for
/// this run and on disk across runs. Keys are immutable (a new photo = a new
/// uuid), so caching bytes instead of the signed URL (which expires in 300 s)
/// never shows a stale or broken image.
///
/// A disk hit costs no network at all; a miss costs one `media-view-url` call
/// and one R2 download, then writes the bytes to disk.
final avatarBytesProvider = FutureProvider.autoDispose.family<Uint8List?, AvatarSource>((ref, source) async {
  final repo = ref.watch(avatarRepositoryProvider);
  final key = source.key;
  if (repo == null) return null;
  final cache = await ref.watch(avatarDiskCacheProvider.future);
  if (key == null) {
    unawaited(cache.forget(source.userId)); // they removed their photo
    return null;
  }
  final link = ref.keepAlive();
  final cached = await cache.read(source.userId, key);
  if (cached != null) return cached;
  try {
    final downloaded = await repo.download(source.userId);
    if (downloaded == null) return null;
    // Shown at once; the disk copy is written in the background, and only
    // when it is the photo asked for (a stale key must not label a newer one).
    if (downloaded.key == key) unawaited(cache.write(source.userId, key, downloaded.bytes));
    return downloaded.bytes;
  } catch (_) {
    // Not cached: the next time the avatar is shown it tries again.
    link.close();
    return null;
  }
});
