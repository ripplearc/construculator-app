import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/data/models/professional_role.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';

/// Interface for shared auth library, provides functionality
/// for user authentication and basic profile management.
abstract class AuthManager {
  /// Used to get the current user's credentials
  ///
  /// Returns an [AuthResult] of [UserCredential] with the current user's credentials.
  AuthResult<UserCredential?> getCurrentCredentials();

  /// Used to get the user profile
  ///
  /// [credentialId] - The credential ID of the user.
  ///
  /// Returns an [AuthResult] of [User] with the user profile or null if the user is not found.
  Future<AuthResult<User?>> getUserProfile(String credentialId);

  /// Returns the profile id (`users.id`) of the signed-in user.
  ///
  /// Projects and memberships link to this id, not to the sign-in id of
  /// [getCurrentCredentials]. The data is null when nobody is signed in or the
  /// account has no profile yet. Unlike [getUserProfile], it announces nothing
  /// on the auth notifier.
  Future<AuthResult<String?>> getCurrentProfileId();

  /// Used to create a new user profile
  ///
  /// [user] - The user profile to create.
  ///
  /// Returns an [AuthResult] of [User] with the created user profile.
  Future<AuthResult<User?>> createUserProfile(User user);

  /// Used to update the user profile
  ///
  /// [user] - The user profile to update.
  ///
  /// Returns an [AuthResult] of [User] with the updated user profile.
  Future<AuthResult<User?>> updateUserProfile(User user);

  /// Used to set one top-level key of the signed-in user's
  /// `user_preferences`, leaving every other key as the server holds it, so a
  /// copy of the profile that is out of date cannot write old values back.
  ///
  /// [key] - The `user_preferences` key to set.
  /// [value] - The JSON object stored under [key], replacing the old one.
  ///
  /// Returns an [AuthResult] of [User] with the updated profile, which is
  /// also announced on `onUserProfileChanged`. When the signed-in user has no
  /// profile the result holds null and nothing is announced, because a null
  /// profile reads as "no account" to the listeners.
  Future<AuthResult<User?>> mergeUserPreference(
    String key,
    Map<String, dynamic> value,
  );

  /// Used to update the user password
  ///
  /// [password] - The new password of the user.
  ///
  /// Returns an [AuthResult] of [UserCredential] with the updated user password.
  Future<AuthResult<UserCredential?>> updateUserPassword(String password);

  /// Used to update the user email
  ///
  /// [email] - The new email of the user.
  ///
  /// Returns an [AuthResult] of [UserCredential] with the updated user email.
  Future<AuthResult<UserCredential?>> updateUserEmail(String email);

  /// Logs in a user with email and password.
  ///
  /// [email] - The email of the user.
  /// [password] - The password of the user.
  ///
  /// Returns an [AuthResult] of [UserCredential] with the result of the login.
  Future<AuthResult<UserCredential>> loginWithEmail(
    String email,
    String password,
  );

  /// Registers a new user with email and password.
  ///
  /// [email] - The email of the user.
  /// [password] - The password of the user.
  ///
  /// Returns an [AuthResult] of [UserCredential] with the result of the registration.
  Future<AuthResult<UserCredential>> registerWithEmail(
    String email,
    String password,
  );

  /// Sends a 6-digit OTP (One-Time Password) to the specified address.
  ///
  /// [address] - The address(email or phone) to send the OTP to.
  /// [receiver] - The receiver of the OTP of type [OtpReceiver].
  ///
  /// Returns an [AuthResult] with the status of the OTP sending.
  Future<AuthResult> sendOtp(String address, OtpReceiver receiver);

  /// Verifies an OTP code sent to an address.
  ///
  /// [address] - The address(email or phone) to send the OTP to.
  /// [otp] - The OTP code to verify.
  /// [receiver] - The receiver of the OTP of type [OtpReceiver].
  ///
  /// Returns an [AuthResult] of [UserCredential] with the result of the OTP verification.
  Future<AuthResult<UserCredential>> verifyOtp(
    String address,
    String otp,
    OtpReceiver receiver,
  );

  /// Sends a password reset email to the user.
  ///
  /// [email] - The email of the user.
  ///
  /// Returns a bool [AuthResult] with the result of the password reset.
  Future<AuthResult<bool>> resetPassword(String email);

  /// Checks if an email is already registered.
  ///
  /// [email] - The email of the user.
  ///
  /// Returns a bool [AuthResult] with the result of the email registration check.
  Future<AuthResult<bool>> isEmailRegistered(String email);

  /// Logs out the current user.
  Future<AuthResult<void>> logout();

  /// Checks if a user is currently authenticated.
  ///
  /// Answers at once from the stored session. On a restart that session exists
  /// before the sign-in check has added the session module, so a route that
  /// reads per-user objects must use [isAuthenticatedOnceChecked] instead.
  bool isAuthenticated();

  /// Waits until the sign-in check has finished for the signed-in user, then
  /// says whether someone is signed in. Per-user objects may be read once it
  /// completes with true.
  ///
  /// Completes with false at once when nobody is signed in, and when the next
  /// finished value is for nobody or for another user, or the check state
  /// closes.
  /// Stays pending while the check runs or is blocked.
  Future<bool> isAuthenticatedOnceChecked();

  /// Returns an [AuthResult] of [List<ProfessionalRole>] with the list of professional roles.
  Future<AuthResult<List<ProfessionalRole>>> getProfessionalRoles();

  /// Stops listening to Supabase auth state changes. After this call they no
  /// longer reach the auth notifier. Call it when the manager is torn down.
  ///
  /// Safe to call more than once. After this call, sign-in and sign-out
  /// from Supabase no longer reach the app, so do not use this manager again.
  Future<void> dispose();
}
