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
    'ac' => unit(tape, Unit.acre),
    'm' => unit(tape, Unit.metre),
    'mm' => unit(tape, Unit.millimetre),
    'ton' => unit(tape, Unit.ton),
    'lbs' => unit(tape, Unit.pound),
    '+' => tape.pressOperator(Operator.add),
    '×' => tape.pressOperator(Operator.multiply),
    '÷' => tape.pressOperator(Operator.divide),
    '=' => tape.pressEquals(),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '(' => tape.pressBracket(),
    '[SIN]' => tape.pressTrigKey(TrigFunction.sine),
    '[COS]' => tape.pressTrigKey(TrigFunction.cosine),
    '[TAN]' => tape.pressTrigKey(TrigFunction.tangent),
    '[ASIN]' => tape.pressTrigKey(TrigFunction.arcsine),
    '[ACOS]' => tape.pressTrigKey(TrigFunction.arccosine),
    '[DMS]' => tape.pressDmsKey(),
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

  /// Length 22ft, Width 18ft 8in and the Area they earn (walkthrough 11.1).
  Tape lengthWidthArea() =>
      land(press(const Tape(), '[Length] 2 2 ft [Width] 1 8 ft 8 in'), 'Area');

  group('an answer an edit takes above 19,999,999.99 (CA-1571; rule 4.8)', () {
    test('Width 18ft 8in edited until the Area is over 19,999,999.99 in ft² '
        'moves the landed Area to acres (CA-1571; rule 4.8; decision tree row '
        '368)', () {
      final acres = press(
        changed(lengthWidthArea().tapChip(0)),
        '⌫ ⌫ ⌫ 9 9 9 9 9 9 9 ft',
      );
      expect(texts(acres).last, 'Area4,285.2766acre');
    });

    test('a rule answer read in a smaller unit that an edit takes above the '
        'limit there reads in the larger unit that shows it, and in its own '
        'again once the edit is taken back (CA-1571)', () {
      final area = press(
        land(press(const Tape(), '[Length] 1 0 0 ft [Width] 1 0 0 ft'), 'Area'),
        'in',
      );
      expect(texts(area).last, 'Area1,440,000in²');
      final large = press(area, 'tap:0 ⌫ 0 0 ft =');
      expect(texts(large).last, 'Area1,000,000ft²');
      expect(texts(press(large, 'tap:0 ⌫ ⌫ ⌫ ft =')).last, 'Area1,440,000in²');
    });

    test('an answer read in a picked unit moves up from that unit, not to the '
        'unit of its chain: metres read in inches go on in feet, and m² read '
        'in ft² in acres (CA-1571)', () {
      for (final (keys, picked, edit, large) in const [
        (
          '2 m × 1 = in',
          'Calc78-3/4in',
          '1 9 9 9 9 9 9 m',
          '6561676ft 6-1/8in',
        ),
        ('2 m × 2 m = ft', 'Calc43.06ft²', '9 9 9 9 9 9 9 m', '4,942.1071acre'),
      ]) {
        final read = press(const Tape(), keys);
        expect(texts(read).last, picked, reason: keys);

        final edited = press(read, 'tap:0 ⌫ ⌫ $edit =');

        expect(texts(edited).last, 'Calc$large', reason: keys);
      }
    });

    test('a step after an answer read in a picked unit, which an edit moved '
        'to a larger one, goes on in the picked unit: yd² and not acres, '
        'while picked acres stay acres (CA-1571)', () {
      for (final (pick, moved, next) in const [
        ('yd', '45,913.6823acre', '2,222,222.22yd²'),
        ('ac', '45,913.6823acre', '459.1368acre'),
      ]) {
        final edited = press(
          const Tape(),
          '5 0 0 0 ft × 2 0 0 0 ft × 1 = $pick tap:2 ⌫ 2 0 0 =',
        );
        expect(texts(edited).last, 'Calc$moved', reason: pick);
        expect(
          texts(press(edited, '÷ 1 0 0 =')).last,
          'Calc$next',
          reason: pick,
        );
      }
    });

    test('a step after a weight read in a picked unit, which an edit moved '
        'to tons, goes on in the picked unit (CA-1571)', () {
      final edited = press(const Tape(), '1 0 0 0 ton × 1 = lbs tap:1 ⌫ 2 0 =');
      expect(texts(edited).last, 'Calc20,000 ton');
      expect(texts(press(edited, '÷ 1 0 =')).last, 'Calc4,000,000lbs');
    });

    test('a picked unit that no longer fits the answer after an edit is left '
        'out of the next step (CA-1571)', () {
      for (final (keys, answer, next) in const [
        ('2 ton × 1 = lbs tap:0 ⌫ ⌫ 5 ft =', '5ft 0in', '10ft 0in'),
        ('2 ft × 1 = m tap:0 ⌫ ⌫ 5 lbs =', '5lbs', '10lbs'),
        ('3 ft × 2 ft = ac tap:1 ⌫ ⌫ 2 =', '6ft 0in', '12ft 0in'),
      ]) {
        final edited = press(const Tape(), keys);
        expect(texts(edited).last, 'Calc$answer', reason: keys);
        expect(texts(press(edited, '× 2 =')).last, 'Calc$next', reason: keys);
      }
    });

    test('a saved Calc no unit shows reads in the unit picked for it once an '
        'edit brings it under the limit (CA-1571)', () {
      final small = press(const Tape(), '2 ft × 2 ft = in');
      expect(texts(small).last, 'Calc576in²');
      final saved = Tape(
        chips: [
          for (final chip in small.chips)
            chip is ResultChip
                ? chip.withValue(
                    const Area(9000000000000000000, unit: Unit.inch),
                  )
                : chip,
        ],
      ).withTooLargeResultsMarked;
      expect(texts(saved).last, 'outOfRange');
      expect(texts(press(saved, 'tap:0 ⌫ ⌫ 3 ft =')).last, 'Calc864in²');
    });

    test('a unit key that brings the chain above the limit is no clash of '
        'units: it is taken inside the edit, and the seal lands the answer in '
        'yards, or Too large where no unit shows it (CA-1571)', () {
      for (final (keys, sealed) in [
        (
          '1 0 ft + 5 ft = tap:1 ⌫ ⌫',
          ['10ft', '+19999999ft', 'Calc6,666,669.67yd'],
        ),
        (
          '1 0 ft + 5 ft = tap:0 ⌫ ⌫ ⌫',
          ['19999999ft', '+5ft', 'Calc6,666,668yd'],
        ),
        (
          '1 0 0 0 0 ft × 5 ft = tap:1 ⌫ ⌫',
          ['10000ft', '×19999999ft', 'Calc4,591,367.9982acre'],
        ),
        (
          '9 9 9 9 9 9 9 ft × 5 ft = tap:1 ⌫ ⌫',
          ['9999999ft', '×19999999ft', 'outOfRange'],
        ),
      ]) {
        final edited = press(const Tape(), '$keys 1 9 9 9 9 9 9 9');
        final read = press(edited, 'ft');
        expect(read.editing, isNotNull, reason: keys);
        expect(texts(press(read, '=')), sealed, reason: keys);
      }
    });
  });
}
