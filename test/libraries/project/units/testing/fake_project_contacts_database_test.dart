import 'package:construculator/libraries/project/testing/fake_project_contacts_database.dart';
import 'package:flutter_test/flutter_test.dart';

const _select = 'SELECT * FROM project_contacts WHERE project_id = ?';
const _insert = 'INSERT INTO project_contacts (id, project_id) VALUES (?, ?)';

void main() {
  late FakeProjectContactsDatabase database;

  setUp(() => database = FakeProjectContactsDatabase());

  test('reads back the rows of the project it is asked for', () async {
    await database.execute(_insert, ['1', 'project-1']);
    await database.execute(_insert, ['2', 'project-2']);

    expect(await database.getAll(_select, ['project-1']), [
      {'id': '1', 'project_id': 'project-1'},
    ]);
  });

  test('refuses a second row with an id', () async {
    await database.execute(_insert, ['1', 'project-1']);

    await expectLater(
      database.execute(_insert, ['1', 'project-1']),
      throwsStateError,
    );
    expect(database.rows, hasLength(1));
  });

  test('refuses a read it does not emulate', () async {
    await expectLater(
      database.getAll('SELECT * FROM project_contacts WHERE id = ?', ['1']),
      throwsStateError,
    );
  });

  test('refuses a statement that is not an insert', () async {
    await expectLater(database.execute(_select, ['p']), throwsStateError);
  });

  test('stores the row written meanwhile and fails the insert', () async {
    database.rowWrittenDuringNextInsert = {'id': '9', 'project_id': 'p'};

    await expectLater(database.execute(_insert, ['1', 'p']), throwsStateError);
    expect(database.rows, [
      {'id': '9', 'project_id': 'p'},
    ]);
  });

  test('sends a watcher the rows again after each change', () async {
    final lengths = <int>[];
    final subscription = database
        .watch(_select, parameters: ['p'])
        .listen((rows) => lengths.add(rows.length));
    await database.firstWatch;

    final done = expectLater(
      database.watch(_select, parameters: ['p']).map((rows) => rows.length),
      emitsInOrder([0, 1, 1]),
    );
    database.deliver({'id': '1', 'project_id': 'p'});
    database.touch();
    await done;

    expect(lengths, [0, 1, 1]);
    await subscription.cancel();
  });
}
