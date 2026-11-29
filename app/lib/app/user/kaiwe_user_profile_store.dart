import 'package:shared_preferences/shared_preferences.dart';

import 'kaiwe_user_profile.dart';

abstract interface class KaiweUserProfileStore {
  KaiweUserProfile? loadProfile();

  Future<void> saveProfile(KaiweUserProfile profile);

  Future<void> clearProfile();
}

class SharedPreferencesUserProfileStore implements KaiweUserProfileStore {
  const SharedPreferencesUserProfileStore(this._preferences);

  static const _firstNameKey = 'kaiwe.user.first_name';
  static const _lastNameKey = 'kaiwe.user.last_name';
  static const _roleKey = 'kaiwe.user.role';
  static const _avatarAssetKey = 'kaiwe.user.avatar_asset';

  final SharedPreferences _preferences;

  @override
  KaiweUserProfile? loadProfile() {
    final firstName = _preferences.getString(_firstNameKey)?.trim() ?? '';
    final lastName = _preferences.getString(_lastNameKey)?.trim() ?? '';
    final roleValue = _preferences.getString(_roleKey);
    final avatarAsset = _preferences.getString(_avatarAssetKey)?.trim();

    if (firstName.isEmpty || roleValue == null) {
      return null;
    }

    return KaiweUserProfile(
      firstName: firstName,
      lastName: lastName,
      role: KaiweUserRole.fromStorageValue(roleValue),
      avatarAsset: avatarAsset?.isEmpty ?? true ? null : avatarAsset,
    );
  }

  @override
  Future<void> saveProfile(KaiweUserProfile profile) async {
    await _preferences.setString(_firstNameKey, profile.firstName.trim());
    await _preferences.setString(_lastNameKey, profile.lastName.trim());
    await _preferences.setString(_roleKey, profile.role.storageValue);
    final avatarAsset = profile.avatarAsset?.trim();
    if (avatarAsset == null || avatarAsset.isEmpty) {
      await _preferences.remove(_avatarAssetKey);
    } else {
      await _preferences.setString(_avatarAssetKey, avatarAsset);
    }
  }

  @override
  Future<void> clearProfile() async {
    await _preferences.remove(_firstNameKey);
    await _preferences.remove(_lastNameKey);
    await _preferences.remove(_roleKey);
    await _preferences.remove(_avatarAssetKey);
  }
}

class MemoryUserProfileStore implements KaiweUserProfileStore {
  MemoryUserProfileStore([this._profile]);

  KaiweUserProfile? _profile;

  @override
  KaiweUserProfile? loadProfile() => _profile;

  @override
  Future<void> saveProfile(KaiweUserProfile profile) async {
    _profile = profile;
  }

  @override
  Future<void> clearProfile() async {
    _profile = null;
  }
}
