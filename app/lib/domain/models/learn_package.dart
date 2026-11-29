import 'course_draft.dart';
import 'learn_asset.dart';

class LearnPackage {
  const LearnPackage({
    required this.manifest,
    required this.course,
    this.assetBytes = const {},
  });

  final LearnManifest manifest;
  final CourseDraft course;
  final Map<String, List<int>> assetBytes;

  LearnPackage copyWith({
    LearnManifest? manifest,
    CourseDraft? course,
    Map<String, List<int>>? assetBytes,
  }) {
    return LearnPackage(
      manifest: manifest ?? this.manifest,
      course: course ?? this.course,
      assetBytes: assetBytes ?? this.assetBytes,
    );
  }
}

class LearnManifest {
  const LearnManifest({
    required this.packageId,
    required this.version,
    required this.entrypoint,
    required this.createdBy,
    required this.assets,
    this.status = LearnPackageStatus.draft,
  });

  final String packageId;
  final String version;
  final String entrypoint;
  final String createdBy;
  final List<LearnAsset> assets;
  final LearnPackageStatus status;

  LearnManifest copyWith({
    String? packageId,
    String? version,
    String? entrypoint,
    String? createdBy,
    List<LearnAsset>? assets,
    LearnPackageStatus? status,
  }) {
    return LearnManifest(
      packageId: packageId ?? this.packageId,
      version: version ?? this.version,
      entrypoint: entrypoint ?? this.entrypoint,
      createdBy: createdBy ?? this.createdBy,
      assets: assets ?? this.assets,
      status: status ?? this.status,
    );
  }

  factory LearnManifest.fromJson(Map<String, dynamic> json) {
    return LearnManifest(
      packageId: json['packageId'] as String,
      version: json['version'] as String,
      entrypoint: json['entrypoint'] as String,
      createdBy: json['createdBy'] as String,
      assets: (json['assets'] as List<dynamic>? ?? const [])
          .map((item) => LearnAsset.fromJson(item as Map<String, dynamic>))
          .toList(),
      status: LearnPackageStatus.fromJson(json['status'] as String?),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'packageId': packageId,
      'version': version,
      'entrypoint': entrypoint,
      'createdBy': createdBy,
      'status': status.name,
      'assets': assets.map((asset) => asset.toJson()).toList(),
    };
  }
}

enum LearnPackageStatus {
  draft,
  published,
  sample;

  static LearnPackageStatus fromJson(String? value) {
    return switch (value) {
      'published' => LearnPackageStatus.published,
      'sample' => LearnPackageStatus.sample,
      _ => LearnPackageStatus.draft,
    };
  }
}
