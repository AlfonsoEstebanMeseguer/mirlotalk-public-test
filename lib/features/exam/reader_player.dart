// The examiner voice. Each client plays it locally, synchronised to the server
// start of the step (CLAUDE.md §6). Audio and Part 2 photos come from R2,
// never the bundle.
//
// D-033: every step exists in several voices (content/index.json "voices").
// The voice is derived from the exam id (D-080): both clients hear the same one, and the
// files can be downloaded before the match (exam_prefetch.dart) or in the lobby
// (the "material downloaded" check), and are always
// played from disk, so a slow network never shifts the examiner mid-exam.
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../core/config/env.dart';
import '../../core/storage/cache_dir.dart';
import '../../data/remote/server_calls.dart';
import '../../domain/exam/models.dart';

/// Plays the examiner's voice for a step, locally and in sync with the server clock.
abstract class ReaderPlayer {
  /// Plays [step]'s audio starting [offset] into it (a late joiner hears the rest,
  /// not the start). Never throws: a missing file means silence.
  Future<void> play(ExamStep step, Duration offset);
  /// Stops the current audio.
  Future<void> stop();
  /// Releases the player.
  Future<void> dispose();
}

/// No audio (offline build, tests, or the download failed): the "Show text"
/// card carries the content.
class SilentReaderPlayer implements ReaderPlayer {
  final played = <String>[];
  @override
  Future<void> play(ExamStep step, Duration offset) async => played.add(step.id);
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

/// Plays the downloaded files (stepId -> local path).
///
/// D-048: one owner of the audio session. In a call ([inCall]) the voice
/// engine owns it (speaker by default, headset/Bluetooth when connected, echo
/// cancellation), so the reader never activates, reconfigures or takes audio
/// focus: just_audio's default would switch iOS to a "music" playback session
/// under the call and request Android focus against it. On Android it plays on
/// the call stream, so it follows the same route and volume keys as the partner.
/// Offline the reader owns a spoken-audio session (audible in silent mode).
class FileReaderPlayer implements ReaderPlayer {
  FileReaderPlayer(this.files, {this.inCall = false})
      : _player = AudioPlayer(
          handleAudioSessionActivation: !inCall,
          handleInterruptions: !inCall,
          androidApplyAudioAttributes: !inCall,
        ) {
    _ready = (inCall ? _player.setAndroidAudioAttributes(callAttributes) : _configureOffline())
        .catchError((Object _) {}); // never block the exam on the audio setup
  }

  final Map<String, String> files;
  final bool inCall;
  final AudioPlayer _player;
  late final Future<void> _ready;

  /// The partner's voice stream (LiveKit plays it as voice communication).
  static const callAttributes = AndroidAudioAttributes(
    contentType: AndroidAudioContentType.speech,
    usage: AndroidAudioUsage.voiceCommunication,
  );

  static Future<void> _configureOffline() async =>
      (await AudioSession.instance).configure(const AudioSessionConfiguration.speech());

