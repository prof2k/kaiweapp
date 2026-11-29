class MasteryRule {
  const MasteryRule({
    required this.threshold,
    required this.requiredCorrectAnswers,
  });

  final double threshold;
  final int requiredCorrectAnswers;

  factory MasteryRule.fromJson(Map<String, dynamic> json) {
    return MasteryRule(
      threshold: (json['threshold'] as num).toDouble(),
      requiredCorrectAnswers: json['requiredCorrectAnswers'] as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'threshold': threshold,
      'requiredCorrectAnswers': requiredCorrectAnswers,
    };
  }
}
