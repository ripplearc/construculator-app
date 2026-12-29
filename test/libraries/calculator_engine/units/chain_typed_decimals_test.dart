import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The chain hands on the decimals typed on the way to its value, so that a
/// result can keep them (number display rules of 17 December 2026, part N3).
void main() {
  Tape press(String keys, {Tape on = const Tape()}) =>
      keys.split(' ').fold(on, (tape, key) {
        final outcome = switch (key) {
          'yd' => tape.pressUnit(Unit.yard),
          'ft' => tape.pressUnit(Unit.foot),
          'lbs' => tape.pressUnit(Unit.pound),
          '+' => tape.pressOperator(Operator.add),
          '−' => tape.pressOperator(Operator.subtract),
          '×' => tape.pressOperator(Operator.multiply),
          '÷' => tape.pressOperator(Operator.divide),
          'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
          '%' => tape.pressPercent(),
          '(' || ')' => tape.pressBracket(),
          _ => tape.typeDigit(key),
        };
        return switch (outcome) {
          TapeChanged(:final tape) => tape,
          _ => throw StateError('"$key" in "$keys" was refused: $outcome'),
        };
      });

  final threeInFeet = TypedDecimals(3, unit: Unit.foot);

  TypedDecimals typedIn(Tape tape) => switch (tape.runningTotal) {
    ChainValue(:final typed) => typed,
    ChainFailed(:final leftTyped) => leftTyped,
    ChainEmpty() => throw StateError('nothing to read on ${tape.chips}'),
  };

  for (final (what, keys, typed) in [
    ('one number', '1 . 1 2 5 ft', threeInFeet),
    ('the first of two', '1 . 1 2 5 ft + 1 . 5 ft', threeInFeet),
    ('the second of two', '1 . 5 ft + 1 . 1 2 5 ft', threeInFeet),
    ('a bracket', '1 ft + ( 1 . 1 2 5 ft × 3 )', threeInFeet),
    ('a percent', '1 0 ft + 7 . 1 2 5 %', threeInFeet),
    ('a number raised by the chain', '1 . 1 2 5 ft × 2 ft', threeInFeet),
    (
      'the divisor of an arctangent',
      'ATAN 1 6 ÷ 1 2 . 1 2 5 + 1 0',
      TypedDecimals(3),
    ),
    ('whole numbers', '1 0 ft × 3', TypedDecimals.none),
    ('a step a clash stops', '1 . 1 2 5 ft × 3 + 1 lbs', threeInFeet),
    (
      'a first step in another unit',
      '1 . 5 ft + 1 . 1 2 5 yd',
      TypedDecimals(3, unit: Unit.foot),
    ),
  ]) {
    test('$what: $keys', () => expect(typedIn(press(keys)), typed));
  }

  test('a percent that is not a plain number', () {
    final tape = press('1 . 1 2 5 ft + 1 0 lbs');
    final percent = (tape.chips.last as ValueChip).copyWith(isPercent: true);
    expect(typedIn(Tape(chips: [tape.chips.first, percent])), threeInFeet);
  });

  test('an answer the chain goes on from', () {
    final tape = Tape(
      chips: [
        ResultChip(
          key: Tape.calcKey,
          value: const Length(3 * 12 * 64, unit: Unit.foot),
          typed: threeInFeet,
        ),
      ],
    );
    expect(typedIn(press('+ 1 yd', on: tape)), threeInFeet);
    expect(typedIn(press('+ 1 lbs', on: tape)), threeInFeet);
  });

  test('two answers that differ in their typed decimals are not equal', () {
    ResultChip answer(TypedDecimals typed) =>
        ResultChip(key: Tape.calcKey, value: const Scalar(1), typed: typed);
    expect(answer(threeInFeet), isNot(answer(TypedDecimals.none)));
  });
}
