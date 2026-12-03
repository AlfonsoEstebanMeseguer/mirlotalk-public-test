// Avatars on disk, so a cold start does not cost one media-view-url call and
// one R2 download per face on screen (perf audit 2026-11).
//
// Keys are immutable (a new photo = a new uuid, D-034), so a cached file never
// goes stale: it is simply replaced when the key changes. Avatars are public
// profile data (CLAUDE.md §3), so they are not encrypted; they live in the app
// cache directory (not backed up, freed by the OS when space runs low) and are
// wiped when the user signs out, so the next person on the phone starts clean.
import 'dart:io';
import 'dart:typed_data';

import '../../core/storage/cache_dir.dart';

/// Avatars on disk, one file per user (see the file header).
class AvatarDiskCache {
  /// A cache rooted at [_root] (tests pass a temporary directory).
  AvatarDiskCache(this._root);

  /// The cache under the app cache directory.
  static Future<AvatarDiskCache> platform() async => AvatarDiskCache(Directory('${(await appCacheDir()).path}/avatars'));

  final Directory _root;

  /// Bumped by [clear]: a write that started before it deletes what it wrote,
  /// so a download finishing after sign-out cannot bring a photo back.
  int _generation = 0;

  /// [segment] made safe for a path: anything outside `[A-Za-z0-9_-]` becomes `_`.
  ///
  /// Ids and keys come from our own database (uuids), but they end up in a
  /// path, so nothing may climb directories.
  static String _safe(String segment) => segment.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// The folder holding [userId]'s photo.
  Directory _dirOf(String userId) => Directory('${_root.path}/${_safe(userId)}');

  /// The file of [userId]'s photo [key].
  File _fileOf(String userId, String key) => File('${_dirOf(userId).path}/${_safe(key)}');

  /// The cached bytes of [userId]'s photo [key], or null when not on disk.
  ///
  /// Never throws: a broken cache only means downloading again.
  Future<Uint8List?> read(String userId, String key) async {
    try {
      return await _fileOf(userId, key).readAsBytes(); // one call: a miss throws
    } on FileSystemException {
      return null;
    }
  }

  /// Stores [bytes] as [userId]'s photo [key] and removes their older photos.
  ///
  /// Writes to a temporary name and renames it, so a crash never leaves half a
  /// file under the real key. Never throws: failing to cache is not an error.
  Future<void> write(String userId, String key, Uint8List bytes) async {
    final generation = _generation;
    try {
      final dir = _dirOf(userId);
      await dir.create(recursive: true);
      final keep = _fileOf(userId, key);
      final tmp = File('${keep.path}.${DateTime.now().microsecondsSinceEpoch}.part');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(keep.path);
      if (generation != _generation) return await forget(userId); // cleared meanwhile
      // Compared by file name: list() may spell the directory with another
      // separator than the path built above (Windows), so full paths differ.
      final keepName = _safe(key);
      await for (final entry in dir.list()) {
        final name = entry.uri.pathSegments.last;
        if (entry is File && name != keepName && !name.endsWith('.part')) await entry.delete();
      }
    } on FileSystemException {
      // Out of space or a race with clear(): the photo is downloaded next time.
    }
  }

  /// Deletes [userId]'s cached photo: they removed it, so it must not linger
  /// on other people's phones.
  Future<void> forget(String userId) async {
    try {
      final dir = _dirOf(userId);
      if (await dir.exists()) await dir.delete(recursive: true);
    } on FileSystemException {
      // Already gone.
    }
  }

  /// Deletes every cached avatar (sign-out, account deletion).
  Future<void> clear() async {
    _generation++;
    try {
      if (await _root.exists()) await _root.delete(recursive: true);
    } on FileSystemException {
      // Nothing to do: the OS may already have freed it.
    }
  }
}
