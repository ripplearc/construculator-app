import 'package:construculator/features/preview/presentation/bloc/prepared_for_bloc/prepared_for_bloc.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PreparedForEvent', () {
    const started = PreparedForStarted(
      projectId: 'p1',
      estimateId: 'e1',
      currentName: 'Judy Smith',
    );

    test('a start is told apart by its project, estimate and name', () {
      expect(
        started,
        const PreparedForStarted(
          projectId: 'p1',
          estimateId: 'e1',
          currentName: 'Judy Smith',
        ),
      );
      for (final other in const [
        PreparedForStarted(
          projectId: 'p2',
          estimateId: 'e1',
          currentName: 'Judy Smith',
        ),
        PreparedForStarted(
          projectId: 'p1',
          estimateId: 'e2',
          currentName: 'Judy Smith',
        ),
        PreparedForStarted(projectId: 'p1', estimateId: 'e1'),
      ]) {
        expect(started, isNot(other));
      }
    });

    test('a pick is told apart by its name', () {
      expect(
        const PreparedForNamePicked('Judy Smith'),
        const PreparedForNamePicked('Judy Smith'),
      );
      expect(
        const PreparedForNamePicked('Judy Smith'),
        isNot(const PreparedForNamePicked('Mike Rivera')),
      );
    });

    test('a removal carries nothing to compare', () {
      expect(const PreparedForNameRemoved().props, isEmpty);
    });
  });

  group('PreparedForRow', () {
    PreparedForRow row({
      String contactId = 'c1',
      String name = 'Judy Smith',
      String initials = 'JS',
      ProjectContactRole role = ProjectContactRole.homeowner,
      String otherRole = 'Owner',
      String email = 'judy@example.com',
      bool selected = false,
    }) => PreparedForRow(
      contactId: contactId,
      name: name,
      initials: initials,
      role: role,
      otherRole: otherRole,
      email: email,
      selected: selected,
    );

    test('is equal to a row with the same values', () {
      expect(row(), row());
    });

    <String, PreparedForRow>{
      'contact': row(contactId: 'c2'),
      'name': row(name: 'Mike Rivera'),
      'initials': row(initials: 'MR'),
      'role': row(role: ProjectContactRole.architect),
      'own words for the role': row(otherRole: 'Landlord'),
      'email': row(email: 'mike@example.com'),
      'mark': row(selected: true),
    }.forEach((field, other) {
      test('differs from a row with another $field', () {
        expect(row(), isNot(other));
      });
    });
  });
}
