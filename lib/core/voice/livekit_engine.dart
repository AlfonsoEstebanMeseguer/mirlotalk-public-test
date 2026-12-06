// The ONLY file that imports livekit_client (vault rule 1 of Voz.md).
//
// The audio session API is marked experimental in livekit_client 2.13; it is
// the only way to keep the iOS session fixed during a call (D-048). Re-check
// _iosCallSession when upgrading livekit_client.
// ignore_for_file: experimental_member_use
import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;

import 'voice_service.dart';

/// The [VoiceService] on LiveKit: the only class that talks to the SDK.
class LiveKitEngine implements VoiceService {
  final _conn = StreamController<VoiceConnection>.broadcast();
  final _can = StreamController<bool>.broadcast();
  final _speakers = StreamController<Set<String>>.broadcast();
  final _levels = StreamController<Map<String, double>>.broadcast();
  final _issue = StreamController<MicIssue?>.broadcast();
  Timer? _levelTimer;
  Map<String, double> _lastLevels = const {};
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  bool _serverAllows = false;
  bool _selfMuted = false;

  @override
  Stream<VoiceConnection> get connection => _conn.stream;
  @override
  Stream<bool> get canSpeak => _can.stream;
  @override
  Stream<Set<String>> get activeSpeakers => _speakers.stream;
  @override
  Stream<Map<String, double>> get audioLevels => _levels.stream;
  @override
  Stream<MicIssue?> get micIssue => _issue.stream;

  /// iOS session for the whole room (D-048). In its automatic mode LiveKit
  /// follows the WebRTC engine: playback-only when nobody may speak and
  /// deactivated when the engine idles. That is exactly when the examiner
  /// reads (the server closes both mics), so his audio was cut until a volume
  /// key woke the session up. This fixed call session never changes under the
  /// reader: speaker by default, a headset or Bluetooth device when one is
  /// connected (no forced override), and the same voice processing as before
  /// (echo cancellation). Android keeps LiveKit's automatic communication mode.
  static const _iosCallSession = lk.AudioSessionOptions.communication(
    apple: lk.AppleAudioSessionConfiguration(
      category: lk.AppleAudioCategory.playAndRecord,
      categoryOptions: {
        lk.AppleAudioCategoryOption.defaultToSpeaker,
        lk.AppleAudioCategoryOption.allowBluetooth,
        lk.AppleAudioCategoryOption.allowBluetoothA2DP,
        lk.AppleAudioCategoryOption.allowAirPlay,
      },
      mode: lk.AppleAudioMode.videoChat,
    ),
  );

  static bool get _ios => lk.lkPlatformIs(lk.PlatformType.iOS);

  @override
  Future<void> join({required String url, required String token}) async {
    await leave();
    _conn.add(VoiceConnection.connecting);
    if (_ios) {
      try {
        await lk.AudioManager.instance.setAudioSessionOptions(_iosCallSession);
      } catch (_) {
        // The call still connects with LiveKit's own session.
      }
    }
    final room = lk.Room(roomOptions: const lk.RoomOptions(adaptiveStream: false, dynacast: false));
    _room = room;
    _listener = room.createListener()
      ..on<lk.RoomReconnectingEvent>((_) => _conn.add(VoiceConnection.reconnecting))
      ..on<lk.RoomReconnectedEvent>((_) => _conn.add(VoiceConnection.connected))
      ..on<lk.RoomDisconnectedEvent>((_) => _conn.add(VoiceConnection.disconnected))
      ..on<lk.ActiveSpeakersChangedEvent>((e) => _speakers.add(e.speakers.map((participant) => participant.identity).toSet()))
      ..on<lk.ParticipantPermissionsUpdatedEvent>((e) async {
        if (e.participant is! lk.LocalParticipant) return;
        await _applyPermission(e.permissions.canPublish);
      });
    await room.connect(url, token);
    _conn.add(VoiceConnection.connected);
    // LiveKit keeps each participant's level (the server's speaker updates,
    // the local one included); sampled ten times a second, sent on change.
    _levelTimer = Timer.periodic(const Duration(milliseconds: 100), (_) => _sampleLevels());
    await _applyPermission(room.localParticipant?.permissions.canPublish ?? false);
  }

  void _sampleLevels() {
    final room = _room;
    if (room == null) return;
    final levels = <String, double>{
      if (room.localParticipant case final me?) me.identity: me.audioLevel,
      for (final p in room.remoteParticipants.values) p.identity: p.audioLevel,
    };
    if (_sameLevels(levels, _lastLevels)) return;
    _lastLevels = levels;
    _levels.add(levels);
  }

  static bool _sameLevels(Map<String, double> a, Map<String, double> b) =>
      a.length == b.length && a.entries.every((e) => (b[e.key] ?? -1) == e.value);

  /// Mirrors the server's microphone permission ([canPublish]) and applies it.
  Future<void> _applyPermission(bool canPublish) async {
    _serverAllows = canPublish;
    _can.add(canPublish);
    await _syncMic();
  }

  /// Opens the mic only when the server allows it AND the user has not muted
  /// themselves; when the server revokes, LiveKit unpublishes the track and this
  /// just keeps the local state in sync.
  Future<void> _syncMic() async {
    final open = _serverAllows && !_selfMuted;
    final me = _room?.localParticipant;
    if (me == null) return;
    try {
      await me.setMicrophoneEnabled(open);
      // Enabled but nothing published: no input device answered.
      if (open && me.audioTrackPublications.isEmpty) {
        _issue.add(MicIssue.noDevice);
      } else if (open) {
        _issue.add(null);
      }
    } catch (e) {
      // The exam goes on; the screen warns the user instead of staying mute.
      if (open) _issue.add(_issueOf(e));
    }
  }

  /// Permission refusals name themselves (NotAllowedError, "permission");
  /// anything else is taken as a missing or busy device.
  static MicIssue _issueOf(Object e) {
    final text = e.toString().toLowerCase();
    return text.contains('permission') || text.contains('notallowed') || text.contains('denied') ? MicIssue.noPermission : MicIssue.noDevice;
  }

  @override
  Future<void> setSelfMuted(bool muted) async {
    _selfMuted = muted;
    await _syncMic();
  }

  @override
  Future<void> leave() async {
    _levelTimer?.cancel();
    _levelTimer = null;
    _lastLevels = const {};
    await _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    if (room != null) {
      await room.disconnect();
      await room.dispose();
      // Give the session back (other apps' audio resumes); offline practice
      // configures its own playback session.
      if (_ios) {
        try {
          await lk.AudioManager.instance.deactivateAudioSession();
        } catch (_) {}
      }
    }
  }
}
