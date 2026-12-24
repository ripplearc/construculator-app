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
          'kg' => tape.pressUnit(Unit.kilogram),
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

  final threeInYards = TypedDecimals(3, unit: Unit.yard);

  TypedDecimals typedIn(Tape tape) => switch (tape.runningTotal) {
    ChainValue(:final typed) => typed,
    ChainFailed(:final leftTyped) => leftTyped,
    ChainEmpty() => throw StateError('nothing to read on ${tape.chips}'),
  };

  for (final (what, keys, typed) in [
    ('one number', '1 . 1 2 5 yd', threeInYards),
    ('the first of two', '1 . 1 2 5 yd + 1 . 5 yd', threeInYards),
    ('the second of two', '1 . 5 yd + 1 . 1 2 5 yd', threeInYards),
    ('a bracket', '1 yd + ( 1 . 1 2 5 yd × 3 )', threeInYards),
    ('a percent', '1 0 yd + 7 . 1 2 5 %', threeInYards),
    ('a number raised by the chain', '1 . 1 2 5 yd × 2 yd', threeInYards),
    (
      'the divisor of an arctangent',
      'ATAN 1 6 ÷ 1 2 . 1 2 5 + 1 0',
      TypedDecimals(3),
    ),
    ('whole numbers', '1 0 yd × 3', TypedDecimals.none),
    ('a step a clash stops', '1 . 1 2 5 yd × 3 + 1 lbs', threeInYards),
    (
      'a first step in another unit',
      '1 . 5 ft + 1 . 1 2 5 yd',
      TypedDecimals(3, unit: Unit.foot),
    ),
  ]) {
    test('$what: $keys', () => expect(typedIn(press(keys)), typed));
  }

  test('a percent that is not a plain number', () {
    final tape = press('1 . 1 2 5 yd + 1 0 lbs');
    final percent = (tape.chips.last as ValueChip).copyWith(isPercent: true);
    expect(typedIn(Tape(chips: [tape.chips.first, percent])), threeInYards);
  });

  test('an answer the chain goes on from', () {
    final tape = Tape(
      chips: [
        ResultChip(
          key: Tape.calcKey,
          value: const Length(3 * 36 * 64, unit: Unit.yard),
          typed: threeInYards,
        ),
      ],
    );
    expect(typedIn(press('+ 1 yd', on: tape)), threeInYards);
    expect(typedIn(press('+ 1 lbs', on: tape)), threeInYards);
  });

  test('two answers that differ in their typed decimals are not equal', () {
    ResultChip answer(TypedDecimals typed) =>
        ResultChip(key: Tape.calcKey, value: const Scalar(1), typed: typed);
    expect(answer(threeInYards), isNot(answer(TypedDecimals.none)));
  });

  test('an answer a rule worked out does not carry the rounding error of '
      'the chain before it, as a Calc does', () {
    const evaluator = ChainEvaluator();
    const tenthOfAKilogram = Weight(22.0462262, unit: Unit.kilogram);
    final before = press('9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg').chips;
    final after = press('1 kg − 0 . 0 9 9 9 9 9 9 9 9 9 kg').chips.last;
    ChainOutcome lessNearlyAsMuch(String key) => evaluator.fold([
      ...before,
      ResultChip(key: key, value: tenthOfAKilogram),
      after,
    ]);
    expect(
      lessNearlyAsMuch(Tape.calcKey),
      ChainValue(
        const Weight(0, unit: Unit.kilogram),
        steps: 1,
        typed: TypedDecimals(10, unit: Unit.kilogram),
      ),
    );
    expect(
      lessNearlyAsMuch('Weight'),
      isA<ChainValue>().having(
        (total) => (total.value as Weight).hundredthsOfPound,
        'hundredthsOfPound',
        greaterThan(0),
      ),
    );
    final recalled = evaluator.fold([
      ...before,
      ResultChip(
        key: Tape.calcKey,
        value: Weight(
          tenthOfAKilogram.hundredthsOfPound * 10000,
          unit: Unit.kilogram,
        ),
        operator: Operator.add,
      ),
      press('1 kg − 1 0 0 0 . 0 9 9 9 kg').chips.last,
    ]);
    expect(
      recalled,
      isA<ChainValue>().having(
        (total) => (total.value as Weight).hundredthsOfPound,
        'a Calc joined as a step brings no error of the chain before it',
        greaterThan(0),
      ),
    );
  });
}
