import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.isEmpty) continue;
      current = changed(switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'm' => current.pressUnit(Unit.metre),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '=' => current.pressEquals(),
        '/' => current.typeFraction(),
        '⌫' => current.backspace(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: !PlainNumberKeys.all.contains(
            key.substring(1, key.length - 1),
          ),
          readsDegrees: key == '[${PlainNumberKeys.pitch}]',
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final entry) => '${key ?? ''}${entry.text}',
        ResultChip(:final key) => key,
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  group('a fraction typed after feet waits for Inch (Section 6; decision '
      'tree row 186; CA-1607)', () {
    const refused = TapeEntryRefused(EntryRefusal.fractionAfterFeetNeedsInch);

    test('row 186: 5 Feet 1/2 then any key that would leave it is refused, '
        'and 5ft 1/2 stays', () {
      final half = press(const Tape(), '5 ft 1 / 2');
      for (final operator in Operator.values) {
        expect(half.pressOperator(operator), refused, reason: operator.name);
      }
      expect(half.pressEquals(), refused);
      expect(half.pressFunctionKey('Width'), refused);
      expect(half.pressTrigKey(TrigFunction.sine), refused);
      expect(half.pressBracket(), refused);
      expect(half.landAnswer('Area', const Area(1)), refused);
      expect(texts(half), ['5ft 1/2']);
    });

    test('3/4, 1/16 and an improper 3/2 wait the same way, after decimal '
        'feet, under a dimension key, in a chain and inside a bracket', () {
      for (final keys in [
        '5 ft 3 / 4',
        '5 ft 1 / 1 6',
        '5 ft 3 / 2',
        '0 ft 1 / 2',
        '5 . 5 ft 1 / 2',
        '[Width] 5 ft 1 / 2',
        '2 ft + 5 ft 1 / 2',
        '3 yd 1 ft 1 / 2',
      ]) {
        final tape = press(const Tape(), keys);
        expect(tape.pressOperator(Operator.add), refused, reason: keys);
        expect(tape.pressEquals(), refused, reason: keys);
      }
      final inside = press(changed(const Tape().pressBracket()), '5 ft 1 / 2');
      expect(inside.pressOperator(Operator.add), refused);
      expect(inside.closeBracket(), refused);
      expect(texts(inside), ['(5ft 1/2']);
    });

    test('Inch closes it as 5ft 1/2in and + goes on; ⌫ until 5ft lets + go '
        'on too', () {
      final half = press(const Tape(), '5 ft 1 / 2');
      expect(texts(press(half, 'in +')), ['5ft 1/2in', '']);
      expect(texts(press(half, '⌫ ⌫ ⌫ +')), ['5ft', '']);
      expect(
        press(half, '⌫').pressOperator(Operator.add),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
        reason: 'one ⌫ leaves 5ft 1/ with no bottom number',
      );
    });

    test('a fraction right after whole inches still closes by itself (rows '
        '93, 102 and 184), and one on its own, after yards or after metres '
        'keeps the reason it had', () {
      expect(texts(press(const Tape(), '5 in 3 / 4 +')), ['5-3/4in', '']);
      expect(texts(press(const Tape(), '5 in 3 / 4 =')), ['5-3/4in']);
      expect(texts(press(const Tape(), '5 ft 7 in 1 / 2 +')), [
        '5ft 7-1/2in',
        '',
      ]);
      for (final keys in ['1 / 2', '3 yd 1 / 2', '1 m 1 / 2']) {
        expect(
          press(const Tape(), keys).pressOperator(Operator.add),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
          reason: keys,
        );
      }
    });
  });
}