  @override
  Future<void> play(ExamStep step, Duration offset) async {
    final path = files[step.id];
    if (path == null) return;
    try {
      await _ready;
      await _player.setFilePath(path, initialPosition: offset);
      await _player.play();
    } catch (_) {
      // A broken file must never block the exam: the text is still there.
    }
  }

  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> dispose() => _player.dispose();
}

/// Builds a [ReaderPlayer] over the downloaded [files] (R2 key -> local path);
/// [inCall] shares the call's audio session.
typedef ReaderPlayerFactory = ReaderPlayer Function(Map<String, String> files, {bool inCall});

/// Builds the player for an exam from its downloaded files. Overridden in tests.
final readerPlayerFactoryProvider = Provider<ReaderPlayerFactory>(
  (ref) => (files, {inCall = false}) => files.isEmpty ? SilentReaderPlayer() : FileReaderPlayer(files, inCall: inCall),
);

/// The voice of an exam (D-080): a stable hash of the exam id (not
/// String.hashCode, which is not guaranteed across runs/platforms). Both
/// phones of a session hear the same voice, and it is known before the match,
/// so the exam can be downloaded ahead (exam_prefetch.dart). The voice still
/// varies from one exam to the next.
String voiceForExam(String examId, List<String> voices) {
  var hash = 0;
  for (final unit in examId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return voices[hash % voices.length];
}

/// R2 key of one step in one voice: the step keeps its voice-less path.
String voiceKey(String voice, String audio) => audio.replaceFirst('audio/', 'audio/$voice/');

/// R2 key of a Part 2 photo (D-036): compressed WebP, never in the bundle.
String photoKey(Exam exam, String assetId) => 'img/${exam.level.code}/${exam.id}/$assetId.webp';

/// What the lobby downloaded: stepId -> audio file, photo id -> image file.
/// Anything missing degrades gracefully (silent step, captioned placeholder).
class ExamMedia {
  /// The files found; anything missing is simply absent.
  const ExamMedia({this.audio = const {}, this.photos = const {}});

  /// Step id -> local audio file.
  final Map<String, String> audio;

  /// Photo id -> local image file.
  final Map<String, String> photos;
}

/// Downloads an exam's audio and photos before it starts.
abstract class ReaderAudio {
  /// Downloads (or reuses) every step of [exam] in [voice] and its photos.
  Future<ExamMedia> prepare(Exam exam, String voice);
}

/// How one download ended.
enum _Fetch {
  /// On disk.
  ok,

  /// 404: a photo not uploaded yet (the placeholder shows its caption).
  absent,

  /// Network error or an unexpected status: worth another route.
  failed,
}

/// [ReaderAudio] from R2, cached in the app cache directory.
///
/// D-013/D-080: the `content` bucket is public behind its own domain with the
/// Cloudflare CDN ([cdnBase], CONTENT_CDN_URL), so a download needs no signed
/// URL and is served from the nearest edge. Without that domain, or for a file
/// the CDN failed to serve, it falls back to signed URLs (media-view-url).
class R2ReaderAudio implements ReaderAudio {
  /// Downloads from [cdnBase] (when set) and otherwise through [_client]
  /// (media-view-url) and plain HTTP to R2.
  R2ReaderAudio(this._client, {String? cdnBase}) : cdnBase = _trimSlash(cdnBase ?? Env.fromDefines.contentCdnUrl);
  final sb.SupabaseClient _client;

  /// The public origin of the content bucket, without a trailing slash; empty
  /// when there is none yet.
  final String cdnBase;

  /// media-view-url signs at most this many keys per call (MAX_CONTENT_KEYS there).
  static const _signBatch = 100;

  static String _trimSlash(String url) => url.trim().replaceFirst(RegExp(r'/+$'), '');

  /// The public CDN URL of [key].
  String cdnUrl(String key) => '$cdnBase/$key';

  @override
  Future<ExamMedia> prepare(Exam exam, String voice) async {
    final steps = [for (final part in exam.parts) ...part.steps];
    final audioKeys = {for (final step in steps) voiceKey(voice, step.audio): step.id};
    final photoKeys = {
      for (final step in steps)
        for (final id in step.assets) photoKey(exam, id): id,
    };
    final files = await _download([...audioKeys.keys, ...photoKeys.keys]);
    return ExamMedia(audio: _localFiles(audioKeys, files), photos: _localFiles(photoKeys, files));
  }

  /// Maps each id of [idByKey] (R2 key -> id) to its downloaded file; keys
  /// that did not download are left out.
  static Map<String, String> _localFiles(Map<String, String> idByKey, Map<String, String> files) => {
        for (final MapEntry(key: key, value: id) in idByKey.entries)
          if (files[key] case final String path) id: path,
      };

  /// R2 key -> local file. A file already on disk from an earlier session is
  /// reused (see [reusable]): every reuse saves an R2 read and a signed URL.
  Future<Map<String, String>> _download(List<String> keys) async {
    // App cache, not tmp: iOS empties tmp/ while the app is closed, which made
    // every session re-download its audio.
    final dir = Directory('${(await appCacheDir()).path}/reader');
    final out = <String, String>{};
    final missing = <String>[];
    final now = DateTime.now();
    for (final key in keys) {
      final file = File('${dir.path}/$key');
      if (reusable(key, file.existsSync() ? file.statSync() : null, now)) {
        out[key] = file.path;
      } else {
        missing.add(key);
      }
    }
    if (missing.isEmpty) return out;
    final http = HttpClient()..connectionTimeout = downloadConnectTimeout;
    try {
      var unsigned = missing;
      if (cdnBase.isNotEmpty) {
        // Public URLs: no media-view-url round trip; only what the CDN could
        // not serve (other than a 404) goes the signed way.
        final results = await Future.wait(missing.map((key) => _fetch(http, dir, key, cdnUrl(key), out)));
        unsigned = [
          for (var i = 0; i < missing.length; i++)
            if (results[i] == _Fetch.failed) missing[i],
        ];
      }
      for (var i = 0; i < unsigned.length; i += _signBatch) {
        final batch = unsigned.sublist(i, math.min(i + _signBatch, unsigned.length));
        final signed = await invokeFunction(_client, 'media-view-url', {'kind': 'content', 'keys': batch});
        final urls = (signed['urls'] as Map).cast<String, String>();
        await Future.wait([
          for (final key in batch)
            if (urls[key] case final String url) _fetch(http, dir, key, url, out),
        ]);
      }
    } finally {
      http.close(force: true);
    }
    return out;
  }

  /// Downloads [url] into [dir]/[key] and records it in [out]. Never throws:
  /// one missing file is not a reason to hold the exam.
  static Future<_Fetch> _fetch(HttpClient http, Directory dir, String key, String url, Map<String, String> out) async {
    try {
      final response = await (await http.getUrl(Uri.parse(url))).close();
      if (response.statusCode != 200) {
        await response.drain<void>();
        return response.statusCode == 404 ? _Fetch.absent : _Fetch.failed;
      }
      final file = File('${dir.path}/$key');
      await file.parent.create(recursive: true);
      // Unique temp name: two sessions (or the prefetch) may fetch the same file at once.
      final tmp = File('${file.path}.${DateTime.now().microsecondsSinceEpoch}.part');
      try {
        await response.pipe(tmp.openWrite());
        await tmp.rename(file.path);
      } catch (_) {
        await tmp.delete().catchError((Object _) => tmp); // never leave half a file behind
        rethrow;
      }
      out[key] = file.path;
      return _Fetch.ok;
    } catch (_) {
      return _Fetch.failed;
    }
  }
}

/// Audio is immutable per path, so it is reused forever. A photo can be replaced
/// under the same key, so a copy is reused for [photoCacheTtl] (D-047).
const photoCacheTtl = Duration(days: 14);

/// Whether the cached file for [key] can be used as is: audio never changes;
/// a photo is refreshed after [photoCacheTtl].
bool reusable(String key, FileStat? stat, DateTime now) =>
    stat != null &&
    stat.type == FileSystemEntityType.file &&
    stat.size > 0 &&
    (key.startsWith('audio/') || now.difference(stat.modified) < photoCacheTtl);

/// Null without backend: the reader stays silent.
final readerAudioProvider = Provider<ReaderAudio?>((ref) => withBackend(R2ReaderAudio.new));
