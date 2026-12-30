import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  /// A unit under a dimension key (Length, Width) takes lengths only, as the
  /// bloc tells the tape; a bare number takes any unit.
  TapeOutcome unit(Tape tape, Unit unit) => tape.pressUnit(
    unit,
    holdsLengthOnly: LengthOnlyKeys.all.contains(tape.beingTyped?.key),
  );

  TapeOutcome pressOnce(Tape tape, String key) => switch (key) {
    'ft' => unit(tape, Unit.foot),
    'in' => unit(tape, Unit.inch),
    'yd' => unit(tape, Unit.yard),
    'lbs' => unit(tape, Unit.pound),
    '+' => tape.pressOperator(Operator.add),
    '−' => tape.pressOperator(Operator.subtract),
    '×' => tape.pressOperator(Operator.multiply),
    '÷' => tape.pressOperator(Operator.divide),
    '=' => tape.pressEquals(),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '%' => tape.pressPercent(),
    '(' => tape.pressBracket(),
    '[SIN]' => tape.pressTrigKey(TrigFunction.sine),
    '[TAN]' => tape.pressTrigKey(TrigFunction.tangent),
    _ when key.startsWith('tap:') => tape.tapChip(int.parse(key.substring(4))),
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
      if (key.isEmpty) continue;
      current = changed(pressOnce(current, key));
    }
    return current;
  }

  /// Lands the rules' answer named [key], as accepting its strip chip does.
  Tape land(Tape tape, String key) {
    final answer = const DeterministicRules()
        .answersFor(tape.namedValues)
        .firstWhere((answer) => answer.key == key);
    return changed(tape.landAnswer(key, answer.value));
  }

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final operator, :final entry) =>
          '${operator?.symbol ?? ''}${key ?? ''}${entry.text}',
        ResultChip(:final key, :final value) =>
          '$key${formatter.format(value)}',
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  group('Tape — a chip edited while an operator waits for its number '
      '(decision tree row 611)', () {
    test('a tap opens the chip and the +, − or × keeps its place', () {
      for (final operator in ['+', '−', '×']) {
        final waiting = press(const Tape(), '1 2 ft $operator');
        final opened = waiting.tapChip(0) as TapeChanged;
        expect(opened.notice, isNull, reason: operator);
        expect(texts(opened.tape), ['12ft', operator]);
        expect(opened.tape.editing!.index, 0);
        expect(opened.tape.beingTyped!.entry.text, '12ft');
        expect(opened.tape.endsWithOperator, isTrue, reason: operator);
      }
    });

    test('a waiting ÷ refuses the tap, on a longer tape and after ÷ 0 too '
        '(row 554)', () {
      const refused = TapeRefused(TapeRefusal.typeADivisorFirst);
      for (final (keys, index) in [
        ('1 0 ft ÷', 0),
        ('5 + 1 0 ft ÷', 0),
        ('5 + 1 0 ft ÷', 1),
        ('( 2 + 3 ( ÷', 0),
        ('5 ÷ 0 =', 0),
      ]) {
        final waiting = press(const Tape(), keys);
        expect(waiting.tapChip(index), refused, reason: '$keys, chip $index');
        expect(waiting.editing, isNull, reason: keys);
      }
    });

    test('an edit that changes nothing leaves the tape as it was, whichever '
        'chip was open', () {
      for (final keys in [
        '1 2 ft +',
        '5 + 1 2 ×',
        '[Length] 1 2 ft [Width] 1 0 ft ×',
        '5 + 3 = ×',
        '( 2 + 3 ( −',
        '1 0 0 + 1 0 % +',
        '1 2 ft + [Length]',
      ]) {
        final waiting = press(const Tape(), keys);
        for (var index = 0; index < waiting.chips.length - 1; index++) {
          if (waiting.chips[index] is ResultChip) continue;
          expect(
            press(waiting, 'tap:$index tap:$index'),
            waiting,
            reason: '$keys, chip $index',
          );
        }
      }
    });

    test('a new number and a new unit in the edit, then the number after the '
        'operator: 15in + 5ft is 6ft 3in', () {
      final edited = press(const Tape(), '1 2 ft + tap:0 ⌫ ⌫ 5 in');
      expect(texts(edited), ['15in', '+']);
      expect(edited.editing!.index, 0);

      final closed = press(edited, 'tap:0');
      expect(closed.editing, isNull);
      expect(closed.active!.operator, Operator.add);
      expect(texts(press(closed, '5 ft =')), ['15in', '+5ft', 'Calc6ft 3in']);
    });

    test('a digit goes into the open chip and never after the operator', () {
      expect(texts(press(const Tape(), '1 2 + tap:0 3')), ['123', '+']);
    });

    test('a tap on another chip closes the first edit and opens that one, '
        'and the operator still waits once: 6 + 13 × 2 is 38', () {
      final second = press(const Tape(), '5 + 1 2 × tap:0 ⌫ 6 tap:1');
      expect(texts(second), ['6', '+12', '×']);
      expect(second.editing!.index, 1);
      expect(texts(press(second, '⌫ 3 tap:1 2 =')), [
        '6',
        '+13',
        '×2',
        'Calc38',
      ]);
    });

    test('a tap on the waiting operator closes the edit', () {
      final closed = press(const Tape(), '5 + 1 2 × tap:0 ⌫ 6 tap:2');
      expect(texts(closed), ['6', '+12', '×']);
      expect(closed.editing, isNull);
      expect(closed.active!.operator, Operator.multiply);
    });

    test('⌫ empties the first chip and no further, and = asks for its value '
        '(row 581)', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final emptied = press(const Tape(), '1 2 ft + tap:0 ⌫ ⌫ ⌫');
      expect(texts(emptied), ['', '+']);
      expect(emptied.editing!.index, 0);
      for (final key in ['⌫', '=', '×', '[Width]', 'tap:0', 'tap:1']) {
        expect(pressOnce(emptied, key), refused, reason: key);
      }
      expect(texts(press(emptied, '7 ft tap:0 1 ft =')), [
        '7ft',
        '+1ft',
        'Calc8ft 0in',
      ]);
    });

    test('⌫ on an emptied middle step takes the step, and the last operator '
        'waits again (row 643)', () {
      final removed = press(const Tape(), '5 + 1 2 × tap:1 ⌫ ⌫ ⌫');
      expect(texts(removed), ['5', '×']);
      expect(removed.editing, isNull);
      expect(removed.active!.operator, Operator.multiply);
      expect(texts(press(removed, '3 =')), ['5', '×3', 'Calc15']);
    });

    test('an operator key closes the edit and changes the waiting operator, '
        'as it does with no edit open', () {
      final changedTo = press(const Tape(), '1 2 ft + tap:0 ⌫ ⌫ 5 ft ×');
      expect(texts(changedTo), ['15ft', '×']);
      expect(changedTo.editing, isNull);
      expect(texts(press(changedTo, '2 =')), ['15ft', '×2', 'Calc30ft 0in']);
    });

    test('a function key and a trig key close the edit and name the number '
        'that the operator waits for', () {
      final named = press(const Tape(), '1 2 ft + tap:0 [Length]');
      expect(texts(named), ['12ft', '+Length']);
      expect(named.editing, isNull);
      final trig = press(const Tape(), '2 × tap:0 [SIN] 3 0 =');
      expect(texts(trig).last, 'Calc1');
    });

    test('the bracket key is refused in the edit, and after the edit it '
        'opens the bracket under the operator', () {
      final edited = press(const Tape(), '1 2 ft + tap:0');
      expect(
        edited.pressBracket(),
        const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
      );
      expect(texts(press(edited, 'tap:0 ( 3 ft (')), ['12ft', '+(3ft)']);
    });

    test('= closes the edit with a notice, lands nothing, and the operator '
        'takes the next number (row 644)', () {
      for (final (keys, number, answer) in [
        ('1 2 ft +', '3 ft', 'Calc15ft 0in'),
        ('5 + 1 2 ×', '2', 'Calc34'),
      ]) {
        final waiting = press(const Tape(), keys);
        final closed = press(waiting, 'tap:0').pressEquals() as TapeChanged;
        expect(closed.notice, TapeNotice.editClosedOperatorNeedsANumber);
        expect(closed.tape, waiting, reason: keys);
        expect(texts(press(closed.tape, '$number =')).last, answer);
      }
    });

    test('= in an edit before a result makes the result again, and the '
        'operator goes on from it', () {
      final closed =
          press(const Tape(), '5 + 3 = × tap:0 ⌫ 6').pressEquals()
              as TapeChanged;
      expect(closed.notice, isNull);
      expect(texts(closed.tape), ['6', '+3', 'Calc9', '×']);
      expect(texts(press(closed.tape, '2 =')).last, 'Calc18');
    });

    test('an edit that takes the result away marks the waiting operator as '
        'left without a value, and ⌫ takes it', () {
      final area = land(
        press(const Tape(), '[Length] 1 2 ft [Width] 1 0 ft'),
        'Area',
      );
      final edited = press(area, '× tap:1 ⌫ ⌫ ⌫ ⌫');
      expect(texts(edited), ['Length12ft', '×']);
      expect(edited.editing, isNull);
      expect(
        edited.pressEquals(),
        const TapeRefused(TapeRefusal.stepLostItsValue),
      );
      expect(texts(press(edited, '⌫')), ['Length12ft']);
    });

    test('an answer tapped in the edit closes it and does not land over the '
        'operator (row 415)', () {
      final waiting = press(const Tape(), '[Length] 1 2 ft [Width] 1 0 ft ×');
      final outcome =
          press(waiting, 'tap:0').landAnswer('Area', const Area(1))
              as TapeChanged;
      expect(outcome.notice, TapeNotice.editClosedAnswerNeedsANumber);
      expect(outcome.tape, waiting);
    });

    test('a unit whose step cannot be worked out is refused in the edit, as '
        'it is with no operator behind it (row 416)', () {
      for (final keys in ['1 0 ft + 2', '1 0 ft + 2 +']) {
        final edited = press(const Tape(), '$keys tap:1');
        expect(unit(edited, Unit.pound), isA<TapeEditFailed>(), reason: keys);
      }
    });

    test('a Tangent of 90 cannot be left behind a waiting operator (rule '
        '4.12)', () {
      final edited = press(const Tape(), '[TAN] 4 5 + tap:0 ⌫ ⌫ 9 0');
      for (final key in ['=', '×', 'tap:0', '[Length]']) {
        expect(
          pressOnce(edited, key),
          const TapeRefused(TapeRefusal.trigCannotAnswer),
          reason: key,
        );
      }
    });

    test('an open bracket before the operator takes the keys, and = closes '
        'it and says that the operator needs its number', () {
      final open = press(const Tape(), '( 2 + 3 ( × tap:0 4');
      expect(texts(open), ['(2+34', '×']);
      final closed = open.pressEquals() as TapeChanged;
      expect(closed.notice, TapeNotice.editClosedOperatorNeedsANumber);
      expect(texts(closed.tape), ['(2+34)', '×']);
      expect(texts(press(closed.tape, '2 =')).last, 'Calc72');
    });

    test('= on a bracket that ⌫ emptied brings it back, and says that the '
        'operator needs its number', () {
      final open = press(const Tape(), '( 2 + 3 ( × tap:0 ⌫ ⌫ ⌫');
      expect(texts(open), ['(', '×']);
      final closed = open.pressEquals() as TapeChanged;
      expect(closed.notice, TapeNotice.editClosedOperatorNeedsANumber);
      expect(closed.tape, press(const Tape(), '( 2 + 3 ( ×'));
    });

    test('= on a bracket that cannot close keeps it open before the waiting '
        'operator', () {
      final open = press(const Tape(), '( 2 + 3 ( × tap:0 +');
      expect(
        open.pressEquals(),
        const TapeRefused(TapeRefusal.operatorNeedsANumber),
      );
    });

    test('= closes a bracket before a result and the operator with no '
        'notice, since the result is made again', () {
      final open = press(const Tape(), '( 2 + 3 ( = × tap:0 ⌫ 4');
      final closed = open.pressEquals() as TapeChanged;
      expect(closed.notice, isNull);
      expect(texts(closed.tape), ['(2+4)', 'Calc6', '×']);
      expect(closed.tape.active!.operator, Operator.multiply);
    });

    test('a divisor edited to 0 opens again, and once it has a number the '
        'last operator waits again', () {
      final zero = press(const Tape(), '8 ÷ 2 = + tap:1 ⌫ 0 =');
      expect(texts(zero), ['8', 'divisionByZero', '÷', '+']);
      expect(zero.editing!.index, 2);
      final repaired = press(zero, '4 =');
      expect(texts(repaired), ['8', '÷4', 'Calc2', '+']);
      expect(repaired.editing, isNull);
      expect(texts(press(repaired, '3 =')).last, 'Calc5');
    });
  });
}
