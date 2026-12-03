/// The guided feedback rubric (Design 2.0 §9.2 #4): each candidate privately
/// scores the other 1–5 on the four usual speaking criteria. Only the person
/// rated sees it. Not an official mark: a nudge towards concrete feedback.
enum Criterion { grammar, discourse, pronunciation, interaction }

/// The scores one candidate gives the other (each [min]..[max]); a criterion
/// can be left out.
class PeerRating {
  /// A rating with the given [scores].
  const PeerRating({this.scores = const {}});

  /// The score of each rated criterion.
  final Map<Criterion, int> scores;

  /// The lowest and highest score.
  static const min = 1, max = 5;

  /// The score for [criterion], or null when not given.
  int? of(Criterion criterion) => scores[criterion];
  /// Whether no criterion has been scored yet.
  bool get isEmpty => scores.isEmpty;

  /// A copy with [criterion] scored [score]. Throws an [ArgumentError] outside [min]..[max].
  PeerRating withScore(Criterion criterion, int score) {
    if (score < min || score > max) throw ArgumentError.value(score, 'score', 'must be $min..$max');
    return PeerRating(scores: {...scores, criterion: score});
  }

  /// Column names in public.peer_ratings.
  static const column = {
    Criterion.grammar: 'grammar',
    Criterion.discourse: 'discourse',
    Criterion.pronunciation: 'pronunciation',
    Criterion.interaction: 'interaction',
  };

  /// The scores as `peer_ratings` columns; a missing one is null.
  Map<String, Object?> toRow() => {for (final criterion in Criterion.values) column[criterion]!: scores[criterion]};

  /// Reads a `peer_ratings` row; columns that are not integers are left out.
  static PeerRating fromRow(Map<String, Object?> row) => PeerRating(scores: {
        for (final criterion in Criterion.values)
          if (row[column[criterion]] is int) criterion: row[column[criterion]]! as int,
      });
}

/// Averages of the ratings received (each criterion over the ratings that scored it).
class FeedbackSummary {
  /// A summary of [count] ratings.
  const FeedbackSummary({this.count = 0, this.averages = const {}});

  /// How many ratings scored at least one criterion.
  final int count;

  /// The average of each criterion that was scored at least once.
  final Map<Criterion, double> averages;

  /// Summarises [ratings], skipping the empty ones.
  factory FeedbackSummary.of(List<PeerRating> ratings) {
    final rated = ratings.where((rating) => !rating.isEmpty).toList();
    final averages = <Criterion, double>{};
    for (final criterion in Criterion.values) {
      final scores = [for (final rating in rated) ?rating.of(criterion)];
      if (scores.isNotEmpty) averages[criterion] = scores.reduce((a, b) => a + b) / scores.length;
    }
    return FeedbackSummary(count: rated.length, averages: averages);
  }
}
