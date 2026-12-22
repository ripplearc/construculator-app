import 'package:construculator/libraries/powersync/models/project_contact_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ProjectContactId.of', () {
    String id({String projectId = 'ABC', String emailKey = 'a@x.com'}) =>
        ProjectContactId.of(projectId: projectId, emailKey: emailKey);

    test('gives the same id on every phone and in every release', () {
      expect(id(), '0e8db987-7300-5d0a-b33d-e0714511428c');
    });

    test('gives the id the database works out for a real project', () {
      expect(
        id(
          projectId: '33333333-3333-3333-3333-333333333333',
          emailKey: 'judy@example.com',
        ),
        'f548b421-3731-58b3-ac01-4e1b6551b22b',
      );
    });

    test('ignores the case of the project id', () {
      expect(id(projectId: 'abc'), id());
    });

    test('differs by project and by email', () {
      expect(id(projectId: 'abd'), isNot(id()));
      expect(id(emailKey: 'b@x.com'), isNot(id()));
    });
  });
}
