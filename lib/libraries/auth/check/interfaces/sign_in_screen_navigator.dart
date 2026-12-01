// coverage:ignore-file
/// Moves the app to the sign-in screen when the session ended without a screen
/// asking for it, such as an expired session.
abstract class SignInScreenNavigator {
  /// Shows the sign-in screen and completes once the router has moved there.
  Future<void> show();
}
