class LearnAsset {
  const LearnAsset({
    required this.path,
    required this.mediaType,
    required this.description,
  });

  final String path;
  final String mediaType;
  final String description;

  factory LearnAsset.fromJson(Map<String, dynamic> json) {
    return LearnAsset(
      path: json['path'] as String,
      mediaType: json['mediaType'] as String,
      description: json['description'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'path': path, 'mediaType': mediaType, 'description': description};
  }
}
