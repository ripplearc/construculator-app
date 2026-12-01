import 'package:construculator/libraries/calculation/data/repositories/unsaved_tape_repository_impl.dart';
import 'package:construculator/libraries/calculation/domain/repositories/unsaved_tape_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late UnsavedTapeRepository repository;

  Tape typed(String digits) => digits
      .split('')
      .fold(
        const Tape(),
        (tape, digit) => switch (tape.typeDigit(digit)) {
          TapeChanged(:final tape) => tape,
          _ => tape,
        },
      );

  // ignore: no_direct_instantiation
  setUp(() => repository = UnsavedTapeRepositoryImpl());

  test('has no tape until one is kept', () {
    expect(repository.take(), isNull);
  });

  test('hands the kept tape out once, so its Alert shows once (row 600)', () {
    repository.keep(typed('5'));

    expect(repository.take(), typed('5'));
    expect(repository.take(), isNull);
  });

  test('tells a calculator that is open of each tape kept', () {
    expectLater(
      repository.arrivals.map((_) => repository.take()),
      emitsInOrder([typed('5'), emitsDone]),
    );

    repository
      ..keep(typed('5'))
      ..dispose();
  });

  test('once its user signed out it keeps nothing', () {
    repository
      ..dispose()
      ..keep(typed('5'));

    expect(repository.take(), isNull);
  });

  test('keeps the tape refused last', () {
    repository
      ..keep(typed('5'))
      ..keep(typed('7'));

    expect(repository.take(), typed('7'));
    expect(repository.take(), isNull);
  });
}
