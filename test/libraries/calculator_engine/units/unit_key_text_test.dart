import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const parser = QuantityParser();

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
        'ton' => current.pressUnit(Unit.ton),
        'mton' => current.pressUnit(Unit.metricTon),
        'bf' => current.pressUnit(Unit.boardFoot),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '=' => current.pressEquals(),
        '/' => current.typeFraction(),
        '⌫' => current.backspace(),
        '[Width]' => current.pressFunctionKey('Width'),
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

  group('CA-1644: the unit key rows of the number display rules of 17 '
      'December 2026', () {
    const rows = [
      (row: 1, keys: '2 ft ft ft yd', shown: '0.074yd³'),
      (row: 36, keys: '0 . 1 1 8 4 m m m bf', shown: '50.18bf'),
      (row: 41, keys: '7 8 lbs ton', shown: '0.039 ton'),
      (row: 67, keys: '4 in ft', shown: '0.33ft'),
      (row: 68, keys: '1 in ft', shown: '0.083ft'),
      (row: 71, keys: '1 8 ft 8 in yd', shown: '6.22yd'),
      (row: 72, keys: '[Width] 7 / 1 6 in in', shown: '0.438in'),
      (row: 127, keys: '2 0 0 0 lbs ton', shown: '1 ton'),
      (row: 128, keys: '4 0 0 0 lbs ton', shown: '2 ton'),
      (row: 129, keys: '1 0 0 0 lbs ton', shown: '0.5 ton'),
      (row: 131, keys: '2 5 0 0 lbs mton', shown: '1.13 m ton'),
    ];

    const tooSmall = [
      (keys: '0 . 0 1 lbs', key: 'ton', shown: 'Under 0.0001 ton'),
      (keys: '5 mm mm', key: 'm', shown: 'Under 0.0001m²'),
      (keys: '1 mm mm mm', key: 'yd', shown: 'Under 0.0001yd³'),
      (keys: '0 . 0 1 mm', key: 'm', shown: 'Under 0.0001m'),
      (keys: '0 . 0 0 1 mm', key: 'in', shown: 'Under 1/16in'),
    ];

    for (final (:row, :keys, :shown) in rows) {
      test('row $row: $keys reads $shown', () {
        expect(press(const Tape(), keys).active!.entry.text, shown);
      });
    }

    for (final (:keys, :key, :shown) in tooSmall) {
      test('an amount too small to show reads the words of its chip: $keys '
          '$key reads $shown, typed and as a result', () {
        final typed = press(const Tape(), keys);
        final landed = press(typed, key).active!;
        final stored = landed.value(parser)!;
        expect(landed.entry.text, shown);
        expect(formatter.format(stored), shown);
        expect(
          changed(typed.acceptConversion(stored)).active!.entry.text,
          shown,
        );
        final result = press(const Tape(), '$keys × 1 = $key').chips.last;
        expect(formatter.format((result as ResultChip).value), shown);
      });
    }

    test('the words stay with the amount: the next power, ⌫ on the power and '
        'the unit typed again', () {
      for (final (keys, text) in [
        ('5 mm mm m m', 'Under 0.0001m³'),
        ('5 mm mm m ⌫', 'Under 0.0001m'),
        ('5 mm mm m ⌫ ⌫', '0'),
        ('5 mm mm m ⌫ ⌫ m', 'Under 0.0001m'),
        ('0 . 0 1 lbs ton ⌫ ton', 'Under 0.0001 ton'),
        ('0 . 0 1 lbs ton ⌫ 5 ton', '05ton'),
        ('0 . 0 1 lbs ton ⌫ ⌫', ''),
        ('0 . 0 1 lbs ton lbs', '0.01lbs'),
        ('0 ton', '0ton'),
        ('0 lbs ton', '0 ton'),
      ]) {
        expect(texts(press(const Tape(), keys)), [text], reason: keys);
      }
      final again = press(const Tape(), '0 . 0 1 lbs ton ⌫ ton').active!;
      expect((again.value(parser)! as Weight).hundredthsOfPound, 1);
    });

    test('a landed amount too small to show still counts: 0.01lbs in tons '
        '× 200000 = is 1 ton', () {
      final tape = press(const Tape(), '0 . 0 1 lbs ton × 2 0 0 0 0 0 =');
      expect(
        tape.formatter.format((tape.chips.last as ResultChip).value),
        '1 ton',
      );
    });

    test('a length in feet and inches or in inches too small for the '
        'resolution is the words alone, a true zero is not', () {
      for (final (length, text) in [
        (const Length(1, unit: Unit.footInch), 'Under 1/16in'),
        (const Length(1, unit: Unit.inch), 'Under 1/16in'),
        (const Length(0, unit: Unit.footInch), '0ft 0in'),
        (const Length(4, unit: Unit.footInch), '0ft 0-1/16in'),
      ]) {
        expect(EntryBuffer(formatter.tokens(length)).text, text);
        expect(formatter.format(length), text);
      }
      const halves = QuantityFormatter(
        preferences: CalculatorPreferences(
          fractionResolution: FractionResolution.half,
        ),
      );
      expect(
        EntryBuffer(halves.tokens(const Length(4, unit: Unit.inch))).text,
        'Under 1/2in',
      );
    });

    test('[Feet] on a whole number of feet lands the text and the value of '
        'the chip on the strip (row 201), and a typed 2ft stays', () {
      for (final (keys, text) in [
        ('2 yd', '6ft 0in'),
        ('2 4 in', '2ft 0in'),
        ('1 2 in', '1ft 0in'),
      ]) {
        final before = press(const Tape(), keys);
        final shown = (before.active!.value(parser)! as Length).spelledIn(
          Unit.footInch,
        );
        final landed = press(before, 'ft');
        final accepted = changed(before.acceptConversion(shown));
        expect(landed.active!.entry.text, text, reason: keys);
        expect(landed.active, accepted.active, reason: keys);
        for (final next in ['⌫', '8', '8 in', '⌫ ⌫', 'ft', 'in']) {
          expect(
            texts(press(landed, next)),
            texts(press(accepted, next)),
            reason: '$keys ft $next',
          );
        }
      }
      expect(press(const Tape(), '2 ft').active!.entry.text, '2ft');
      expect(press(const Tape(), '2 4 in ft in').active!.entry.text, '24in');
      expect(press(const Tape(), '2 4 in ft ft').active!.entry.text, '2ft');
      expect(press(const Tape(), '2 4 in ft ft ft').active!.entry.text, '2ft²');
    });

    test('[Feet] on a length shown as whole feet that holds a little more '
        'goes back to feet and inches, never on to an area', () {
      const inFeet = '1 4 4 . 0 5 in ft ft';
      expect(press(const Tape(), inFeet).active!.entry.text, '12ft');
      final back = press(const Tape(), '$inFeet ft').active!;
      expect(back.entry.text, '12ft 0-1/16in');
      expect(
        back.value(parser),
        Length.exact(const Rational(2881, 20), unit: Unit.footInch),
      );
      final results = [
        for (final keys in ['', ' ft', ' ft ft', ' ft ft ft'])
          press(const Tape(), '1 4 4 . 0 5 in × 1 =$keys'),
      ];
      expect(
        [
          for (final tape in results)
            tape.formatter.format((tape.chips.last as ResultChip).value),
        ],
        ['12ft 0-1/16in', '12ft', '12ft 0-1/16in', '12ft'],
      );
      expect(
        press(const Tape(), '1 2 ft ft').active!.entry.text,
        '12ft²',
        reason: 'twelve feet exactly is still raised',
      );
    });

    test('a power taken off with ⌫ and pressed again keeps the exact area '
        'and volume (row 125)', () {
      final volume = press(const Tape(), '1 2 ft ft yd ⌫ yd yd').active!;
      expect(volume.entry.text, '1.33yd³');
      expect((volume.value(parser)! as Volume).cubicFeet, closeTo(36, 1e-9));
      final smaller = press(const Tape(), '2 ft ft ft yd ⌫ yd').active!;
      expect((smaller.value(parser)! as Volume).cubicFeet, closeTo(2, 1e-9));
      final retyped = press(const Tape(), '1 2 ft ft yd ⌫ ⌫ 4 yd yd').active!;
      expect(retyped.entry.text, '1.334yd²');
      expect(
        (retyped.value(parser)! as Area).squareFeet,
        closeTo(1.334 * 9, 1e-9),
        reason: 'a digit typed over the conversion is a typed number',
      );
    });

    test('a raised length that was rounded is written as an area, and typed '
        'digits stay', () {
      expect(
        press(const Tape(), '7 / 1 6 in in in').active!.entry.text,
        '0.44in²',
      );
      expect(
        press(const Tape(), '1 . 3 7 5 yd yd yd').active!.entry.text,
        '1.375yd³',
      );
      final wholeMetres = Tape(
        preferences: const CalculatorPreferences(
          metreDisplay: MetreDisplay.oneDecimal,
        ),
      );
      expect(press(wholeMetres, '4 1 in m m').active!.entry.text, '1.04m²');
    });

    test('a ton whose unit is taken off with ⌫ and pressed again keeps the '
        'exact weight', () {
      final ton = press(const Tape(), '2 0 0 1 lbs ton').active!;
      final again = press(const Tape(), '2 0 0 1 lbs ton ⌫ ton').active!;
      expect(ton.entry.text, '1 ton');
      expect(
        [
          ton,
          again,
        ].map((chip) => (chip.value(parser)! as Weight).hundredthsOfPound),
        [200100, 200100],
      );
    });

    test('row 132: 100lbs − 100lbs = then the ton key reads 0 ton', () {
      final zero = press(const Tape(), '1 0 0 lbs − 1 0 0 lbs = ton');
      expect(
        zero.formatter.format((zero.chips.last as ResultChip).value),
        '0 ton',
      );
    });

    test('a typed number keeps its digits when a unit key raises it, though '
        'float math reads the stored length a hair off them', () {
      expect(
        press(const Tape(), '2 2 4 . 1 4 9 m m').active!.entry.text,
        '224.149m²',
      );
      expect(
        press(const Tape(), '2 2 4 . 1 4 9 m m m').active!.entry.text,
        '224.149m³',
      );
    });
  });

  group('CA-1644: a key after a unit key landed its text', () {
    test('a digit after a converted length that was rounded starts its own '
        'chip (rules B2 and B3)', () {
      expect(texts(press(const Tape(), '[Width] 1 8 ft 8 in yd 5')), [
        'Width6.22yd',
        '5',
      ]);
    });

    test('a fraction or inches typed after a rounded conversion are never '
        'added to the number on screen', () {
      for (final (keys, chips) in [
        ('1 2 1 9 mm in 1 / 2 in', ['48in', '1/2in']),
        ('1 2 1 9 mm ft 1 / 2 in', ['4ft 0in', '1/2in']),
        ('6 1 0 mm ft 6 in', ['2ft 0in', '6in']),
      ]) {
        final tape = press(const Tape(), keys);
        expect(texts(tape), chips, reason: keys);
        expect(
          (tape.chips.first as ValueChip).value(parser),
          isA<Length>().having(
            (length) => length.inches,
            'inches',
            isNot(const Rational(48)),
          ),
          reason: keys,
        );
      }
      expect(
        texts(press(const Tape(), '4 ft in 1 / 2 in')),
        ['48-1/2in'],
        reason: '48in is all of 4ft, so the fraction goes on with it',
      );
      final opened = changed(const Tape().pressBracket());
      expect(
        press(opened, '1 2 1 9 mm in').typeDigit('1'),
        const TapeRefused(TapeRefusal.addAnOperatorFirst),
      );
      final edited = changed(
        press(const Tape(), '1 2 1 9 mm + 1 in').tapChip(0),
      );
      expect(
        press(edited, 'in').typeDigit('1'),
        const TapeRefused(TapeRefusal.addAnOperatorFirst),
      );
    });

    test('a part typed after a conversion stays in the value when the unit '
        'key brings the same text back (rules B2 and B13)', () {
      for (final (keys, text, inches) in [
        ('1 0 m yd m 4 mm m', '10m', const Rational(50020, 127)),
        ('1 0 m ft m 4 mm m', '10m', const Rational(50020, 127)),
        ('1 0 0 cm m 4 mm m', '1m', const Rational(5020, 127)),
        ('1 2 1 9 mm in ⌫ ⌫ ft in', '48in', const Rational(48)),
      ]) {
        for (final start in [
          const Tape(),
          changed(const Tape().pressFunctionKey('Width')),
        ]) {
          final chip = press(start, keys).active!;
          expect(chip.entry.text, text, reason: keys);
          expect((chip.value(parser)! as Length).inches, inches, reason: keys);
        }
      }
    });

    test('a power taken off with ⌫ and then another unit key converts the '
        'length the stored area leaves, never the old area or the digits: '
        '12ft² in yards is 1.3333yd² and leaves 4ft', () {
      final chip = press(const Tape(), '1 2 ft ft yd ⌫ ft').active!;
      expect(chip.entry.text, '4ft 0in');
      expect((chip.value(parser)! as Length).preciseTicks, 4 * 768);
    });

    test('board feet turned into a volume that reads as an earlier '
        'conversion did keep their own value (rules B2 and B13)', () {
      const keys = '0 . 0 2 8 3 m m m ft ⌫ ⌫ ⌫ 2 bf ft';
      final chip = press(const Tape(), keys).active!;
      expect(chip.entry.text, '1ft³');
      expect((chip.value(parser)! as Volume).cubicFeet, closeTo(1, 1e-12));
      final tape = press(const Tape(), '$keys × 1 0 0 0 0 =');
      expect(
        tape.formatter.format((tape.chips.last as ResultChip).value),
        '370.37yd³',
      );
    });

    test('inches typed after feet a unit key or the strip wrote with 0in '
        'take the place of the 0in', () {
      expect(texts(press(const Tape(), '5 yd ft')), ['15ft 0in']);
      expect(texts(press(const Tape(), '5 yd ft 2')), ['15ft 2']);
      expect(texts(press(const Tape(), '5 yd ft 2 in')), ['15ft 2in']);
      expect(texts(press(const Tape(), '5 yd ft 1 / 2 in')), ['15ft 1/2in']);
      expect(texts(press(const Tape(), '5 yd ft 2 ⌫')), ['15ft']);
      expect(texts(press(const Tape(), '5 yd ft 6 =')), [
        '15ft 6in',
        Tape.calcKey,
      ]);
      final accepted = changed(
        press(
          const Tape(),
          '5 yd',
        ).acceptConversion(const Length(15 * 768, unit: Unit.footInch)),
      );
      expect(texts(accepted), ['15ft 0in']);
      expect(texts(press(accepted, '2 in')), ['15ft 2in']);
      final edited = changed(press(const Tape(), '5 yd + 1 ft').tapChip(0));
      expect(texts(press(edited, 'ft 2 in')).first, '15ft 2in');
      expect(
        texts(press(const Tape(), '4 ft 0 in 3')),
        ['4ft 0in 3'],
        reason: 'inches typed on typed feet stay',
      );
    });

    test('⌫ on a landed fraction, then a unit key, never leaves a loose '
        'part: Inch gives the exact value back and any other key is '
        'refused (rows 101 and 547)', () {
      const refused = TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit);
      for (final (landed, text) in [
        ('1 m ft', '3ft 3-3/8in'),
        ('1 m in', '39-3/8in'),
      ]) {
        final open = press(const Tape(), '$landed ⌫');
        for (final unit in [Unit.foot, Unit.yard, Unit.metre, Unit.pound]) {
          expect(open.pressUnit(unit), refused, reason: '$landed ⌫ $unit');
        }
        final again = press(open, 'in').active!;
        expect(again.entry.text, text);
        expect(
          (again.value(parser)! as Length).inches,
          const Rational(5000, 127),
        );
      }
      expect(press(const Tape(), '7 in 1 / 2').pressUnit(Unit.foot), refused);
    });
  });

  group('CA-1644: inches with a fraction, and the feet of a compound', () {
    test('a fraction of an inch accepted from the strip reads as the strip '
        'chip wrote it, over its exact value', () {
      for (final (keys, text) in [
        ('3 9 in 3 / 8 in', '39-3/8in'),
        ('0 . 0 0 4 m', '3/16in'),
      ]) {
        final tape = press(const Tape(), keys);
        final typed = tape.active!.value(parser)! as Length;
        final offer = const UnitConverter()
            .offersFor(typed, system: tape.preferences.system)
            .whereType<Length>()
            .firstWhere((length) => length.unit == Unit.inch);
        final landed = changed(tape.acceptConversion(offer)).active!;
        expect(formatter.format(offer), text);
        expect(landed.entry.text, text);
        expect((landed.value(parser)! as Length).inches, typed.inches);
      }
    });

    test('the tokens of a length in inches write no zero before a fraction '
        'and keep a whole number, zero included (CA-1644)', () {
      String read(int ticks) =>
          EntryBuffer(formatter.tokens(Length(ticks, unit: Unit.inch))).text;
      expect(read(16), '1/4in');
      expect(read(39 * 64 + 24), '39-3/8in');
      expect(read(5 * 64), '5in');
      expect(read(0), '0in');
    });

    test('the feet of a compound are grouped on a result and a landed '
        'chip, over plain digits', () {
      const negative = Length(
        -(15000 * 12 + 6) * Length.ticksPerInch,
        unit: Unit.footInch,
      );
      expect(formatter.format(negative), '-15,000ft 6in');
      expect(formatter.format(negative, groupThousands: false), '-15000ft 6in');
      final tokens = formatter.tokens(
        const Length(
          (15000 * 12 + 6) * Length.ticksPerInch,
          unit: Unit.footInch,
        ),
      );
      expect(EntryBuffer(tokens).text, '15,000ft 6in');
      expect(tokens.first.digits, '15000');
    });
  });

  group('CA-1644 R1: ⌫ on a digit typed after a value that takes none', () {
    Quantity result(String keys) =>
        (press(const Tape(), keys).chips.last as ResultChip).value;

    test('the ⌫ that takes the last character back makes the value before it '
        'active again, so the next key goes on with it (rule 4.12)', () {
      for (final (landed, shown, next, answer) in [
        ('1 8 ft 8 in yd', '6.22yd', '× 2 2 ft =', '410.67ft²'),
        ('1 m in', '39-3/8in', '× 2 =', '6ft 6-3/4in'),
        ('3 / 4 in', '3/4in', '× 2 =', '0ft 1-1/2in'),
      ]) {
        final before = press(const Tape(), landed);
        for (final slip in [
          '1 ⌫',
          '1 2 ⌫ ⌫',
          '. ⌫',
          '. 5 ⌫ ⌫',
          '1 / ⌫ ⌫',
          '1 ft ⌫ ⌫',
        ]) {
          final tape = press(before, slip);
          expect(texts(tape), [shown], reason: '$landed $slip');
          expect(tape, before, reason: '$landed $slip');
          expect(
            formatter.format(result('$landed $slip $next')),
            answer,
            reason: '$landed $slip $next',
          );
        }
      }
    });

    test('one ⌫ removes a point typed by mistake, and the 0 the tape wrote '
        'before it (row 755)', () {
      expect(formatter.format(result('1 8 ft 8 in yd . ⌫ × 2 =')), '37ft 4in');
      expect(texts(press(const Tape(), '1 8 ft 8 in yd 0 . ⌫')), [
        '6.22yd',
        '0',
      ]);
      expect(texts(press(const Tape(), '. ⌫')), ['0']);
    });

    test('an area, a volume and a weight a unit key landed go on after the '
        'same slip', () {
      for (final (landed, shown, answer) in [
        ('1 0 ft ft yd', '1.11yd²', '2.22yd²'),
        ('1 0 ft ft ft yd', '0.37yd³', '0.74yd³'),
        ('5 0 0 1 lbs ton', '2.5 ton', '5 ton'),
      ]) {
        expect(texts(press(const Tape(), '$landed 1 ⌫')), [shown]);
        expect(formatter.format(result('$landed 1 ⌫ × 2 =')), answer);
      }
    });

    test('an operator or a name before the value stays', () {
      final added = press(const Tape(), '2 ft + 1 8 ft 8 in yd 1 ⌫');
      expect(added, press(const Tape(), '2 ft + 1 8 ft 8 in yd'));
      expect(
        formatter.format(result('2 ft + 1 8 ft 8 in yd 1 ⌫ × 2 =')),
        '41ft 4in',
      );
      final named = press(const Tape(), '[Width] 1 8 ft 8 in yd 1 ⌫');
      expect(texts(named), ['Width6.22yd']);
      expect(named, press(const Tape(), '[Width] 1 8 ft 8 in yd'));
    });

    test('an emptied chip with an operator or a name of its own stays, and so '
        'does one that is edited or follows a value that takes digits', () {
      final operator = press(const Tape(), '1 8 ft 8 in yd × 1 ⌫');
      expect(texts(operator), ['6.22yd', '']);
      expect((operator.chips.last as ValueChip).operator, Operator.multiply);
      expect(texts(press(const Tape(), '1 8 ft 8 in yd [Width] 1 ⌫')), [
        '6.22yd',
        'Width',
      ]);
      final edited = changed(
        press(const Tape(), '1 8 ft 8 in yd 1').tapChip(1),
      );
      final emptied = press(edited, '⌫');
      expect(emptied.editing!.index, 1);
      expect(texts(emptied), ['6.22yd', '']);
      final raised = press(const Tape(), '1 2 ft ft ft 5 in ⌫ ⌫');
      expect(texts(raised), ['12ft³', '']);
    });

    test('in an open bracket the digit is refused, so ⌫ takes the unit', () {
      final open = press(
        changed(const Tape().pressBracket()),
        '1 8 ft 8 in yd',
      );
      expect(
        open.typeDigit('1'),
        const TapeRefused(TapeRefusal.addAnOperatorFirst),
      );
      expect(texts(press(open, '⌫')), ['(6.22']);
    });
  });

  group(
    'CA-1644 R1: the thousands separator of a converted number (rule B10)',
    () {
      test('a unit key and the strip land the same separator, and a typed '
          'number has none', () {
        for (final (keys, text) in [
          ('1 5 0 0 0 ft yd', '5,000yd'),
          ('2 9 9 7 ft yd', '999yd'),
          ('1 5 0 0 0 yd ft', '45,000ft 0in'),
          ('1 5 0 0 0 ft in', '180,000in'),
          ('1 5 0 0 0 cm in', '5,905-1/2in'),
          ('1 5 0 0 0 in 1 / 2 in in', '15,000.5in'),
          ('1 5 0 0 0 ft ft yd', '1,666.67yd²'),
          ('7 8 yd yd yd ft', '2,106ft³'),
          ('7 8 yd yd yd bf', '25,272bf'),
          ('1 2 3 4 5 6 7 8 lbs ton', '6,172.84 ton'),
          ('1 5 0 0 0 ft', '15000ft'),
          ('1 5 0 0 0 ft ft', '15000ft²'),
        ]) {
          expect(texts(press(const Tape(), keys)), [text], reason: keys);
        }
        final typed = press(const Tape(), '1 5 0 0 0 ft');
        final offer = (typed.active!.value(parser)! as Length).spelledIn(
          Unit.yard,
        );
        expect(formatter.format(offer), '5,000yd');
        expect(
          changed(typed.acceptConversion(offer)).active,
          press(typed, 'yd').active,
        );
      });

      test('⌫ and more digits work on the plain number, and the value stays '
          'exact', () {
        for (final (keys, text, inches) in [
          ('1 5 0 0 0 ft yd ⌫ yd', '5000yd', 180000),
          ('1 5 0 0 0 ft yd ⌫ 7 yd', '50007yd', 1800252),
          ('1 5 0 0 0 ft yd 1 ⌫', '5,000yd', 180000),
          ('1 5 0 0 0 ft yd 1 ft', '5,000yd 1ft', 180012),
          ('1 5 0 0 0 yd ft 1 3 in', '45,001ft 1in', 540013),
        ]) {
          final chip = press(const Tape(), keys).active!;
          expect(chip.entry.text, text, reason: keys);
          expect(
            (chip.value(parser)! as Length).inches,
            Rational(inches),
            reason: keys,
          );
        }
        expect(texts(press(const Tape(), '1 5 0 0 0 ft yd ⌫')), ['5000']);
        expect(texts(press(const Tape(), '1 5 0 0 0 ft yd yd')), ['5,000yd²']);
        expect(texts(press(const Tape(), '1 5 0 0 0 ft yd yd ⌫')), ['5,000yd']);
      });
    },
  );

  group('a unit key that carries a value past every number the formatter '
      'writes', () {
    const tooLarge = TapeEntryRefused(EntryRefusal.tooLarge);

    test('is refused as Too large and the value stays, typed or calculated: '
        '9007200m³ in cubic millimetres', () {
      for (final keys in ['9007200 m m m', '9007200 m m m × 1 =']) {
        final tape = press(const Tape(), keys);
        final before = texts(tape);
        expect(tape.pressUnit(Unit.millimetre), tooLarge, reason: keys);
        expect(texts(tape), before, reason: keys);
      }
    });
  });

  group('CA-1644 R1: [Feet] on a length below zero (rule B6)', () {
    String landed(String keys) => formatter.format(
      (press(const Tape(), keys).chips.last as ResultChip).value,
    );

    test('it reads as the positive length does, with a minus: at one foot, '
        'just inside it and just outside it', () {
      for (final (larger, text) in [
        ('3 1 . 4 8 cm', '1ft 0in'),
        ('3 1 . 1 7 cm', '0.99ft'),
        ('3 1 . 7 8 cm', '1ft 0-1/8in'),
        ('2 0 1 cm', '6ft 6-3/4in'),
      ]) {
        expect(landed('$larger − 1 cm = ft'), text);
        expect(landed('1 cm − $larger = ft'), '-$text');
      }
    });

    test('the key goes from feet and inches to decimal feet and back', () {
      expect(landed('1 m − 2 m = ft'), '-3ft 3-3/8in');
      expect(landed('1 m − 2 m = ft ft'), '-3.28ft');
      expect(landed('1 m − 2 m = ft ft ft'), '-3ft 3-3/8in');
    });
  });
}
