import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProjectContact contact({String? role}) => ProjectContact(
    id: 'contact-1',
    projectId: 'project-1',
    name: 'Judy Smith',
    email: 'judy@example.com',
    role: role,
  );

  ProjectContactFailure taken(String name) => ProjectContactFailure(
    errorType: ProjectContactErrorType.emailTaken,
    takenByName: name,
  );

  group('ProjectContact', () {
    test('is equal to a contact with the same values', () {
      expect(contact(), contact());
    });

    test('differs from a contact with another role', () {
      expect(contact(role: 'Owner'), isNot(contact()));
    });
  });

  group('ProjectContactFailure', () {
    test('is equal to a failure naming the same person', () {
      expect(taken('Judy Smith'), taken('Judy Smith'));
    });

    test('differs from a failure naming another person', () {
      expect(taken('Judy Smith'), isNot(taken('Ana')));
    });
  });
}
