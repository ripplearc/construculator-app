import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();
  const formatter = QuantityFormatter();
  final eightFeet = Length.exact(const Rational(96), unit: Unit.foot);
  final metres2400 = Length.exact(
    const Rational(2400 * 5, 127),
    unit: Unit.millimetre,
  );

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Length answer(String keys) {
    var tape = const Tape();
    for (final key in keys.split(' ')) {
      tape = changed(switch (key) {
        'ft' => tape.pressUnit(Unit.foot),
        'in' => tape.pressUnit(Unit.inch),
        'mm' => tape.pressUnit(Unit.millimetre),
        '/' => tape.typeFraction(),
        '+' => tape.pressOperator(Operator.add),
        '×' => tape.pressOperator(Operator.multiply),
        '÷' => tape.pressOperator(Operator.divide),
        '=' => tape.pressEquals(),
        _ => tape.typeDigit(key),
      });
    }
    if (tape.chips.last case ResultChip(:final Length value)) return value;
    throw StateError('no length, the tape ends on ${tape.chips.last}');
  }

  int postsOver(
    Length length, {
    required Length every,
    FractionResolution resolution = FractionResolution.sixteenth,
  }) => trades
      .fenceFor(
        length,
        onCentre: every,
        railsPerSection: 1,
        preferences: CalculatorPreferences(fractionResolution: resolution),
      )!
      .posts;

  group('a worked-out length is rounded once before a count '
      '(UX Design Doc Section 9, "Fence")', () {
    test('80ft + 1/64in is 80ft at 1/16, so 11 posts at 8ft, also when it '
        'reads 24,384.4mm', () {
      final inFeet = answer('8 0 ft + 1 / 6 4 in =');
      final inMillimetres = answer('8 0 ft + 1 / 6 4 in = mm');
      expect(formatter.format(inMillimetres), '24,384.4mm');
      for (final length in [inFeet, inMillimetres]) {
        expect(postsOver(length, every: eightFeet), 11);
        expect(trades.spacingCountsFor(length, [eightFeet]).single.members, 11);
        expect(
          postsOver(
            length,
            every: eightFeet,
            resolution: FractionResolution.sixtyFourth,
          ),
          12,
          reason: '1/64in is a step of its own at 1/64',
        );
      }
    });

    test('4800.2mm × 2 is 9,600mm to the nearest 1mm, so 5 posts at 2400mm, '
        'also when it reads in feet', () {
      final inMillimetres = answer('4 8 0 0 . 2 mm × 2 =');
      expect(formatter.format(inMillimetres), '9,600.4mm');
      expect(postsOver(inMillimetres, every: metres2400), 5);
      expect(
        postsOver(inMillimetres.spelledIn(Unit.footInch), every: metres2400),
        5,
      );
      expect(
        postsOver(answer('4 8 0 0 . 3 mm × 2 ='), every: metres2400),
        6,
        reason: '9,600.6mm is 9,601mm',
      );
      expect(
        postsOver(answer('1 2 0 0 . 1 5 mm × 2 ='), every: metres2400),
        2,
        reason: '2,400.3mm is 2,400mm, where the nearest 1/16in is 2,400.3mm',
      );
    });

    test('a typed length keeps the digits it shows: 9,600.4mm is a little '
        'over four spacings', () {
      final typed =
          const QuantityParser().parse(const [
                Token(digits: '9600.4', unit: Unit.millimetre),
              ])!
              as Length;
      expect(postsOver(typed, every: metres2400), 6);
    });

    test('the rounded length keeps its unit, its first unit and that it was '
        'worked out, so a second round changes nothing', () {
      final counted = const QuantityFormatter(
        preferences: CalculatorPreferences(
          fractionResolution: FractionResolution.sixteenth,
        ),
      ).lengthAsCounted(answer('8 0 ft + 1 / 6 4 in = mm'));
      expect(counted.inches, const Rational(960));
      expect(counted.unit, Unit.millimetre);
      expect(counted.firstMadeIn, Unit.footInch);
      expect(counted.isWorkedOut, isTrue);
    });

    test('a length with too many digits to round exactly is counted as it '
        'is', () {
      final long = Length.exact(
        const Rational(Rational.maxMagnitude),
        unit: Unit.millimetre,
        isWorkedOut: true,
      );
      expect(formatter.lengthAsCounted(long).inches, long.inches);
    });
  });

  group('a length knows if it was worked out and its first unit', () {
    test('a sum, a product, a quotient and a rule work one out; a typed one '
        'is not worked out, also in another unit', () {
      for (final keys in ['1 ft + 1 ft =', '1 ft × 3 =', '9 ft ft ÷ 7 ft =']) {
        expect(answer(keys).isWorkedOut, isTrue, reason: keys);
      }
      for (final typed in [
        const Length(64, unit: Unit.foot),
        const Length.exact(Rational(7, 3), unit: Unit.foot),
      ]) {
        final inYards = typed.spelledIn(Unit.yard);
        expect(inYards.isWorkedOut, isFalse);
        expect(inYards.firstMadeIn, Unit.foot);
      }
    });

    test('another unit changes neither, whichever way the length is kept', () {
      for (final length in [
        const Length(64, unit: Unit.metre, isWorkedOut: true),
        const Length.exact(Rational(7, 3), unit: Unit.metre, isWorkedOut: true),
        Length.computed(12.3, unit: Unit.metre),
      ]) {
        final read = length.spelledIn(Unit.foot).spelledIn(Unit.yard);
        expect(read.isWorkedOut, isTrue);
        expect(read.firstMadeIn, Unit.metre);
        expect(read, length.spelledIn(Unit.yard));
      }
    });

    test('a typed length too long for a fraction is still a typed one', () {
      final typed =
          const QuantityParser().parse(const [
                Token(digits: '8', unit: Unit.foot),
                Token(digits: '1.23456789012341', unit: Unit.inch),
              ])!
              as Length;
      expect(typed.isKeptToPartOfATick, isTrue);
      expect(typed.isWorkedOut, isFalse);
    });

    test('⌫ on a raised value gives back a typed length', () {
      final length = const UnitLadder().lowered(const Area(768 * 768));
      expect(length, const Length(768, unit: Unit.foot));
      expect((length! as Length).isWorkedOut, isFalse);
    });

    test('every length a rule answers is worked out', () {
      const rules = DeterministicRules();
      Length feet(int value) =>
          Length.exact(Rational(value * 12), unit: Unit.foot);
      for (final values in [
        {DimensionKey.radius.id: feet(3)},
        {DimensionKey.diameter.id: feet(3)},
        {
          DimensionKey.diameter.id: feet(3),
          DimensionKey.sides.id: const Scalar(6),
        },
        {DimensionKey.run.id: feet(8), DimensionKey.rise.id: feet(2)},
        {DimensionKey.chord.id: feet(8), DimensionKey.rise.id: feet(2)},
      ]) {
        final lengths = [
          for (final answer in rules.answersFor(values))
            if (answer.value case final Length length) length,
        ];
        expect(lengths, isNotEmpty, reason: '$values');
        for (final length in lengths) {
          expect(length.isWorkedOut, isTrue, reason: '$values $length');
        }
      }
    });
  });
}
