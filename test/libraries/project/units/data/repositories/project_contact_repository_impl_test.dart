import 'dart:async';

import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/powersync/models/project_contact_id.dart';
import 'package:construculator/libraries/project/data/data_source/powersync_local_project_contact_data_source.dart';
import 'package:construculator/libraries/project/data/repositories/project_contact_repository_impl.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact.dart';
import 'package:construculator/libraries/project/domain/entities/project_contact_role.dart';
import 'package:construculator/libraries/project/domain/project_contact_error_type.dart';
import 'package:construculator/libraries/project/testing/fake_project_contacts_database.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/sentry_text_expectations.dart';

const _project = 'project-1';

Map<String, Object?> _row({
  required String id,
  required String name,
  required String email,
  String projectId = _project,
  String? role,
  String? otherRole,
}) => {
  'id': id,
  'project_id': projectId,
  'name': name,
  'role': role,
  'other_role': otherRole,
  'email': email,
};

Failure _failure(ProjectContactErrorType type, {String? takenByName}) =>
    ProjectContactFailure(errorType: type, takenByName: takenByName);

void main() {
  late FakeProjectContactsDatabase phone;
  late ProjectContactRepositoryImpl repository;

  setUp(() {
    phone = FakeProjectContactsDatabase();
    // ignore: no_direct_instantiation, reason: the real chain under test
    repository = ProjectContactRepositoryImpl(
      // ignore: no_direct_instantiation, reason: the real chain under test
      dataSource: PowerSyncLocalProjectContactDataSource(
        database: phone,
        clock: FakeClockImpl(DateTime.utc(2026, 12, 22, 9)),
      ),
    );
  });

  Future<List<ProjectContact>> contacts() async {
    final first = await repository.watchContacts(_project).first;
    return first.getRightOrNull() ?? fail('expected contacts');
  }

  group('watchContacts', () {
    test('emits no contacts for a project that has none', () async {
      expect(await contacts(), isEmpty);
    });

    test('sorts by name with case ignored', () async {
      phone
        ..deliver(_row(id: '1', name: 'bob', email: 'b@x.com'))
        ..deliver(_row(id: '2', name: 'Carl', email: 'c@x.com'))
        ..deliver(_row(id: '3', name: 'Alice', email: 'a@x.com'));

      expect((await contacts()).map((c) => c.name), ['Alice', 'bob', 'Carl']);
    });

    test('sorts two contacts of one name by email', () async {
      phone
        ..deliver(_row(id: '1', name: 'Ana', email: 'Zed@x.com'))
        ..deliver(_row(id: '2', name: 'ana', email: 'amy@x.com'));

      expect((await contacts()).map((c) => c.email), [
        'amy@x.com',
        'Zed@x.com',
      ]);
    });

    test('leaves out the contacts of another project', () async {
      phone.deliver(
        _row(id: '1', name: 'Ana', email: 'a@x.com', projectId: 'project-2'),
      );

      expect(await contacts(), isEmpty);
    });

    test('reads every field, with a blank role as none', () async {
      phone
        ..deliver(
          _row(id: '1', name: 'Ana', email: 'a@x.com', role: '', otherRole: ''),
        )
        ..deliver(
          _row(
            id: '2',
            name: 'Bo',
            email: 'b@x.com',
            role: 'other',
            otherRole: 'Designer',
          ),
        );

      expect(await contacts(), const [
        ProjectContact(
          id: '1',
          projectId: _project,
          name: 'Ana',
          email: 'a@x.com',
        ),
        ProjectContact(
          id: '2',
          projectId: _project,
          name: 'Bo',
          email: 'b@x.com',
          role: ProjectContactRole.other,
          otherRole: 'Designer',
        ),
      ]);
    });

    test('lists a contact whose role code the app does not know', () async {
      phone.deliver(
        _row(id: '1', name: 'Ana', email: 'a@x.com', role: 'surveyor'),
      );

      expect(
        (await contacts()).single.role,
        const ProjectContactRole('surveyor'),
      );
    });

    test('emits again when a contact is added', () async {
      final names = repository
          .watchContacts(_project)
          .map(
            (result) => result.fold(
              (failure) => fail('$failure'),
              (contacts) => contacts.map((c) => c.name),
            ),
          );
      final expectation = expectLater(
        names,
        emitsInOrder([
          isEmpty,
          ['Ana'],
        ]),
      );

      await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
      );

      await expectation;
    });

    test('does not emit again for unchanged rows', () async {
      final emissions = <int?>[];
      final oneContact = Completer<void>();
      final twoContacts = Completer<void>();
      final subscription = repository.watchContacts(_project).listen((result) {
        emissions.add(
          result.fold((failure) => null, (contacts) => contacts.length),
        );
        if (emissions.last == 1 && !oneContact.isCompleted) {
          oneContact.complete();
        }
        if (emissions.last == 2) twoContacts.complete();
      });
      await phone.firstWatch;
      phone.deliver(_row(id: '1', name: 'Ana', email: 'a@x.com'));
      await oneContact.future;

      phone.touch();
      phone.deliver(_row(id: '2', name: 'Bo', email: 'b@x.com'));
      await twoContacts.future;

      expect(emissions, [0, 1, 2]);
      await subscription.cancel();
    });

    test('holds the estimate sync stream while it is listened to', () async {
      final subscription = repository.watchContacts(_project).listen((_) {});
      await phone.firstWatch;
      expect(phone.syncStreamCalls, ['user_cost_estimates']);
      expect(phone.syncStreamUnsubscribes, isEmpty);

      await subscription.cancel();

      expect(phone.syncStreamUnsubscribes, ['user_cost_estimates']);
    });

    test('releases a stream activated after the watch was cancelled', () async {
      final activation = Completer<void>();
      phone
        ..syncStreamActivationGate = activation
        ..syncStreamInvokedSignal = Completer<void>()
        ..syncStreamUnsubscribeSignal = Completer<void>();
      final subscription = repository.watchContacts(_project).listen((_) {});
      await phone.syncStreamInvokedSignal!.future;

      await subscription.cancel();
      activation.complete();
      await phone.syncStreamUnsubscribeSignal!.future;

      expect(phone.watchCalls, isEmpty);
    });

    test('emits a storage failure when the stream cannot be activated', () {
      phone.syncStreamError = StateError('no database');

      expect(
        repository
            .watchContacts(_project)
            .map((result) => result.getLeftOrNull()),
        emitsInOrder([
          _failure(ProjectContactErrorType.storageError),
          emitsDone,
        ]),
      );
    });

    test('emits a storage failure for a row it cannot read', () {
      phone.deliver({'id': '1', 'project_id': _project});

      expect(
        repository
            .watchContacts(_project)
            .map((result) => result.getLeftOrNull()),
        emits(_failure(ProjectContactErrorType.storageError)),
      );
    });
  });

  group('addContact', () {
    test('stores the contact with its spaces removed', () async {
      final result = await repository.addContact(
        projectId: _project,
        name: '  Ana Lopez ',
        email: ' Ana@Lopez.com ',
        role: ProjectContactRole.other,
        otherRole: ' Designer ',
      );

      final expected = ProjectContact(
        id: ProjectContactId.of(projectId: _project, emailKey: 'ana@lopez.com'),
        projectId: _project,
        name: 'Ana Lopez',
        email: 'Ana@Lopez.com',
        role: ProjectContactRole.other,
        otherRole: 'Designer',
      );
      expect(result.getRightOrNull(), expected);
      expect(await contacts(), [expected]);
      expect(phone.rows.single['created_at'], '2026-12-22T09:00:00.000Z');
      expect(phone.rows.single['updated_at'], '2026-12-22T09:00:00.000Z');
    });

    test('stores the code of a listed role', () async {
      await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
        role: ProjectContactRole.generalContractor,
      );

      expect(phone.rows.single['role'], 'general_contractor');
      expect(phone.rows.single['other_role'], isNull);
    });

    test('saves an "other" role that has no words', () async {
      final result = await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
        role: ProjectContactRole.other,
      );

      expect(result.isRight(), isTrue);
      expect(phone.rows.single['role'], 'other');
      expect(phone.rows.single['other_role'], isNull);
    });

    test('stores role words of only spaces as none', () async {
      await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
        role: ProjectContactRole.other,
        otherRole: '   ',
      );

      expect(phone.rows.single['other_role'], isNull);
    });

    for (final (role, label) in [
      (ProjectContactRole.supplier, 'a listed role'),
      (null, 'no role'),
    ]) {
      test('drops the role words for $label', () async {
        final result = await repository.addContact(
          projectId: _project,
          name: 'Ana',
          email: 'a@x.com',
          role: role,
          otherRole: 'r' * 41,
        );

        final added = result.fold(
          (failure) => fail('$failure'),
          (contact) => contact,
        );
        expect(added.otherRole, isNull);
        expect(phone.rows.single['other_role'], isNull);
      });
    }

    test('refuses an email another contact of the project has', () async {
      phone.deliver(_row(id: '1', name: 'Judy Smith', email: 'Judy@x.com'));

      final result = await repository.addContact(
        projectId: _project,
        name: 'Judy Two',
        email: '  judy@X.com ',
      );

      expect(
        result.getLeftOrNull(),
        _failure(ProjectContactErrorType.emailTaken, takenByName: 'Judy Smith'),
      );
      expect(phone.rows, hasLength(1));
    });

    test('adds an email that is taken only on another project', () async {
      phone.deliver(
        _row(id: '1', name: 'Ana', email: 'a@x.com', projectId: 'project-2'),
      );

      final result = await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
      );

      expect(result.isRight(), isTrue);
      expect(phone.rows, hasLength(2));
    });

    test('reports nothing to Sentry for a contact added meanwhile', () async {
      final sentry = captureSentryForThisTest();
      phone.rowWrittenDuringNextInsert = _row(
        id: '1',
        name: 'Judy Smith',
        email: 'judy@x.com',
      );

      await repository.addContact(
        projectId: _project,
        name: 'Judy',
        email: 'judy@x.com',
      );

      expect(sentry.exceptions, isEmpty);
      expect(sentry.messages, isEmpty);
    });

    test('reports a failed write to Sentry', () async {
      final sentry = captureSentryForThisTest();
      phone.executeError = StateError('disk full');

      await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
      );

      expect(sentry.exceptions.single.tags!['error_type'], 'StateError');
    });

    test(
      'names the contact added with the email while it was saving',
      () async {
        phone.rowWrittenDuringNextInsert = _row(
          id: '1',
          name: 'Judy Smith',
          email: 'judy@x.com',
        );

        final result = await repository.addContact(
          projectId: _project,
          name: 'Judy',
          email: 'judy@x.com',
        );

        expect(
          result.getLeftOrNull(),
          _failure(
            ProjectContactErrorType.emailTaken,
            takenByName: 'Judy Smith',
          ),
        );
      },
    );

    test('returns a storage failure when the write fails', () async {
      phone.executeError = StateError('disk full');

      final result = await repository.addContact(
        projectId: _project,
        name: 'Ana',
        email: 'a@x.com',
      );

      expect(
        result.getLeftOrNull(),
        _failure(ProjectContactErrorType.storageError),
      );
    });

    test(
      'returns a storage failure when the contacts cannot be read',
      () async {
        phone.getAllError = StateError('corrupt');

        final result = await repository.addContact(
          projectId: _project,
          name: 'Ana',
          email: 'a@x.com',
        );

        expect(
          result.getLeftOrNull(),
          _failure(ProjectContactErrorType.storageError),
        );
        expect(phone.executeCalls, isEmpty);
      },
    );

    for (final (values, type) in [
      ((name: '   ', email: 'a@x.com', otherRole: null), 'name'),
      ((name: 'Ana', email: '  ', otherRole: null), 'email'),
      ((name: 'Ana', email: 'a@x.com', otherRole: 'r' * 41), 'role'),
    ]) {
      test('writes nothing for a $type the rules refuse', () async {
        final result = await repository.addContact(
          projectId: _project,
          name: values.name,
          email: values.email,
          role: ProjectContactRole.other,
          otherRole: values.otherRole,
        );

        expect(
          result.getLeftOrNull(),
          _failure(switch (type) {
            'name' => ProjectContactErrorType.invalidName,
            'email' => ProjectContactErrorType.invalidEmail,
            _ => ProjectContactErrorType.invalidRole,
          }),
        );
        expect(phone.executeCalls, isEmpty);
      });
    }
  });
}
