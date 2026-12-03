// Offline practice / development mode with a simulated partner (Milestone 2):
// test the whole exam on one device, without backend or LiveKit.
// `vip`: the simulated partner has Pro and you lead the exam (D-039), so the
// Pro controls can be tried with one phone (debug builds only).
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/l10n/l10n.dart';
import '../../data/content/content_repository.dart';
import '../../domain/exam/engine.dart';
import '../../domain/exam/models.dart';
import 'control/local_exam_controller.dart';
import 'exam_screen.dart';
import 'reader_player.dart';

/// Reader audio in the exam's voice (D-033, D-080) and the photos. Without backend, or
/// if the download fails, the reader is silent and the text carries it.
Future<ExamMedia> _media(WidgetRef ref, Exam exam, List<String> voices) async {
  final audio = ref.read(readerAudioProvider);
  if (audio == null || voices.isEmpty) return const ExamMedia();
  try {
    return await audio.prepare(exam, voiceForExam(exam.id, voices));
  } catch (_) {
    return const ExamMedia();
  }
}

/// Which exam of the level a practice opens: a random one every time (D-067),
/// not always the first. Overridden in tests.
final practiceRandomProvider = Provider<Random>((_) => Random());

final _practiceExamProvider =
    FutureProvider.autoDispose.family<({Exam exam, ExamMedia media, ContentIndex index})?, Level>((ref, level) async {
  final repo = ref.watch(contentRepositoryProvider);
  final index = await repo.index();
  final ofLevel = index.exams.where((e) => e.level == level).toList();
  if (ofLevel.isEmpty) return null;
  final entry = ofLevel[ref.read(practiceRandomProvider).nextInt(ofLevel.length)];
  final exam = await repo.exam(level, entry.id);
  if (exam == null) return null;
  var media = const ExamMedia();
  final audio = ref.read(readerAudioProvider);
  if (audio != null && index.voices.isNotEmpty) {
    try {
      media = await audio.prepare(exam, voiceForExam(exam.id, index.voices));
    } catch (_) {}
  }
  return (exam: exam, media: media, index: index);
});

/// Offline practice with a simulated partner (see the file header).
class PracticeScreen extends ConsumerStatefulWidget {
  const PracticeScreen({super.key, required this.level, this.role = Role.a, this.skipToMs = 0, this.vip = false});
  final Level level;
  final Role role;

  /// Development aid: start as if this much of the exam had already elapsed
  /// (/practice/B2?at=600000 jumps to Part 3 territory). Offline practice only.
  final int skipToMs;

  /// The simulated partner is VIP: Pro controls on (/practice/B2?vip=1).
  final bool vip;

  @override
  ConsumerState<PracticeScreen> createState() => _PracticeScreenState();
}

class _PracticeScreenState extends ConsumerState<PracticeScreen> {
  // 3 s lead, like a live session.
  late int _startedAt = DateTime.now().millisecondsSinceEpoch + (widget.skipToMs > 0 ? -widget.skipToMs : 3000);
  LocalExamController? _vip;
  ExamEngine? _engine;

  /// The engine of the plain practice (no Pro controls), rebuilt only when
  /// "Done" moves the clock.
  ExamEngine _plainEngine(Exam exam) =>
      _engine ??= ExamEngine(exam: exam, myRole: widget.role, examStartedAtMs: _startedAt);

  /// "Done" in the plain practice: the clock jumps to the next question, as
  /// the server's next_step does in a live session.
  Future<void> _finishPlain(int segment) async {
    final engine = _engine;
    if (engine == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final snap = engine.at(now);
    final current = snap.segment;
    if (current == null || current.index != segment) return;
    final next = engine.timeline.segments.skip(current.index + 1).where((s) => s.stepId != current.stepId).firstOrNull;
    final target = next?.startMs ?? engine.timeline.totalMs;
    setState(() {
      _startedAt = now - target;
      _engine = null;
    });
  }

  @override
  void dispose() {
    _vip?.dispose();
    super.dispose();
  }

  LocalExamController _controller(({Exam exam, ExamMedia media, ContentIndex index}) ready) => _vip ??= LocalExamController(
        exam: ready.exam,
        media: ready.media,
        myRole: widget.role,
        startedAtMs: _startedAt,
        partnerName: context.l10n.simulatedPartner,
        catalog: ready.index.exams,
        loadExam: ref.read(contentRepositoryProvider).exam,
        loadMedia: (e) => _media(ref, e, ready.index.voices),
      );

  /// The exam screen of practice mode, with the simulated partner and an
  /// optional local Pro [control].
  ExamScreen _screen({
    Key? key,
    required ExamEngine engine,
    required ExamMedia media,
    LocalExamController? control,
    required Future<void> Function(int segment) onFinishTurn,
  }) =>
      ExamScreen(
        key: key,
        engine: engine,
        readerFiles: media.audio,
        photoFiles: media.photos,
        myName: context.l10n.you,
        partnerName: context.l10n.simulatedPartner,
        nowMs: () => DateTime.now().millisecondsSinceEpoch,
        simulatedPartner: true,
        control: control,
        onFinishTurn: onFinishTurn,
        onAbandon: () async => context.go('/'),
        onExit: () => context.go('/'),
      );

  /// [body] under a bar whose close button goes home.
  Widget _waiting(Widget body) => Scaffold(
        appBar: AppBar(leading: CloseButton(key: const Key('practice-close'), onPressed: () => context.go('/'))),
        body: body,
      );

  @override
  Widget build(BuildContext context) {
    final exam = ref.watch(_practiceExamProvider(widget.level));
    return exam.when(
      // Loading or failing, there is always a way home (D-087).
      loading: () => _waiting(const Center(child: CircularProgressIndicator())),
      error: (e, _) => _waiting(Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(context.l10n.errorGeneric, textAlign: TextAlign.center)))),
      data: (ready) {
        if (ready == null) return _waiting(const SizedBox.shrink());
        if (!widget.vip) {
          return _screen(engine: _plainEngine(ready.exam), media: ready.media, onFinishTurn: _finishPlain);
        }
        final control = _controller(ready);
        return ListenableBuilder(
          listenable: control,
          // A new exam = a new screen (its own reader files and diagram).
          builder: (context, _) => _screen(key: ValueKey(control.exam.id), engine: control.engine, media: control.media, control: control, onFinishTurn: control.finishTurn),
        );
      },
    );
  }
}
