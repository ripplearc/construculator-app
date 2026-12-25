import 'package:characters/characters.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';

/// Checks the rules a contact has to meet before it is stored, and how two
/// emails compare.
///
/// Values are expected with the spaces at their ends already removed. The
/// format of an email is not checked here; the form that asks for it does that.
abstract final class ProjectContactValidator {
  static const _serverMaxTextCodePoints = 500;

  static final _asciiCapital = RegExp('[A-Z]');

  /// The first rule the values break, or null when they can be stored.
  ///
  /// The limits count visible characters. The server counts code points, so a
  /// value within them that the server would still refuse is refused too.
  static ProjectContactErrorType? validate({
    required String name,
    required String email,
    String? otherRole,
  }) {
    if (_isOutside(name, ProjectContact.maxNameLength) ||
        name.runes.length > _serverMaxTextCodePoints) {
      return ProjectContactErrorType.invalidName;
    }
    if (otherRole != null &&
        (otherRole.characters.length > ProjectContact.maxRoleLength ||
            otherRole.runes.length > _serverMaxTextCodePoints)) {
      return ProjectContactErrorType.invalidRole;
    }
    if (_isOutside(email, ProjectContact.maxEmailLength) ||
        email.runes.length > ProjectContact.maxEmailLength) {
      return ProjectContactErrorType.invalidEmail;
    }
    return null;
  }

  /// The form of [email] two contacts are compared by: the spaces at its ends
  /// removed, and the letters A to Z in lower case.
  ///
  /// Other letters are kept, because the phone and the server lower-case some
  /// of them differently and the server works out the same id from this form.
  static String emailKey(String email) => email.trim().replaceAllMapped(
    _asciiCapital,
    (match) => match.input.substring(match.start, match.end).toLowerCase(),
  );

  static bool _isOutside(String value, int maxLength) =>
      value.isEmpty || value.characters.length > maxLength;
}
