import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = QuantityParser();
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'DMS' => tape.pressDmsKey(),
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'COS' => tape.pressTrigKey(TrigFunction.cosine),
    'TAN' => tape.pressTrigKey(TrigFunction.tangent),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    'ft' => tape.pressUnit(Unit.foot),
    'in' => tape.pressUnit(Unit.inch),
    'mm' => tape.pressUnit(Unit.millimetre),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '×' => tape.pressOperator(Operator.multiply),
    '+' => tape.pressOperator(Operator.add),
    '−' => tape.pressOperator(Operator.subtract),
    '÷' => tape.pressOperator(Operator.divide),
    '=' => tape.pressEquals(),
    _ when key.startsWith('[') => tape.pressFunctionKey(
      key.substring(1, key.length - 1),
      keyWantsUnit: !PlainNumberKeys.all.contains(
        key.substring(1, key.length - 1),
      ),
      readsDegrees: key == '[${PlainNumberKeys.pitch}]',
    ),
    _ => tape.typeDigit(key),
  };

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(pressKey(current, key));
    }
    return current;
  }

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
  }

  RememberedAngle? newest(AngleMemory memory, String key) =>
      memory.offeredFor(key, rowHasAnswers: true).firstOrNull;

  test('a recalled angle keeps the decimals typed for it, typed or an '
      'answer (number display rules of 17 December 2026, part N3)', () {
    final typed = const AngleMemory().filed(
      activeOf(press(const Tape(), 'SIN 3 0 . 1 2 5')),
      parser: parser,
      formatter: formatter,
    );
    final roof = press(const Tape(), 'ATAN 1 6 . 1 2 5 ÷ 1 2 =');
    final landedRoof = roof.chips.last as ResultChip;
    final answer = const AngleMemory().filedAnswer(
      landedRoof.value as Angle,
      formatter: formatter,
      typed: landedRoof.typed,
    );
    for (final (memory, entry, sum) in [
      (typed, '30.125', '40.125°'),
      (answer, '53.344', '63.344°'),
    ]) {
      final offered = newest(memory, PlainNumberKeys.pitch);
      expect(offered!.entry.text, entry);
      expect(offered.typed, TypedDecimals(3));
      final recalled = changed(press(const Tape(), 'SIN').recall(offered));
      final angle = activeOf(recalled);
      expect(angle.typed, TypedDecimals(3));
      final result = press(
        Tape(chips: [angle.copyWith(key: () => null)]),
        '+ 1 0 =',
      ).chips.last;
      expect(
        result,
        isA<ResultChip>().having(
          (chip) => formatter.format(chip.value, typed: chip.typed),
          'text',
          sum,
        ),
      );
    }
  });

  test('an angle filed with typed decimals is not equal to one filed '
      'without them', () {
    const entry = EntryBuffer([Token(digits: '30.13')]);
    const angle = Angle(30.125);
    const without = RememberedAngle(entry: entry, value: angle);
    final withThem = RememberedAngle(
      entry: entry,
      value: angle,
      typed: TypedDecimals(3),
    );
    expect(withThem, isNot(without));
    expect(
      withThem,
      RememberedAngle(entry: entry, value: angle, typed: TypedDecimals(3)),
    );
  });

  test('an angle filed with the text it was typed as is not equal to one '
      'filed without it', () {
    const entry = EntryBuffer([Token(digits: '38.5')]);
    const angle = Angle(38.5);
    const without = RememberedAngle(entry: entry, value: angle);
    const withIt = RememberedAngle(
      entry: entry,
      value: angle,
      typedDegrees: entry,
    );
    expect(withIt, isNot(without));
    expect(
      withIt,
      const RememberedAngle(entry: entry, value: angle, typedDegrees: entry),
    );
  });
}
