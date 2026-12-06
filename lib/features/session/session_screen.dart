// One live session: lobby -> Parts 1-4 -> feedback, driven by the server.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/config/review_prompt.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theming/palette.dart';
import '../../core/voice/livekit_engine.dart';
import '../../core/voice/voice_service.dart';
import '../../data/auth/auth_repository.dart';
import '../../data/agenda/agenda_repository.dart';
import '../../data/content/content_repository.dart';
import '../../data/profile/profile_repository.dart';
import '../../data/session/session_repository.dart';
import '../../domain/account/account.dart';
import '../../domain/agenda/agenda.dart' show CompanionLink;
import '../../domain/exam/timeline.dart';
import '../exam/exam_screen.dart';
import '../exam/reader_player.dart';
import 'live_session.dart';
import '../../data/safety/safety_repository.dart';
import '../safety/safety_sheet.dart';
import 'lobby_view.dart';

/// Overridable in tests (no WebRTC in the test VM).
final voiceServiceFactoryProvider = Provider<VoiceService Function()>((ref) => LiveKitEngine.new);

/// One live session, from the lobby to the feedback (see the file header).
class SessionScreen extends ConsumerStatefulWidget {
  const SessionScreen({super.key, required this.sessionId});
  final String sessionId;
  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen> {
  LiveSession? _session;

  @override
  void initState() {
    super.initState();
    final repo = ref.read(sessionRepositoryProvider);
    final user = ref.read(authUserProvider).value;
    if (repo == null || user == null) return;
    _session = LiveSession(
      sessionId: widget.sessionId,
      myUserId: user.id,
      repo: repo,
      voice: ref.read(voiceServiceFactoryProvider)(),
      content: BundleExamSource(ref.read(contentRepositoryProvider)),
      readerAudio: ref.read(readerAudioProvider),
      voices: ref.read(contentIndexProvider).value?.voices ?? const [],
      contentVersion: ref.read(contentIndexProvider).value?.version,
    )..start();
  }

  @override
  void dispose() {
    _session?.dispose();
    super.dispose();
  }

  void _home() => context.go('/');

  @override
  Widget build(BuildContext context) {
    final session = _session;
    final l10n = context.l10n;
    if (session == null) return _Message(text: l10n.sessionError, action: l10n.backHome, onAction: _home);
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final profile = ref.watch(myProfileProvider).value;
        final row = session.row;
        if (session.error != null) {
          final missing = session.error is AppFailure && (session.error! as AppFailure).code == 'content_missing';
          final text = missing ? l10n.contentMissing : l10n.sessionError;
          return _Message(text: kDebugMode ? '$text\n\n${session.error}' : text, action: l10n.backHome, onAction: _home);
        }
        // Still joining: a way home all the same (D-087).
        if (row == null || session.myRole == null) {
          return Scaffold(
            appBar: AppBar(leading: CloseButton(key: const Key('session-close'), onPressed: _home)),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (row.state == SessionState.aborted) {
          final text = session.partnerLeft
              ? (row.abortReason == 'no_show' ? l10n.partnerNoShow : l10n.partnerLeft)
              : l10n.sessionClosed;
          return _Message(text: text, action: l10n.backHome, onAction: _home);
        }
        if (row.state == SessionState.lobby || session.engine == null) {
          return LobbyView(
            session: session,
            myName: profile?.username ?? '',
            myLanguages: profile?.languages ?? const [],
            myAvatarKey: profile?.avatarKey,
            onLeave: () async {
              await session.abort();
              _home();
            },
          );
        }
        return ExamScreen(
          // A new exam (the leader switched, D-040) = a new screen: its own reader files and diagram.
          key: ValueKey(row.examId),
          engine: session.engine!,
          control: session.hasLeader ? session : null,
          myName: profile?.username ?? l10n.you,
          partnerName: session.partner?.username ?? '…',
          myAvatar: (userId: session.myUserId, key: profile?.avatarKey),
          partnerAvatar: session.partner == null ? null : (userId: session.partner!.id, key: session.partner!.avatarKey),
          nowMs: session.clock.nowMs,
          partnerLeft: session.partnerLeft,
          selfMuted: session.selfMuted,
          onToggleMute: session.toggleMute,
          voiceLevels: session.levels,
          micIssue: session.micIssue,
          onFinishTurn: session.finishTurn,
          onDebugSkip: kDebugMode ? () => session.skip().catchError((Object _) {}) : null,
          readerFiles: session.readerFiles,
          inCall: true,
          photoFiles: session.photoFiles,
          onRate: (rating) async {
            await ref.read(sessionRepositoryProvider)!.rate(session.sessionId, rating);
            unawaited(maybeAskForReview(rating));
          },
          onReport: session.partner == null || ref.read(safetyRepositoryProvider) == null
              ? null
              : (where) async {
                  final blocked = await showSafetySheet(context,
                      userId: session.partner!.id, name: session.partner!.username, where: where, sessionId: session.sessionId);
                  // Blocking during the exam also ends it: nobody stays in a call with someone they blocked.
                  if (blocked) {
                    await session.abort();
                    _home();
                  }
                },
          companion: _companion(session),
          onAbandon: () async {
            await session.abort();
            _home();
          },
          onExit: _home,
        );
      },
    );
  }

  /// "Add to partners" / "Repeat with…" (D-046); null without a partner or agenda backend.
  CompanionHandle? _companion(LiveSession session) {
    final agenda = ref.read(agendaRepositoryProvider);
    final partner = session.partner;
    if (agenda == null || partner == null) return null;
    Future<CompanionLink> status() async {
      final companion = (await agenda.companions()).where((candidate) => candidate.partnerId == partner.id).firstOrNull;
      if (companion == null || !companion.iAdded) return CompanionLink.none;
      return companion.mutual ? CompanionLink.mutual : CompanionLink.waiting;
    }

    return CompanionHandle(
      status: status,
      add: () async {
        await agenda.addCompanion(session.sessionId);
        return status();
      },
      repeat: () => context.go('/chats?invite=${partner.id}'),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action, required this.onAction});
  final String text;
  final String action;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: palette.textPrimary)),
            const SizedBox(height: 24),
            FilledButton(onPressed: onAction, child: Text(action)),
          ]),
        ),
      ),
    );
  }
}
