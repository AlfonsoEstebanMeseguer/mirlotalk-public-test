// Little rewards outside the exam (D-069): a sound and a tap of haptics when
// the user searches, gets a partner, sends a message or proposes a time.
// Bundled WAVs from Kenney's CC0 "Interface Sounds" pack
// (scripts/content/kenney_sounds.py, D-083), one preloaded player each so the
// sound lands with the finger. It mixes with the user's music; never used
// during a call or the exam. Since 2026-12-05 iOS plays them like Android
// (Alfonso: they sounded worse on the iPhone): a playback session that mixes
// with others, so the ring/silent switch no longer swallows them. Settings >
// Sounds turns them off (the haptics stay).
import 'dart:io' show Platform;

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../theming/preferences.dart';

/// The feedback sounds outside the exam.
///
/// [toggle]: a switch or show/hide; [select]: marking something (a Part 2
/// photo); [done]: something finished; [error]: something failed.
enum UiSound { search, match, sent, propose, toggle, select, done, error }

/// Plays the feedback sounds. Screens depend on this, never on the audio plugin.
abstract class UiSounds {
  /// Plays [sound] with a light haptic. Never throws and never waits: a sound that
  /// cannot play is simply skipped.
  void play(UiSound sound);
}

/// No sound: tests (it records what would have played in [played]) and devices
/// where audio is not available.
class SilentUiSounds implements UiSounds {
  final played = <UiSound>[];
  @override
  void play(UiSound sound) => played.add(sound);
}

/// The bundled sounds, one preloaded player each, in an audio session that
/// mixes with the user's music. [soundOn] is read on every play (Settings >
/// Sounds); the haptic tap plays either way.
class AssetUiSounds implements UiSounds {
  AssetUiSounds({bool Function()? soundOn}) : _soundOn = soundOn ?? (() => true);
  final bool Function() _soundOn;
  final _players = <UiSound, AudioPlayer>{};
  Future<void>? _ready;

  static const _assets = {
    UiSound.search: 'assets/sounds/ui_search.wav',
    UiSound.match: 'assets/sounds/ui_match.wav',
    UiSound.sent: 'assets/sounds/ui_sent.wav',
    UiSound.propose: 'assets/sounds/ui_propose.wav',
    UiSound.toggle: 'assets/sounds/ui_toggle.wav',
    UiSound.select: 'assets/sounds/ui_select.wav',
    UiSound.done: 'assets/sounds/ui_done.wav',
    UiSound.error: 'assets/sounds/ui_error.wav',
  };

  static const _session = AudioSessionConfiguration(
    avAudioSessionCategory: AVAudioSessionCategory.playback,
    avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.mixWithOthers,
    androidAudioAttributes: _attributes,
    androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientMayDuck,
  );

  static const _attributes = AndroidAudioAttributes(
    contentType: AndroidAudioContentType.sonification,
    usage: AndroidAudioUsage.media,
  );

  /// Creates and preloads one player per sound.
  Future<void> _load() async {
    for (final sound in UiSound.values) {
      // No session activation nor focus: the user's music keeps playing.
      final player = AudioPlayer(handleAudioSessionActivation: false, handleInterruptions: false, androidApplyAudioAttributes: false);
      _players[sound] = player;
      await player.setAndroidAudioAttributes(_attributes);
      await player.setAsset(_assets[sound]!);
    }
  }

  /// Starts loading the players (call it where a sound is about to be needed).
  void warmUp() => _ready ??= _load().catchError((Object _) {});

  @override
  void play(UiSound sound) {
    _haptic(sound);
    if (_soundOn()) _play(sound);
  }

  /// Plays [sound] in the ambient session; never throws.
  Future<void> _play(UiSound sound) async {
    try {
      // The reader sets a spoken session for the exam: back to ambient here.
      await (await AudioSession.instance).configure(_session);
      warmUp();
      await _ready;
      final player = _players[sound];
      if (player == null) return;
      await player.seek(Duration.zero);
      await player.play();
    } catch (_) {
      // A nicety: never let it break the flow.
    }
  }

  /// The haptic tap that goes with [sound].
  static void _haptic(UiSound sound) {
    switch (sound) {
      case UiSound.match || UiSound.done:
        HapticFeedback.mediumImpact();
      case UiSound.sent || UiSound.toggle || UiSound.select:
        HapticFeedback.selectionClick();
      case UiSound.search || UiSound.propose:
        HapticFeedback.lightImpact();
      case UiSound.error:
        HapticFeedback.heavyImpact();
    }
  }
}

/// Whether this runs under `flutter test`.
bool get _underTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

/// Overridden in tests; silent under `flutter test` (no audio plugin there).
final uiSoundsProvider = Provider<UiSounds>(
  (ref) => _underTest ? SilentUiSounds() : (AssetUiSounds(soundOn: () => ref.read(uiSoundsOnProvider))..warmUp()),
);
