import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'learn_package_file_store.dart';
import 'learn_package_store.dart';

Future<LearnPackageStore> loadLearnPackageStore(
  SharedPreferences preferences,
) async {
  final supportDirectory = await getApplicationSupportDirectory();
  final packageDirectory = Directory.fromUri(
    supportDirectory.uri.resolve('learn_packages/'),
  );
  return FileLearnPackageStore.open(
    directory: packageDirectory,
    preferences: preferences,
  );
}
