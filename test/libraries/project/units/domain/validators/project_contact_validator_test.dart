import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:construculator/libraries/project/domain/validators/project_contact_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProjectContactErrorType? validate({
    String name = 'Ana',
    String email = 'a@x.com',
    String? otherRole,
  }) => ProjectContactValidator.validate(
    name: name,
    email: email,
    otherRole: otherRole,
  );

  group('validate', () {
    test('accepts a name, an email and no words for a role', () {
      expect(validate(), isNull);
    });

    test('accepts each value at its limit', () {
      expect(
        validate(name: 'n' * 60, otherRole: 'r' * 40, email: 'e' * 254),
        isNull,
      );
    });

    test('refuses an empty name and one over 60 characters', () {
      expect(validate(name: ''), ProjectContactErrorType.invalidName);
      expect(validate(name: 'n' * 61), ProjectContactErrorType.invalidName);
    });

    test('refuses role words over 40 characters', () {
      expect(
        validate(otherRole: 'r' * 41),
        ProjectContactErrorType.invalidRole,
      );
    });

    test('refuses an empty email and one over 254 characters', () {
      expect(validate(email: ''), ProjectContactErrorType.invalidEmail);
      expect(validate(email: 'e' * 255), ProjectContactErrorType.invalidEmail);
    });

    test('refuses values with more code points than the server takes', () {
      String accented(int characters, int marks) =>
          ('a${'\u0301' * marks}') * characters;

      expect(
        validate(name: accented(50, 9), otherRole: accented(25, 19)),
        isNull,
      );
      expect(
        validate(name: '${accented(50, 9)}a'),
        ProjectContactErrorType.invalidName,
      );
      expect(
        validate(otherRole: '${accented(25, 19)}a'),
        ProjectContactErrorType.invalidRole,
      );
      expect(validate(email: accented(127, 1)), isNull);
      expect(
        validate(email: '${accented(127, 1)}a'),
        ProjectContactErrorType.invalidEmail,
      );
    });

    test('counts visible characters, not code units', () {
      const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}';

      expect(validate(name: family * 60, otherRole: family * 40), isNull);
      expect(validate(name: family * 61), ProjectContactErrorType.invalidName);
    });
  });

  group('emailKey', () {
    test('removes the spaces at the ends and ignores case', () {
      expect(ProjectContactValidator.emailKey('  Ana@X.COM '), 'ana@x.com');
    });

    test('keeps the case of letters other than A to Z', () {
      expect(
        ProjectContactValidator.emailKey('AZ\u00C9@x.com'),
        'az\u00C9@x.com',
      );
    });
  });
}
