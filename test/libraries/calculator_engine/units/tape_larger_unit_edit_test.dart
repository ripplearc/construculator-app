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

  PieceSize sheet(int width, int height) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
  );

  /// [tape] with the count of its counted area at [size] accepted, as a
  /// tap on the strip's chip lands it.
  Tape count(Tape tape, PieceSize size, {Trade trade = Trade.drywall}) {
    final made = const Trades().countsFor(trade, tape.countedArea!, [size]);
    return changed(
      tape.landAnswer(trade.resultKey, made.single.value, size: size),
    );
  }

  group('an answer an edit takes above 19,999,999.99 (CA-1571; rule 4.8)', () {
    test('Width 18ft 8in edited until the Area is over 19,999,999.99 in ft² '
        'moves the landed Area to acres, and one over it in acres too stays in '
        'place as Too large (CA-1571; rule 4.8; decision tree row 368)', () {
      final acres = press(
        changed(lengthWidthArea().tapChip(0)),
        '⌫ ⌫ ⌫ 9 9 9 9 9 9 9 ft',
      );
      expect(texts(acres).last, 'Area4,285.2766acre');

      final sides = press(
        const Tape(),
        '[Length] 9 9 9 9 9 9 9 ft [Width] 1 ft',
      );
      final over = press(
        changed(land(sides, 'Area').tapChip(1)),
        '⌫ ⌫ 9 9 9 9 9 9 9 ft =',
      );
      expect(texts(over).last, 'outOfRange');
      expect(
        texts(press(changed(over.tapChip(1)), '${'⌫ ' * 8}2 ft =')).last,
        'Area19,999,998ft²',
      );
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

    test('a count an edit takes above the limit stays in place as Too large, '
        'nothing is named as removed, and the edit taken back counts again at '
        'the same size (CA-1571; decision tree row 522)', () {
      final counted = count(lengthWidthArea(), sheet(1, 1));
      expect(texts(counted).last, startsWith('Number of sheets'));

      final sealed =
          press(counted, 'tap:0 ⌫ ⌫ 9 9 9 9 9 ft').tapChip(0) as TapeChanged;

      expect(sealed.removed, isEmpty);
      expect(texts(sealed.tape).last, 'outOfRange');
      expect(sealed.tape.acceptedCounts.single.size, sheet(1, 1));
      expect(sealed.tape.countedArea, isNotNull);

      final back = press(sealed.tape, 'tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 2 ft tap:0');
      expect(texts(back).last, startsWith('Number of sheets'));
      expect((back.chips.last as ResultChip).size, sheet(1, 1));
    });

    test('a Calc an edit takes above the limit in every unit keeps the unit '
        'picked for it, and reads in it once an edit brings it back '
        '(CA-1571; rule 4.8)', () {
      const clear = '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫';
      final large = press(
        press(const Tape(), '2 ft × 2 ft = in'),
        'tap:0 ⌫ ⌫ 9 9 9 9 9 9 9 ft = tap:1 ⌫ ⌫ 9 9 9 9 9 9 9 ft =',
      );
      expect(texts(large).last, 'outOfRange');

      final back = press(large, 'tap:0 $clear 2 ft = tap:1 $clear 2 ft =');

      expect(texts(back).last, 'Calc576in²');
    });

    test('a Too large Calc behind a bracket alone, which only a tape saved '
        'before a length moved up to yards holds, reads as = lands that '
        'bracket once it is edited, in feet and inches (CA-1571; Section '
        '5.3)', () {
      final saved = Tape(
        chips: [
          ...press(const Tape(), '( 1 9 9 9 9 9 9 9 yd (').chips,
          const ErrorChip(CalculationError.outOfRange),
        ],
      );
      expect(texts(saved), ['(19999999yd)', 'outOfRange']);

      final edited = press(saved, 'tap:0 ⌫ ⌫ ⌫ yd (');

      expect(texts(edited), ['(199999yd)', 'Calc599997ft 0in']);
    });

    group('a weight an edit took over the limit still reads Too large when '
        'the chip before it is opened and sealed with no change (CA-1571; '
        'Section 5.3)', () {
      const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);

      Tape tooHeavy() {
        final volume = press(const Tape(), '9 0 0 0 0 0 0 yd yd yd × 1 =');
        final weight = const Trades().weightsFor(
          (volume.chips.last as ResultChip).value as Volume,
          [concrete],
          system: MeasurementSystem.imperial,
        ).single;
        final weighed = changed(
          volume.landAnswer(
            MaterialWeight.key,
            weight.weight,
            density: concrete,
          ),
        );
        expect(texts(weighed).last, 'Weight18,225,000 ton');
        return press(weighed, 'tap:1 . 1 1 tap:1');
      }

      for (final (name, seal) in const [
        ('a second tap', 'tap:1'),
        ('=', '='),
      ]) {
        test('sealed with $name', () {
          final over = tooHeavy();
          expect(texts(over).last, 'outOfRange');

          final sealed = press(over, 'tap:1 $seal');

          expect(sealed.editing, isNull);
          expect(texts(sealed), [
            '9000000yd³',
            '×1.11',
            'Calc9,990,000yd³',
            'outOfRange',
          ]);
          expect(sealed.acceptedWeights.single.density, concrete);
        });
      }

      test('and the number typed back brings the weight back', () {
        final back = press(tooHeavy(), 'tap:1 tap:1 tap:1 ⌫ ⌫ ⌫ =');

        expect(texts(back).last, 'Weight18,225,000 ton');
      });
    });

    test('= on a value above the limit in every unit, which only a tape saved '
        'before there was one holds, lands Too large (Section 5.3)', () {
      const saved = Tape(
        chips: [
          ValueChip(
            entry: EntryBuffer([
              Token(digits: '99999999', unit: Unit.foot),
              Token(digits: '8'),
            ]),
          ),
        ],
      );

      expect(texts(press(saved, '=')), ['99999999ft 8in', 'outOfRange']);
    });

    test('a unit key on a divisor edited to 0 is taken inside the edit: only '
        'a clash of units is refused there, and = answers the 0 '
        '(Section 5.1)', () {
      final open = press(const Tape(), '6 ft ÷ 3 ft = tap:1 ⌫ ⌫ 0');

      final taken = press(open, 'ft');

      expect(
        taken.editing,
        isA<({int index, ValueChip chip})>().having(
          (open) => open.index,
          'index',
          1,
        ),
      );
      expect(texts(taken), ['6ft', '÷0ft', 'Calc2ft 0in']);
      expect(texts(press(taken, '=')), ['6ft', 'divisionByZero', '÷']);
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
