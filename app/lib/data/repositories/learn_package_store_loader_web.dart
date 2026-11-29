import 'package:shared_preferences/shared_preferences.dart';

import 'learn_package_store.dart';

Future<LearnPackageStore> loadLearnPackageStore(
  SharedPreferences preferences,
) async {
  return SharedPreferencesLearnPackageStore(preferences);
}
