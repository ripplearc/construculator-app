import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/project_contact_name_comparator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ProjectContact contact(String name, [String email = 'a@x.com']) =>
      ProjectContact(id: name, projectId: 'p', name: name, email: email);

  List<String> sorted(List<String> names) => [
    for (final sortedContact
        in names.map(contact).toList()
          ..sort(ProjectContactNameComparator.compare))
      sortedContact.name,
  ];

  group('compare', () {
    test('ignores case', () {
      expect(sorted(['bo', 'Zed', 'Ana']), ['Ana', 'bo', 'Zed']);
    });

    test('sorts an accented letter with its plain letter', () {
      expect(sorted(['Zoe', 'Álvaro', 'Eve', 'Émile', 'Aaron']), [
        'Aaron',
        'Álvaro',
        'Émile',
        'Eve',
        'Zoe',
      ]);
    });

    test('ignores an accent typed as a separate mark', () {
      expect(sorted(['Zoe', 'E\u0301mile', 'Eve']), [
        'E\u0301mile',
        'Eve',
        'Zoe',
      ]);
    });

    test('sorts a joined letter as its two letters', () {
      expect(sorted(['Af', 'Æ', 'Ad']), ['Ad', 'Æ', 'Af']);
    });

    test('sorts a Vietnamese letter with its plain letter', () {
      expect(sorted(['Zoe', 'Vincent', 'Việt', 'Bob', 'Ấn']), [
        'Ấn',
        'Bob',
        'Việt',
        'Vincent',
        'Zoe',
      ]);
    });

    test('sorts two contacts of one name by email, case ignored', () {
      expect(
        ProjectContactNameComparator.compare(
          contact('Ana', 'B@x.com'),
          contact('Ana', 'a@x.com'),
        ),
        isPositive,
      );
    });
  });
}
