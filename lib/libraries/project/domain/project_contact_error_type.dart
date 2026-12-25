// coverage:ignore-file
/// Why reading or adding a project contact failed.
enum ProjectContactErrorType {
  /// Another contact of the project already has the email.
  emailTaken,

  /// The name is empty or longer than the limit.
  invalidName,

  /// The text of an "other" role is longer than the limit.
  invalidRole,

  /// The email is empty or longer than the limit.
  invalidEmail,

  /// The phone could not read or write its own copy.
  storageError,
}
