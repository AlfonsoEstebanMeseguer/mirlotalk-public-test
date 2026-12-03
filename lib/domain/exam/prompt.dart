/// Part 2 instructions shown like the real candidate booklet: the questions
/// apart from the rest (D-052). Display only: the content, its audio and
/// audioMs never change, and [PromptParts.text] rebuilds the exact original.
///
///   "Candidate A, … Choose two of the pictures and say what X, and how Y."
///   -> lead "Candidate A, … Choose two of the pictures and say"
///      questions ["what X", "how Y"]
class PromptParts {
  /// A prompt split into its [lead] and [questions].
  const PromptParts(this.lead, this.questions);

  /// Everything up to and including "and say".
  final String lead;

  /// The questions, without the joining ", and ".
  final List<String> questions;

  // Up to the first " and say ", then the questions, ending in a full stop.
  static final _shape = RegExp(r'^(.*? and say) (.+)\.$', dotAll: true);

  /// Null when [text] does not have that shape (B1, the questions to the
  /// partner, any future wording): the card then shows the text as it is.
  static PromptParts? parse(String text) {
    final match = _shape.firstMatch(text);
    if (match == null) return null;
    final questions = match.group(2)!.split(', and ');
    if (questions.any((question) => question.trim().isEmpty)) return null;
    final parts = PromptParts(match.group(1)!, questions);
    return parts.text == text ? parts : null;
  }

  /// The original sentence, character for character.
  String get text => '$lead ${questions.join(', and ')}.';
}
