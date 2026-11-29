import 'dart:math';

class KaiweIdentifiers {
  const KaiweIdentifiers._();

  /// Generates a random 12-digit alphanumeric string.
  /// Used for course and package identifiers to prevent collisions.
  static String generate() {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(
      12,
      (index) => chars[random.nextInt(chars.length)],
    ).join();
  }
}
