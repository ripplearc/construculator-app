import 'dart:async';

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

  test('answers no name until a result is set', () async {
    expect((await fake.getName()).getRightOrNull(), isNull);

    fake.result = Left(UnexpectedFailure());

    expect((await fake.getName()).getLeftOrNull(), UnexpectedFailure());
  });

  test('answers only once a hold is released', () async {
    final hold = Completer<void>();
    fake
      ..hold = hold
      ..result = const Right('Rivera');
    var answered = false;

    final read = fake.getName().whenComplete(() => answered = true);

    expect(answered, isFalse);
    hold.complete();
    expect((await read).getRightOrNull(), 'Rivera');
  });
}
