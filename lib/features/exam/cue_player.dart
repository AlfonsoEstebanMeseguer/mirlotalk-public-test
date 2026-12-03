// The exam's two cue sounds (D-058): a beep when a speaking window opens (the
// clock starts with it, never while the examiner reads) and a softer one when
// its time is up. Bundled WAVs (scripts/content/cues.py), muted from the exam
// with the bell button; the choice persists.
import 'package:audio_session/audio_session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theming/preferences.dart';
import 'reader_player.dart';

/// The two cue sounds: a speaking window opens, a speaking window is over.
enum Cue { start, end }

/// Plays the cue sounds. Screens depend on this, not on the audio plugin.
abstract class CuePlayer {
  /// Plays [cue]. Never throws: a cue that cannot play is skipped.
  Future<void> play(Cue cue);
  /// Releases the players.
  Future<void> dispose();
}

/// No sound: tests (it records what would have played) and muted cues.
class SilentCuePlayer implements CuePlayer {
  final played = <Cue>[];
  @override
  Future<void> play(Cue cue) async => played.add(cue);
  @override
  Future<void> dispose() async {}
}

/// One preloaded player per cue, so a beep never waits for a load. Same
/// audio-session rule as the reader (D-048): in a call the voice engine owns
/// the session and the cues play on its stream; offline the reader's spoken
/// session is reused, never a new one.
class AssetCuePlayer implements CuePlayer {
  AssetCuePlayer({this.inCall = false});
  final bool inCall;
  final _players = <Cue, AudioPlayer>{};
  Future<void>? _ready;

  static const _assets = {Cue.start: 'assets/sounds/cue_start.wav', Cue.end: 'assets/sounds/cue_end.wav'};

  /// Creates and preloads one player per cue; in a call they share the call's
  /// audio session instead of configuring their own.
  Future<void> _load() async {
    if (!inCall) await (await AudioSession.instance).configure(const AudioSessionConfiguration.speech());
    for (final cue in Cue.values) {
      final player = AudioPlayer(
        handleAudioSessionActivation: !inCall,
        handleInterruptions: !inCall,
        androidApplyAudioAttributes: !inCall,
      );
      _players[cue] = player;
      if (inCall) await player.setAndroidAudioAttributes(FileReaderPlayer.callAttributes);
      await player.setAsset(_assets[cue]!);
    }
  }

  @override
  Future<void> play(Cue cue) async {
    try {
      await (_ready ??= _load());
      final player = _players[cue]!;
      await player.seek(Duration.zero);
      await player.play();
    } catch (_) {
      // A cue is a nicety: never let it break the exam.
    }
  }

  @override
  Future<void> dispose() async {
    for (final player in _players.values) {
      await player.dispose();
    }
  }
}

/// Builds a [CuePlayer]; [inCall] uses the call's audio session instead of its own.
typedef CuePlayerFactory = CuePlayer Function({bool inCall});

/// Overridden in tests.
final cuePlayerFactoryProvider = Provider<CuePlayerFactory>((ref) => ({inCall = false}) => AssetCuePlayer(inCall: inCall));

/// The bell button: cues muted. Persisted; without preferences (some widget
/// tests) it simply starts unmuted.
class ExamCuesMuted extends Notifier<bool> {
  static const _key = 'exam_cues_muted';

  @override
  bool build() => _prefs()?.getBool(_key) ?? false;

  /// The device preferences, or null where none are provided (some widget tests).
  SharedPreferences? _prefs() {
    try {
      return ref.read(sharedPreferencesProvider);
    } catch (_) {
      return null;
    }
  }

  /// Mutes the cues, or turns them back on, and remembers it.
  void toggle() {
    state = !state;
    _prefs()?.setBool(_key, state);
  }
}

/// Whether the exam cues are muted (the bell button); persists across runs.
final examCuesMutedProvider = NotifierProvider<ExamCuesMuted, bool>(ExamCuesMuted.new);

/// A visibility switch of the exam screen (the clock, the examiner's text),
/// hidden by default. A change during an exam is remembered for the next ones.
class ExamVisibility extends Notifier<bool> {
  ExamVisibility(this._key);
  final String _key;

  @override
  bool build() {
    try {
      return ref.read(sharedPreferencesProvider).getBool(_key) ?? false;
    } catch (_) {
      return false; // no preferences (some widget tests)
    }
  }

  /// Shows it, or hides it again, and remembers the choice.
  void toggle() {
    state = !state;
    try {
      ref.read(sharedPreferencesProvider).setBool(_key, state);
    } catch (_) {}
  }
}

/// Whether the exam clock is shown; hidden until the user shows it once.
final examTimerVisibleProvider = NotifierProvider<ExamVisibility, bool>(() => ExamVisibility('exam_timer_visible'));

/// Whether the examiner's text is shown; hidden until the user shows it once.
final examTextVisibleProvider = NotifierProvider<ExamVisibility, bool>(() => ExamVisibility('exam_text_visible'));
