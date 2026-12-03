// Settings › Storage (D-097): what the app's own caches weigh and the
// "free up space" clean-up. Only two folders of the app cache directory are
// touched (cache_dir.dart): `reader/` (exam audio and Part 2 photos) and
// `avatars/` (profile photos). The session, the settings and anything else on
// the phone live elsewhere (secure storage, shared preferences) and are never
// read here. Everything deleted is downloaded again when it is needed.
import 'dart:io';

import 'package:intl/intl.dart';

/// How many bytes each cache takes.
class CacheUsage {
  const CacheUsage({required this.examBytes, required this.avatarBytes});

  /// Exam audio and photos (`reader/`).
  final int examBytes;

  /// Profile photos (`avatars/`).
  final int avatarBytes;

  /// Both together.
  int get totalBytes => examBytes + avatarBytes;
}

/// Measures and trims the caches under [root] (see the file header).
class StorageCleaner {
  StorageCleaner(this.root);

  /// The app cache directory (a temporary one in tests).
  final Directory root;

  Directory get _reader => Directory('${root.path}/reader');
  Directory get _avatars => Directory('${root.path}/avatars');

  /// The exam an R2 key of the reader cache belongs to, or null when the key
  /// has another shape: `audio/<voice>/<level>/<exam>/<step>.mp3` or
  /// `img/<level>/<exam>/<asset>.webp` (reader_player.dart).
  static String? examIdOf(String key) {
    final parts = key.split('/');
    if (parts.length >= 5 && parts[0] == 'audio') return parts[3];
    if (parts.length >= 4 && parts[0] == 'img') return parts[2];
    return null;
  }

  /// A user id as AvatarDiskCache spells its folder.
  static String _safe(String segment) => segment.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  /// The size of both caches. Never throws: what cannot be read counts as 0.
  Future<CacheUsage> usage() async => CacheUsage(examBytes: await _sizeOf(_reader), avatarBytes: await _sizeOf(_avatars));

  /// Deletes what the app no longer needs and returns the bytes freed:
  /// - exam files of any exam not in [keepExams] (the ones done, and any
  ///   other the next sessions are not expected to use);
  /// - profile photos of anyone not in [keepAvatarsOf]; with null (the list
  ///   of people could not be read) every photo stays;
  /// - half-downloaded files (`.part`) left by an interrupted download.
  /// Never throws: a file that cannot be deleted is simply kept.
  Future<int> clean({required Set<String> keepExams, Set<String>? keepAvatarsOf}) async {
    var freed = 0;
    for (final file in await _files(_reader)) {
      final key = _relative(_reader, file);
      final partial = key.endsWith('.part');
      final exam = examIdOf(key);
      if (partial || exam == null || !keepExams.contains(exam)) freed += await _delete(file);
    }
    final keepFolders = keepAvatarsOf?.map(_safe).toSet();
    for (final file in await _files(_avatars)) {
      final folder = _relative(_avatars, file).split('/').first;
      final partial = file.path.endsWith('.part');
      if (partial || (keepFolders != null && !keepFolders.contains(folder))) freed += await _delete(file);
    }
    await _dropEmptyFolders(_reader);
    await _dropEmptyFolders(_avatars);
    return freed;
  }

  /// [file]'s path under [dir], with `/` separators on every platform.
  static String _relative(Directory dir, File file) {
    final base = dir.absolute.uri.pathSegments.where((s) => s.isNotEmpty).length;
    return file.absolute.uri.pathSegments.skip(base).join('/');
  }

  static Future<List<File>> _files(Directory dir) async {
    try {
      if (!await dir.exists()) return const [];
      return await dir.list(recursive: true, followLinks: false).where((e) => e is File).cast<File>().toList();
    } on FileSystemException {
      return const [];
    }
  }

  static Future<int> _sizeOf(Directory dir) async {
    var total = 0;
    for (final file in await _files(dir)) {
      try {
        total += await file.length();
      } on FileSystemException {
        // Gone meanwhile.
      }
    }
    return total;
  }

  static Future<int> _delete(File file) async {
    try {
      final size = await file.length();
      await file.delete();
      return size;
    } on FileSystemException {
      return 0;
    }
  }

  /// Removes the folders left empty, deepest first; [dir] itself stays.
  static Future<void> _dropEmptyFolders(Directory dir) async {
    try {
      if (!await dir.exists()) return;
      final folders = await dir.list(recursive: true, followLinks: false).where((e) => e is Directory).cast<Directory>().toList()
        ..sort((a, b) => b.path.length.compareTo(a.path.length));
      for (final folder in folders) {
        if (await folder.list().isEmpty) await folder.delete();
      }
    } on FileSystemException {
      // Not worth failing the clean-up for.
    }
  }
}

/// [bytes] for people: "0 KB", "350 KB", "1,4 MB" (in [locale]'s numbers).
String formatBytes(int bytes, String locale) {
  const kb = 1024;
  const mb = 1024 * 1024;
  if (bytes < mb) return '${NumberFormat.decimalPattern(locale).format((bytes / kb).ceil())} KB';
  return '${NumberFormat('#,##0.0', locale).format(bytes / mb)} MB';
}
