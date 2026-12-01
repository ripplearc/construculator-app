// coverage:ignore-file
/// What the retry screen can do while the check-finished state is blocked.
abstract class BlockedRecovery {
  /// Whether the screen offers "Erase all data on this phone".
  Future<bool> shouldOfferErase();

  /// Retries the delete and the sign-in check, and completes when the retry
  /// has ended.
  Future<void> retry();

  /// Signs out and returns false only when the user is still signed in
  /// afterwards, so the screen shows an error. A logout that failed with no
  /// session left, for example offline, counts as signed out.
  Future<bool> signOut();

  /// Erases everything on the phone, and completes when the app must restart.
  /// The caller confirms with the user first.
  Future<void> erase();
}
