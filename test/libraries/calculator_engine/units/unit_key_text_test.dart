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

    for (final (:row, :keys, :shown) in rows) {
      test('row $row: $keys reads $shown', () {
        expect(press(const Tape(), keys).active!.entry.text, shown);
      });
    }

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

    test('the feet of a compound are grouped on a result and never in the '
        'tokens a value is read by', () {
      const negative = Length(
        -(15000 * 12 + 6) * Length.ticksPerInch,
        unit: Unit.footInch,
      );
      expect(formatter.format(negative), '-15,000ft 6in');
      expect(formatter.format(negative, groupThousands: false), '-15000ft 6in');
      expect(
        EntryBuffer(
          formatter.tokens(
            const Length(
              (15000 * 12 + 6) * Length.ticksPerInch,
              unit: Unit.footInch,
            ),
          ),
        ).text,
        '15000ft 6in',
      );
    });
  });
}
