enum KaiweUserRole {
  pupil,
  teacher;

  String get storageValue => name;

  String get label => switch (this) {
    KaiweUserRole.pupil => 'STUDENT',
    KaiweUserRole.teacher => 'TEACHER',
  };

  static KaiweUserRole fromStorageValue(String value) {
    return KaiweUserRole.values.firstWhere(
      (role) => role.storageValue == value,
      orElse: () => KaiweUserRole.teacher,
    );
  }
}

class KaiweUserProfile {
  const KaiweUserProfile({
    required this.firstName,
    required this.lastName,
    required this.role,
    this.avatarAsset,
  });

  final String firstName;
  final String lastName;
  final KaiweUserRole role;
  final String? avatarAsset;

  String get displayName {
    final trimmedFirst = firstName.trim();
    final trimmedLast = lastName.trim();
    if (trimmedFirst.isEmpty) {
      return trimmedLast;
    }
    if (trimmedLast.isEmpty) {
      return trimmedFirst;
    }
    return '$trimmedFirst $trimmedLast';
  }

  String get shortName {
    final trimmedFirst = firstName.trim();
    if (trimmedFirst.isNotEmpty) {
      return trimmedFirst;
    }
    return displayName;
  }
}
