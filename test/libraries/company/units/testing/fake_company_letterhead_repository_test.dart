import 'package:async/async.dart';
import 'package:construculator/libraries/company/testing/fake_company_letterhead_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCompanyLetterheadRepository fake;

  setUp(() {
    // ignore: no_direct_instantiation, reason: the fake under test
    fake = FakeCompanyLetterheadRepository();
  });

  tearDown(() => fake.dispose());

  test('sends no name first, then each saved name trimmed', () async {
    // ignore: no_direct_instantiation, reason: StreamQueue is a test utility from package:async
    final names = StreamQueue(fake.watchName());
    expect((await names.next).getRightOrNull(), isNull);

    await fake.saveName(' Rivera ');

    expect((await names.next).getRightOrNull(), 'Rivera');
    expect(fake.savedNames, [' Rivera ']);
    await names.cancel();
  });

  test('keeps the old name when told to fail', () async {
    fake
      ..emit(const Right('Rivera'))
      ..saveFailure = UnexpectedFailure();

    final result = await fake.saveName('Other');

    expect(result.getLeftOrNull(), UnexpectedFailure());
    expect((await fake.watchName().first).getRightOrNull(), 'Rivera');
  });
}
