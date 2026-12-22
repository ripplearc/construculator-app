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
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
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

  test('decimal feet raise like any other number: 616.5 [Feet] [Feet] '
      'is 616.5ft², [Feet] again 616.5ft³, and [Inch] on 616.5ft still '
      'reads 7398in (decision tree row 62)', () {
    expect(texts(press(const Tape(), '6 1 6 . 5 ft ft')), ['616.5ft²']);
    expect(texts(press(const Tape(), '6 1 6 . 5 ft ft ft')), ['616.5ft³']);
    expect(texts(press(const Tape(), '6 1 6 . 5 ft in')), ['7398in']);
  });

  test('a second [Feet] or [Yards] on a converted length raises the stored '
      'value and not its text: a third of a ft² × 3000 is 1,000ft² and never '
      '999ft² (rule 4.15)', () {
    expect(
      [
        for (final keys in const [
          '4 in ft ft × 3 0 0 0 =',
          '4 in yd yd × 9 0 0 0 =',
          '4 in ft ft ft × 3 0 0 0 =',
        ])
          const QuantityFormatter().format(
            (press(const Tape(), keys).chips.last as ResultChip).value,
          ),
      ],
      ['1,000ft²', '1,000yd²', '37.04yd³'],
    );
    expect(texts(press(const Tape(), '4 in ft ft')), ['0.333ft²']);
  });

  group('the length key a result is already in is refused, and the result '
      'keeps its dimension (rule 4.15; decision tree row 653)', () {
    Tape closedBracket(String keys) => changed(
      press(changed(const Tape().pressBracket()), keys).pressBracket(),
    );

    test('10 Feet × 12 Feet = then Feet stays 120ft², never 120ft³, and 2 m × '
        '3 m = then m stays 6m²', () {
      for (final (keys, unit) in const [
        ('1 0 ft × 1 2 ft =', Unit.foot),
        ('2 m × 3 m =', Unit.metre),
        ('4 5 0 in in in ÷ 9 in =', Unit.inch),
      ]) {
        expect(
          press(const Tape(), keys).pressUnit(unit),
          const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.alreadyInUnit)),
          reason: keys,
        );
      }
    });

    test('450ft³ then Feet is refused and points at 16.67yd³', () {
      final result = press(closedBracket('4 5 0 ft ft ft'), '=');
      expect(
        (result.chips.last as ResultChip).value,
        const Volume(450, unit: Unit.foot),
      );
      expect(
        result.pressUnit(Unit.foot),
        TapeUnitRefused(
          UnitKeyRefused(
            UnitKeyRefusal.alreadyInUnit,
            alternative: const Volume(450).spelledIn(Unit.yard),
          ),
        ),
      );
    });

    test('12 Feet + 6 Inch = then Feet stays 12ft 6in, never 12.5ft, and '
        'points at 150in; so do 12ft + 300mm (row 99) and 1in − 3in (rows 48 '
        'and 141)', () {
      for (final keys in const [
        '1 2 ft + 6 in =',
        '1 2 ft + 3 0 0 mm =',
        '1 in − 3 in =',
        '5 ft − 5 ft =',
      ]) {
        final result = press(const Tape(), keys);
        final value = (result.chips.last as ResultChip).value as Length;
        expect(value.unit, Unit.footInch, reason: keys);
        expect(
          result.pressUnit(Unit.foot),
          TapeUnitRefused(
            UnitKeyRefused(
              UnitKeyRefusal.alreadyInUnit,
              alternative: value.spelledIn(Unit.inch),
            ),
          ),
          reason: keys,
        );
      }
    });

    test('no other key is named when it would read Too large: 15000000ft × 1 '
        '= then Feet, and 27,000,000ft³ in yd³ then Yards (row 741)', () {
      for (final (keys, unit, other) in const [
        ('1 5 0 0 0 0 0 0 ft × 1 =', Unit.foot, Unit.inch),
        ('1 0 0 0 ft × 1 0 0 0 ft × 2 7 ft =', Unit.yard, Unit.foot),
      ]) {
        final result = press(const Tape(), keys);
        expect(
          result.pressUnit(other),
          const TapeEntryRefused(EntryRefusal.tooLarge),
          reason: keys,
        );
        expect(
          result.pressUnit(unit),
          const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.alreadyInUnit)),
          reason: keys,
        );
      }
    });

    test('Inch then Feet still reads 12ft 6in in inches and back, and a length '
        'result under the key of its own unit is refused', () {
      final length = press(const Tape(), '1 2 ft + 6 in =');
      final inches = press(length, 'in');
      expect(
        inches.pressUnit(Unit.inch),
        const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.alreadyInUnit)),
      );
      expect(
        (press(inches, 'ft').chips.last as ResultChip).value,
        (length.chips.last as ResultChip).value,
      );
      expect(
        press(const Tape(), '5 m + 1 m =').pressUnit(Unit.metre),
        const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.alreadyInUnit)),
      );
    });

    test('row 640: 50 Feet Feet × 9 Feet = (16.67yd³) then Yards is refused '
        'and points at 450ft³', () {
      expect(
        press(const Tape(), '5 0 ft ft × 9 ft =').pressUnit(Unit.yard),
        isA<TapeUnitRefused>().having(
          (outcome) => outcome.refusal,
          'refusal',
          isA<UnitKeyRefused>()
              .having((r) => r.reason, 'reason', UnitKeyRefusal.alreadyInUnit)
              .having(
                (r) => r.alternative,
                'alternative',
                isA<Volume>()
                    .having((v) => v.cubicFeet, 'cubicFeet', 450)
                    .having((v) => v.unit, 'unit', Unit.foot),
              ),
        ),
      );
    });

    test('another length key still converts: 120ft² then Yards then Feet is '
        '120ft² again', () {
      final area = press(const Tape(), '1 0 ft × 1 2 ft =');
      expect(
        (press(area, 'yd ft').chips.last as ResultChip).value,
        (area.chips.last as ResultChip).value,
      );
    });
  });

  group('a Volume of 27ft³ or more reads in yd³ by the number the screen '
      'writes (decision tree rows 646, 647 and 648)', () {
    const formatter = QuantityFormatter();
    const metric = CalculatorPreferences(system: MeasurementSystem.metric);

    Tape named(String key, String keys) => press(
      changed(
        const Tape().pressFunctionKey(
          key,
          keyWantsUnit: true,
          readsDegrees: false,
        ),
      ),
      keys,
    );

    Quantity landed(Tape tape, String key, Quantity value) =>
        switch (changed(tape.landAnswer(key, value)).chips.last) {
          ResultChip(:final value) => value,
          final chip => throw StateError('$chip landed no result'),
        };

    final box = named('Width', '3 0 ft [Length] 4 ft [Height] 4 in');

    Quantity calcOf(Tape tape) => switch (tape.chips.last) {
      ResultChip(key: Tape.calcKey, :final value) => value,
      final chip => throw StateError('$chip is not a Calc'),
    };

    test('the number the screen writes is compared: 27ft³ and 26.9997ft³, '
        'written 27, land as 1yd³, while 26.994ft³, zero and a negative '
        'volume stay in feet (decision tree rows 646 and 647)', () {
      for (final (cubicFeet, text) in const [
        (27.0, '1yd³'),
        (26.9997, '1yd³'),
        (26.995, '1yd³'),
        (26.994, '26.99ft³'),
        (0.0, '0ft³'),
        (-40.0, '-40ft³'),
      ]) {
        expect(
          formatter.format(
            landed(box, DeterministicRules.volumeKey, Volume(cubicFeet)),
          ),
          text,
        );
      }
    });

    test('row 646: 10 Feet Feet Feet − 50 Feet Feet Feet = reads -40ft³, '
        'never -1.48yd³: the 27ft³ rule is only for a positive volume', () {
      expect(
        formatter.format(
          calcOf(press(const Tape(), '1 0 ft ft ft − 5 0 ft ft ft =')),
        ),
        '-40ft³',
      );
    });

    test('row 647: 26.9997 Feet Feet Feet as an answer reads 1yd³, never '
        '27ft³, since the number the screen writes decides; 26.995 reads '
        '1yd³ and 26.994 stays 26.99ft³', () {
      expect(
        [
          for (final digits in ['2 6 . 9 9 9 7', '2 6 . 9 9 5', '2 6 . 9 9 4'])
            formatter.format(
              calcOf(press(const Tape(), '$digits ft ft ft × 1 =')),
            ),
        ],
        ['1yd³', '1yd³', '26.99ft³'],
      );
    });

    test('row 647: Metric keeps 27ft³', () {
      expect(
        formatter.format(
          calcOf(
            press(
              const Tape(preferences: metric),
              '2 6 . 9 9 9 7 ft ft ft × 1 =',
            ),
          ),
        ),
        '27ft³',
      );
    });

    test('row 647: an answer of 27 or more in any other unit keeps it: '
        '150in³, 150bf and 64m³ are never read in yd³', () {
      expect(
        [
          for (final keys in [
            '1 0 0 in in in + 5 0 in in in =',
            '1 0 0 bf + 5 0 bf =',
            '4 m × 4 m × 4 m =',
          ])
            formatter.format(calcOf(press(const Tape(), keys))),
        ],
        ['150in³', '150bf', '64m³'],
      );
    });

    test('row 648: 450 Inch Inch Inch ÷ 9 Inch = reads 50in², never '
        '0.35ft², and a length in feet still answers in ft²', () {
      expect(
        [
          for (final keys in [
            '4 5 0 in in in ÷ 9 in =',
            '4 5 0 in in in ÷ 0 . 7 5 ft =',
          ])
            formatter.format(calcOf(press(const Tape(), keys))),
        ],
        ['50in²', '0.35ft²'],
      );
    });
  });

  group('a result keeps the unit a key gave it when an edit makes it again '
      '(rule 4.8; decision tree row 48)', () {
    String shown(Tape tape) => switch (tape.chips.last) {
      ResultChip(:final value) => tape.formatter.format(value),
      final chip => fail('$chip is no result'),
    };

    for (final (keys, text) in const [
      ('1 2 ft + 6 in = in ft', '12ft 6in'),
      ('1 in + 1 in = in ft', '0.17ft'),
      ('6 ft + 6 ft = in ft', '12ft'),
      ('3 in + 3 in = yd in', '6in'),
      ('1 2 ft + 6 in = m', '3.81m'),
      ('1 0 ft × 9 ft = yd', '10yd²'),
      ('2 2 bf ÷ 1 9 = ft in', '166.74in³'),
      ('2 2 bf ÷ 1 9 = ft', '0.1ft³'),
      ('5 lbs + 6 lbs = kg', '4.99kg'),
    ]) {
      test('$keys reads $text, and a tap on the first value and = with '
          'nothing changed leaves the tape as it was', () {
        final tape = press(const Tape(), keys);

        expect(shown(tape), text);
        expect(press(tape, 'tap:0 ='), tape);
      });
    }

    test('the new answer is written as the key would write it: 12ft 6in '
        'edited to 12ft 8in is never 12.67ft, 5in is 0.42ft and 13ft is '
        'whole', () {
      final tape = press(const Tape(), '1 2 ft + 6 in = in ft tap:1');

      expect(shown(press(tape, '⌫ ⌫ 8 in =')), '12ft 8in');
      expect(shown(press(tape, '⌫ ⌫ 1 2 in =')), '13ft');
      expect(
        shown(press(const Tape(), '4 in + 9 in = in ft tap:1 ⌫ ⌫ 1 in =')),
        '0.42ft',
      );
    });

    test('a result ÷ 0 broke comes back in the unit the key gave it: 10 Feet '
        '÷ 4 in feet is 2ft 6in, never 2.5ft', () {
      final tape = press(const Tape(), '1 0 ft ÷ 4 = in ft');
      final mended = press(tape, 'tap:1 ⌫ 0 = 4 =');

      expect(shown(tape), '2ft 6in');
      expect(shown(mended), '2ft 6in');
    });

    test('a length the strip wrote in feet and inches is an area in square '
        'feet once an edit makes it one', () {
      final inches = press(const Tape(), '1 2 × 5 ft = in');
      final tape = changed(
        inches.acceptConversion(
          Length.exact(const Rational(720), unit: Unit.footInch),
        ),
      );

      expect(shown(tape), '60ft 0in');
      expect(shown(press(tape, 'tap:0 ft =')), '60ft²');
    });
  });
}
