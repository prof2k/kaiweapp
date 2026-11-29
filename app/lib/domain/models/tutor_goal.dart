class TutorGoal {
  const TutorGoal({
    required this.id,
    required this.description,
    required this.successCriteria,
  });

  final String id;
  final String description;
  final String successCriteria;

  factory TutorGoal.fromJson(Map<String, dynamic> json) {
    return TutorGoal(
      id: json['id'] as String,
      description: json['description'] as String,
      successCriteria: json['successCriteria'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'description': description,
      'successCriteria': successCriteria,
    };
  }
}
