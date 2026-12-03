// Exam content model. Mirrors the Zod schema in
// apps/backend/supabase/functions/_shared/exam/schema.ts. The content is
// validated in CI there; here parsing is strict and fails loudly.

/// The CEFR levels of the MVP (CLAUDE.md §0).
enum Level { b1, b2, c1 }

/// The wire form of [Level]: `B1`, `B2`, `C1`.
extension LevelCode on Level {
  /// `B1`, `B2` or `C1`.
  String get code => name.toUpperCase();
  /// The level for the wire [code]. Throws a [FormatException] for anything else.
  static Level parse(String code) => Level.values.firstWhere((level) => level.code == code,
      orElse: () => throw FormatException('unknown level $code'));
}

/// The two candidates. A opens Parts 1 and 2 (CLAUDE.md §4).
enum Role { a, b }

/// The wire form of [Role] and its counterpart.
extension RoleCode on Role {
  /// `A` or `B`.
  String get code => name.toUpperCase();
  /// The other candidate.
  Role get other => this == Role.a ? Role.b : Role.a;
}

/// What a step is: the reader alone (`narration`), one candidate's turn
/// (`turn`, Parts 1-2) or a conversation (`open`, Parts 3-4).
enum StepKind { narration, turn, open }

/// Who the reader addresses. `both` only exists in open steps.
enum Target { a, b, both }

/// The [Target] of a step's `target` field.
///
/// Throws a [FormatException] for anything but `A`, `B` or `both`.
Target _target(Object? value) => switch (value) {
      'A' => Target.a,
      'B' => Target.b,
      'both' => Target.both,
      _ => throw FormatException('bad target $value'),
    };

/// One step of an exam: what the reader says and what follows.
class ExamStep {
  /// A step as the content JSON describes it.
  const ExamStep({
    required this.id,
    required this.kind,
    required this.text,
    required this.audio,
    required this.audioMs,
    this.target,
    this.durationSec = 0,
    this.prepSec = 0,
    this.assets = const [],
    this.diagram,
  });

  /// The step id, unique within the exam.
  final String id;

  /// Narration, turn or open.
  final StepKind kind;

  /// What the reader says (shown with "See text").
  final String text;

  /// The voice-less R2 key of the reader audio (`audio/{level}/{exam}/{step}.mp3`).
  final String audio;

  /// The measured length of the reader audio.
  final int audioMs;

  /// Who the reader addresses; null for a narration.
  final Target? target;

  /// The speaking window after the reader; 0 for a narration.
  final int durationSec;

  /// Silent thinking time after the reader finishes (mics closed).
  final int prepSec;

  /// The Part 2 photos of this turn.
  final List<String> assets;

  /// The Part 3 diagram this step shows.
  final String? diagram;

  /// Parses a step of the content JSON. Throws on a missing or mistyped field.
  factory ExamStep.fromJson(Map<String, Object?> json) {
    final kind = StepKind.values.byName(json['kind']! as String);
    return ExamStep(
      id: json['id']! as String,
      kind: kind,
      text: json['text']! as String,
      audio: json['audio']! as String,
      audioMs: json['audioMs']! as int,
      target: kind == StepKind.narration ? null : _target(json['target']),
      durationSec: (json['durationSec'] as int?) ?? 0,
      prepSec: (json['prepSec'] as int?) ?? 0,
      assets: ((json['assets'] as List<Object?>?) ?? const []).cast<String>(),
      diagram: json['diagram'] as String?,
    );
  }
}

/// One of the four parts of an exam.
class Part {
  /// A part with its steps in order.
  const Part({required this.index, required this.title, required this.steps});

  /// 1 to 4.
  final int index;

  /// The part's name in the content (Interview, Long turn…).
  final String title;

  /// The steps, in the order the reader goes through them.
  final List<ExamStep> steps;

  /// Parses a part of the content JSON. Throws on a missing or mistyped field.
  factory Part.fromJson(Map<String, Object?> json) => Part(
        index: json['index']! as int,
        title: json['title']! as String,
        steps: (json['steps']! as List<Object?>)
            .map((step) => ExamStep.fromJson(step! as Map<String, Object?>))
            .toList(growable: false),
      );
}

/// A whole exam, parsed strictly from its bundled JSON.
class Exam {
  /// An exam with its four parts.
  const Exam({
    required this.id,
    required this.level,
    required this.version,
    required this.topic,
    required this.parts,
  });

  /// The exam id (also its file name).
  final String id;

  /// Its level.
  final Level level;

  /// The content version of this exam.
  final int version;

  /// The topic, shared by Parts 3 and 4.
  final String topic;

  /// The four parts, in order.
  final List<Part> parts;

  /// Parses an exam file. Throws a [FormatException] unless it has exactly 4
  /// parts, and on any missing or mistyped field.
  factory Exam.fromJson(Map<String, Object?> json) {
    final parts = (json['parts']! as List<Object?>)
        .map((part) => Part.fromJson(part! as Map<String, Object?>))
        .toList(growable: false);
    if (parts.length != 4) throw const FormatException('an exam has 4 parts');
    return Exam(
      id: json['id']! as String,
      level: LevelCode.parse(json['level']! as String),
      version: json['version']! as int,
      topic: json['topic']! as String,
      parts: parts,
    );
  }

  /// The step with [id]. Throws a [StateError] when there is none.
  ExamStep step(String id) => parts.expand((part) => part.steps).firstWhere((step) => step.id == id);
}

/// Part 3 bubble diagram: drawn natively, never an image.
class Diagram {
  /// A diagram with its five prompts.
  const Diagram({
    required this.id,
    required this.centralQuestion,
    required this.prompts,
    required this.decisionQuestion,
  });

  /// The diagram id (the exam's id for generated exams).
  final String id;

  /// The question in the middle bubble.
  final String centralQuestion;

  /// The five ideas around it.
  final List<String> prompts;

  /// The question of the decision minute (B2/C1).
  final String decisionQuestion;

  /// Parses a diagram file. Throws a [FormatException] unless it has exactly
  /// 5 prompts, and on any missing or mistyped field.
  factory Diagram.fromJson(Map<String, Object?> json) {
    final prompts = (json['prompts']! as List<Object?>).cast<String>();
    if (prompts.length != 5) throw const FormatException('a diagram has 5 prompts');
    return Diagram(
      id: json['id']! as String,
      centralQuestion: json['centralQuestion']! as String,
      prompts: prompts,
      decisionQuestion: json['decisionQuestion']! as String,
    );
  }

  /// The diagram as JSON, the same shape it is read from.
  Map<String, Object?> toJson() => {
        'id': id,
        'centralQuestion': centralQuestion,
        'prompts': prompts,
        'decisionQuestion': decisionQuestion,
      };
}
