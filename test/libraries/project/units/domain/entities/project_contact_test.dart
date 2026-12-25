import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProjectContact contact({ProjectContactRole? role, String? otherRole}) =>
      ProjectContact(
        id: 'contact-1',
        projectId: 'project-1',
        name: 'Judy Smith',
        email: 'judy@example.com',
        role: role,
        otherRole: otherRole,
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
      expect(contact(role: ProjectContactRole.homeowner), isNot(contact()));
    });

    test('differs from a contact with other words for its role', () {
      expect(
        contact(role: ProjectContactRole.other, otherRole: 'Designer'),
        isNot(contact(role: ProjectContactRole.other)),
      );
    });
  });

  group('ProjectContactRole', () {
    test('lists the roles with the codes the server stores', () {
      expect(ProjectContactRole.values.map((role) => role.code), [
        'homeowner',
        'general_contractor',
        'property_manager',
        'architect',
        'subcontractor',
        'supplier',
        'other',
      ]);
    });

    test('keeps a code the app does not list', () {
      const role = ProjectContactRole('surveyor');

      expect(role.code, 'surveyor');
      expect(role, isNot(ProjectContactRole.other));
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
