import 'dart:io';

import 'package:kaiwe/domain/sample/flagship_sample_packages.dart';
import 'package:kaiwe/domain/services/learn_bundle_codec.dart';

void main() {
  final outputDirectory = Directory('assets/sample_courses');
  outputDirectory.createSync(recursive: true);

  const codec = LearnBundleCodec();
  const paths = [
    'assets/sample_courses/living-earth.learn',
    'assets/sample_courses/data-sense.learn',
    'assets/sample_courses/information-travels.learn',
  ];
  final packages = flagshipSamplePackages;
  if (packages.length != paths.length) {
    throw StateError('Sample package and asset path counts do not match.');
  }

  for (var index = 0; index < packages.length; index++) {
    final file = File(paths[index]);
    file.writeAsBytesSync(codec.encode(packages[index]));
  }
}
