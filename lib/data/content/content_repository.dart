// Exam content shipped in the bundle (assets/content, copied from /content).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/exam/models.dart';

/// One exam of the bundled catalog.
class ContentIndexEntry {
  /// An entry of `content/index.json`.
  const ContentIndexEntry(this.id, this.level, this.version, this.topic);

  /// The exam id (also its file name).
  final String id;

  /// The level it belongs to.
  final Level level;

  /// The exam's content version.
  final int version;

  /// The topic shown in practice mode.
  final String topic;
}

/// The bundled catalog (`content/index.json`).
class ContentIndex {
  /// The catalog of this build.
  const ContentIndex(this.version, this.exams, this.diagrams, [this.voices = const []]);

  /// Sent to the server when matching: it never picks an exam this build lacks.
  final int version;

  /// Every exam this build ships.
  final List<ContentIndexEntry> exams;

  /// The ids of every Part 3 diagram this build ships.
  final List<String> diagrams;

  /// Examiner voices rendered in R2 (D-033).
  final List<String> voices;
}

/// Part 2 photos: [captions] says what each photo shows (photos.json). The
/// images themselves come from R2 in the lobby (D-036).
class PhotoCatalog {
  /// The captions read from photos.json; empty when it could not be read.
  const PhotoCatalog({this.captions = const {}});

  /// Photo id -> what the photo shows.
  final Map<String, String> captions;
}

/// Reads the exam content shipped in the bundle (CLAUDE.md §5).
///
/// A concrete class on purpose: tests swap the [AssetBundle], not the
/// repository, so there is no interface to keep in sync.
class ContentRepository {
  /// Reads from [_bundle] (`rootBundle` in the app, a fake in tests).
  ContentRepository(this._bundle);
  final AssetBundle _bundle;
  static const _root = 'assets/content';

  /// Decodes the bundled JSON object at [path] (relative to assets/content).
  ///
  /// Throws a [FlutterError] when the asset does not exist.
  Future<Map<String, Object?>> _json(String path) async =>
      jsonDecode(await _bundle.loadString('$_root/$path')) as Map<String, Object?>;

  /// The catalog of this build. Throws when the bundled index is missing or malformed.
  Future<ContentIndex> index() async {
    final json = await _json('index.json');
    return ContentIndex(
      json['version']! as int,
      (json['exams']! as List<Object?>).cast<Map<String, Object?>>().map((entry) => ContentIndexEntry(
            entry['id']! as String,
            LevelCode.parse(entry['level']! as String),
            entry['version']! as int,
            entry['topic']! as String,
          )).toList(growable: false),
      (json['diagrams']! as List<Object?>).cast<String>(),
      (json['voices'] as List<Object?>? ?? const []).cast<String>(),
    );
  }

  /// Null when this build does not ship the exam (older app): the session is
  /// then aborted with reason content_missing instead of showing a broken exam.
  Future<Exam?> exam(Level level, String id) async {
    try {
      return Exam.fromJson(await _json('exams/${level.code}/$id.json'));
    } on FlutterError {
      return null;
    }
  }

  /// Never throws: a missing catalog just means placeholders without caption.
  Future<PhotoCatalog> photoCatalog() async {
    try {
      return PhotoCatalog(captions: (await _json('photos.json')).map((id, caption) => MapEntry(id, caption! as String)));
    } catch (_) {
      return const PhotoCatalog();
    }
  }

  /// A Part 3 diagram. Throws when the build does not ship it.
  Future<Diagram> diagram(String id) async => Diagram.fromJson(await _json('diagrams/$id.json'));
}

/// The bundled content.
final contentRepositoryProvider = Provider<ContentRepository>((ref) => ContentRepository(rootBundle));
/// The catalog, read once per app run.
final contentIndexProvider = FutureProvider<ContentIndex>((ref) => ref.watch(contentRepositoryProvider).index());
/// The Part 2 photo captions, read once per app run.
final photoCatalogProvider = FutureProvider<PhotoCatalog>((ref) => ref.watch(contentRepositoryProvider).photoCatalog());
