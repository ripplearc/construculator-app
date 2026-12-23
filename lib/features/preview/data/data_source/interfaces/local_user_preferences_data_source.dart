// coverage:ignore-file

/// The signed-in user's preferences as the phone holds them.
abstract class LocalUserPreferencesDataSource {
  /// The stored JSON text of `users.user_preferences`, or null when the phone
  /// holds no profile.
  Future<String?> fetchUserPreferences();
}
