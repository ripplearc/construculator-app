import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/project/testing/fake_project_contact_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('emits the result it was given and records the project', () async {
    // ignore: no_direct_instantiation, reason: the fake under test
    final fake = FakeProjectContactRepository()
      ..contacts = Left(UnexpectedFailure());

    final result = await fake.watchContacts('project-1').first;

    expect(result.getLeftOrNull(), UnexpectedFailure());
    expect(fake.watchedProjectIds, ['project-1']);
  });

  test('emits the events of the stream when one is set', () async {
    // ignore: no_direct_instantiation, reason: the fake under test
    final fake = FakeProjectContactRepository()
      ..contactsStream = Stream.fromIterable([
        Left(UnexpectedFailure()),
        const Right([]),
      ]);

    final results = await fake.watchContacts('project-1').toList();

    expect(results.map((result) => result.isRight()), [false, true]);
  });
}
