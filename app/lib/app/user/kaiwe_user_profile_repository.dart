import 'package:flutter/foundation.dart';

import 'kaiwe_user_profile.dart';
import 'kaiwe_user_profile_store.dart';

class KaiweUserProfileRepository extends ChangeNotifier {
  KaiweUserProfileRepository({required KaiweUserProfileStore store})
    : _store = store,
      _profile = store.loadProfile();

  final KaiweUserProfileStore _store;
  KaiweUserProfile? _profile;

  KaiweUserProfile? get profile => _profile;

  bool get hasProfile => _profile != null;

  Future<void> saveProfile(KaiweUserProfile profile) async {
    await _store.saveProfile(profile);
    _profile = profile;
    notifyListeners();
  }

  Future<void> clearProfile() async {
    await _store.clearProfile();
    _profile = null;
    notifyListeners();
  }
}
