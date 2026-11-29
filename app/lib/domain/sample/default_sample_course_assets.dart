import 'package:flutter/services.dart';

import '../models/learn_package.dart';
import '../services/learn_bundle_codec.dart';

class DefaultSampleCourseAssets {
  const DefaultSampleCourseAssets._();

  static const paths = [
    'assets/sample_courses/living-earth.learn',
    'assets/sample_courses/data-sense.learn',
    'assets/sample_courses/information-travels.learn',
  ];

  static Future<List<LearnPackage>> load({
    AssetBundle? bundle,
    LearnBundleCodec codec = const LearnBundleCodec(),
  }) async {
    final source = bundle ?? rootBundle;
    final packages = <LearnPackage>[];
    for (final path in paths) {
      final data = await source.load(path);
      final bytes = Uint8List.sublistView(data);
      final package = codec.decode(bytes);
      packages.add(
        package.copyWith(
          manifest: package.manifest.copyWith(
            status: LearnPackageStatus.sample,
          ),
        ),
      );
    }
    return packages;
  }
}
