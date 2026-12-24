import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const writer = DecimalNumberFormatter();

  test('two DecimalRules are equal only when every setting is the same', () {
    DecimalRules rules({
      int decimals = 2,
      int keptZeros = 1,
      int smallDecimals = 4,
      bool usesTypedDecimals = true,
    }) => DecimalRules(
      decimals: decimals,
      keptZeros: keptZeros,
      smallDecimals: smallDecimals,
      usesTypedDecimals: usesTypedDecimals,
    );
    expect(rules(), rules());
    for (final other in [
      rules(decimals: 3),
      rules(keptZeros: 0),
      rules(smallDecimals: 5),
      rules(usesTypedDecimals: false),
    ]) {
      expect(rules(), isNot(other));
    }
  });

  group('DecimalNumberFormatter', () {
    group('clean (rule B4)', () {
      test('takes the noise of float math off at 12 significant digits', () {
        expect(DecimalNumberFormatter.clean(89.999999999999986), 90);
        expect(DecimalNumberFormatter.clean(89.999999999999), 90);
        expect(DecimalNumberFormatter.clean(0.1 + 0.2), 0.3);
        expect(DecimalNumberFormatter.clean(-0.9999999999999999), -1);
      });

      test('keeps the twelfth digit and drops the thirteenth', () {
        expect(DecimalNumberFormatter.clean(1.23456789012), 1.23456789012);
        expect(DecimalNumberFormatter.clean(1.234567890123), 1.23456789012);
      });

      test('keeps twelve digits of a number of ten billion or more too, on '
          'both sides of zero', () {
        expect(
          DecimalNumberFormatter.clean(9999999999.996),
          closeTo(10000000000, 1e-9),
        );
        expect(DecimalNumberFormatter.clean(10000000000.126), 10000000000.1);
        expect(
          DecimalNumberFormatter.clean(-2540000000000026),
          -2540000000000000,
        );
        expect(
          DecimalNumberFormatter.clean(1.234567890123456e25),
          1.23456789012e25,
        );
      });
    });

    group('ties round away from zero (rule B5)', () {
      const twoDecimals = DecimalRules(decimals: 2);

      test('on both sides of zero with the same digits (rule B6)', () {
        final ties = {
          0.125: '0.13',
          1.005: '1.01',
          4.645: '4.65',
          22.275: '22.28',
        };
        for (final MapEntry(key: value, value: text) in ties.entries) {
          expect(writer.write(value, twoDecimals), text);
          expect(writer.write(-value, twoDecimals), '-$text');
        }
      });

      test('just below a tie rounds down', () {
        expect(writer.write(1.00499, twoDecimals), '1');
        expect(writer.write(0.12499, twoDecimals), '0.12');
      });

      test('a tie that float math left just below itself still rounds up', () {
        expect(writer.write(1.0049999999999997, twoDecimals), '1.01');
      });

      test('a round-up carries through every nine', () {
        expect(writer.write(0.999, twoDecimals), '1');
        expect(writer.write(999.995, twoDecimals), '1000');
      });
    });

    group('zeros at the end', () {
      test('go, with the point when no decimal is left', () {
        expect(writer.write(16.5, const DecimalRules(decimals: 2)), '16.5');
        expect(writer.write(100, const DecimalRules(decimals: 2)), '100');
        expect(writer.write(100, const DecimalRules(decimals: 0)), '100');
      });

      test('stay down to the kept count', () {
        const count = DecimalRules(decimals: 2, keptZeros: 2);
        expect(writer.write(572, count), '572.00');
        expect(writer.write(643.5, count), '643.50');
        expect(writer.write(0, count), '0.00');
        const oneKept = DecimalRules(decimals: 3, keptZeros: 1);
        expect(writer.write(2, oneKept), '2.0');
        expect(writer.write(2.125, oneKept), '2.125');
      });
    });

    group('a number below 1', () {
      const small = DecimalRules(decimals: 2, smallDecimals: 4);

      test('gets the decimals that show two significant digits', () {
        expect(writer.write(2 / 27, small), '0.074');
        expect(writer.write(0.0045, small), '0.0045');
        expect(writer.write(0.994, small), '0.99');
        expect(writer.write(0.0996, small), '0.1');
        expect(writer.write(-2 / 27, small), '-0.074');
      });

      test('gets no more than the limit of its kind', () {
        expect(writer.write(0.00042, small), '0.0004');
      });

      test('keeps the decimals of its kind when no limit is given', () {
        expect(writer.write(2 / 27, const DecimalRules(decimals: 2)), '0.07');
      });

      test('1 and more keep the decimals of the kind', () {
        expect(writer.write(1.0074, small), '1.01');
      });
    });

    group('the settings table (part N2, CA-1639)', () {
      test('a length, an area, a volume and a weight show two decimals from 1 '
          'up, and two significant digits below it, up to four decimals', () {
        for (final kind in [
          DecimalRules.length,
          DecimalRules.area,
          DecimalRules.volume,
          DecimalRules.weight,
        ]) {
          expect(writer.write(16.6667, kind), '16.67');
          expect(writer.write(7.5, kind), '7.5');
          expect(writer.write(2 / 27, kind), '0.074');
          expect(writer.write(0.00042, kind), '0.0004');
          expect(writer.write(0.000042, kind), '0');
        }
      });

      test('a count does the same, keeps the zeros of its two decimals and '
          'takes no typed decimals', () {
        expect(writer.write(572, DecimalRules.count), '572.00');
        expect(writer.write(643.5, DecimalRules.count), '643.50');
        expect(writer.write(0.03125, DecimalRules.count), '0.031');
        expect(writer.write(0.00042, DecimalRules.count), '0.0004');
        expect(writer.write(0.0996, DecimalRules.count), '0.10');
        expect(
          writer.write(5.625, DecimalRules.count, typedDecimals: 3),
          '5.63',
        );
      });

      test('degrees keep the zeros of their two decimals, and an angle below '
          '1° shows two significant digits, up to six decimals (CA-1643)', () {
        expect(writer.write(90, DecimalRules.degrees), '90.00');
        expect(writer.write(53.1, DecimalRules.degrees), '53.10');
        expect(writer.write(0, DecimalRules.degrees), '0.00');
        expect(writer.write(0.00057296, DecimalRules.degrees), '0.00057');
        expect(writer.write(0.0000057296, DecimalRules.degrees), '0.000006');
        expect(
          writer.write(40.125, DecimalRules.degrees, typedDecimals: 3),
          '40.125',
        );
      });

      test('a grade shows two decimals with no zeros at the end, and two '
          'significant digits below 1%, up to four decimals (CA-1643)', () {
        expect(writer.write(100 / 12, DecimalRules.grade), '8.33');
        expect(writer.write(7, DecimalRules.grade), '7');
        expect(writer.write(0.0521, DecimalRules.grade), '0.052');
        expect(writer.write(0.00042, DecimalRules.grade), '0.0004');
      });
    });

    group('typed decimals (rule N3)', () {
      test('a number never shows fewer decimals than were typed', () {
        expect(
          writer.write(2.234, DecimalRules.volume, typedDecimals: 3),
          '2.234',
        );
        expect(
          writer.write(3.375, DecimalRules.volume, typedDecimals: 1),
          '3.38',
        );
      });

      test('are never above six', () {
        expect(
          writer.write(1.23456789, DecimalRules.volume, typedDecimals: 8),
          '1.234568',
        );
      });

      test('do not reach a kind that does not use them', () {
        expect(
          writer.write(
            5.625,
            const DecimalRules(decimals: 2, usesTypedDecimals: false),
            typedDecimals: 3,
          ),
          '5.63',
        );
      });

      test('reach a grade', () {
        expect(
          writer.write(58.026, DecimalRules.grade, typedDecimals: 3),
          '58.026',
        );
      });
    });

    group('round gives the number that write writes', () {
      const twoDecimals = DecimalRules(decimals: 2);

      test('with the clean first and a tie away from zero', () {
        expect(writer.round(1.005, twoDecimals), 1.01);
        expect(writer.round(-1.005, twoDecimals), -1.01);
        expect(writer.round(1.0049999999999997, twoDecimals), 1.01);
        expect(writer.round(1.00499, twoDecimals), 1);
      });

      test('zero for a value that shows as 0, on both sides, never -0', () {
        expect(writer.round(0, twoDecimals), 0);
        expect(writer.round(0.004, twoDecimals), 0);
        expect(writer.round(-0.004, twoDecimals).isNegative, isFalse);
      });

      test('with the decimals of the kind and the typed ones', () {
        expect(writer.round(0.01299, DecimalRules.plain), 0.013);
        expect(
          writer.round(2.2344, DecimalRules.volume, typedDecimals: 3),
          2.234,
        );
      });

      test('also above the largest number a result shows', () {
        expect(writer.round(19999999.995, twoDecimals), 20000000);
        expect(writer.round(2.5e21, twoDecimals), 2.5e21);
      });
    });

    group('roundExactly gives the number of round as an exact fraction', () {
      test('on both sides of zero, with the clean first', () {
        expect(
          writer.roundExactly(80.005, DecimalRules.length),
          const Rational(8001, 100),
        );
        expect(
          writer.roundExactly(-80.0049999999999, DecimalRules.length),
          const Rational(-8001, 100),
        );
        expect(
          writer.roundExactly(480.4, DecimalRules.whole),
          const Rational(480),
        );
      });

      test('zero for a value that shows as 0', () {
        for (final value in [0.0, 0.00004, -0.00004]) {
          expect(
            writer.roundExactly(value, DecimalRules.length),
            Rational.zero,
          );
        }
      });

      test('with two significant digits below 1', () {
        expect(
          writer.roundExactly(-2 / 27, DecimalRules.length),
          const Rational(-74, 1000),
        );
      });

      test('a number with more digits than a fraction keeps is refused', () {
        expect(
          () => writer.roundExactly(1e15, DecimalRules.length),
          throwsA(isA<RationalOverflow>()),
        );
      });
    });

    test('a value that is not finite is refused', () {
      for (final value in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        expect(
          () => writer.write(value, DecimalRules.area),
          throwsA(isA<AssertionError>()),
        );
      }
    });

    test('plain digits take the separator in the whole part only, below '
        'zero too (rules B6 and B10)', () {
      const texts = {
        '0': '0',
        '999': '999',
        '1000': '1,000',
        '15000': '15,000',
        '3639168': '3,639,168',
        '61728.39': '61,728.39',
        '999.12345': '999.12345',
        '-999': '-999',
        '-15000.5': '-15,000.5',
      };
      for (final MapEntry(key: digits, value: text) in texts.entries) {
        expect(DecimalNumberFormatter.withThousands(digits), text);
      }
    });

    group('marks', () {
      test('are those of the language and leave the digits as they are '
          '(rule B12)', () {
        const french = NumberMarks(decimal: ',', group: ' ', minus: '−');
        String inFrench(double value) => writer.write(
          value,
          DecimalRules.volume,
          groupThousands: true,
          marks: french,
        );
        expect(inFrench(5.225), '5,23');
        expect(inFrench(-1234567.891), '−1 234 567,89');
        expect(inFrench(1000), '1 000');
        expect(inFrench(-0.00001), '0');
        expect(inFrench(-0.074), '−0,074');
      });

      test('compare by the marks they hold', () {
        expect(
          NumberMarks(
            decimal: ['.'].single,
            group: [','].single,
            minus: ['-'].single,
          ),
          NumberMarks.english,
        );
        expect(
          const NumberMarks(decimal: ',', group: ',', minus: '-'),
          isNot(NumberMarks.english),
        );
      });

      test('group the thousands of the whole part only', () {
        expect(
          writer.write(12345.678, DecimalRules.volume, groupThousands: true),
          '12,345.68',
        );
        expect(
          writer.write(-1234567, DecimalRules.volume, groupThousands: true),
          '-1,234,567',
        );
        expect(
          writer.write(999, DecimalRules.volume, groupThousands: true),
          '999',
        );
        expect(writer.write(12345.678, DecimalRules.volume), '12345.68');
      });

      test('a negative number that rounds to zero has no minus sign', () {
        expect(writer.write(-0.00001, DecimalRules.area), '0');
      });

      test('a number with no unit stops at four decimals', () {
        expect(writer.write(1 / 78, DecimalRules.plain), '0.013');
        expect(writer.write(1 / 128, DecimalRules.plain), '0.0078');
        expect(writer.write(0.00005, DecimalRules.plain), '0.0001');
        expect(writer.write(0.00004, DecimalRules.plain), '0');
      });

      test('no number is written in the scientific form (rule B11)', () {
        expect(writer.write(3.3e-7, DecimalRules.rate), '0.00000033');
        expect(writer.write(1e-7, DecimalRules.rate), '0.0000001');
        expect(
          writer.write(2.5e21, DecimalRules.area),
          '2500000000000000000000',
        );
        expect(
          writer.write(1.234e23, DecimalRules.area),
          '123400000000000000000000',
        );
      });
    });

    group('writeInFull', () {
      test('writes an exact number whose decimals end within six', () {
        for (final (value, text) in const [
          (Rational(1, 8), '0.125'),
          (Rational(1, 64), '0.015625'),
          (Rational(25, 16), '1.5625'),
          (Rational(13, 2), '6.5'),
          (Rational(8, 8), '1'),
          (Rational(0), '0'),
          (Rational(120), '120'),
          (Rational(1, 1000000), '0.000001'),
          (Rational(-1, 8), '-0.125'),
          (Rational(3, 24), '0.125'),
        ]) {
          expect(writer.writeInFull(value), text);
        }
      });

      test('and no other', () {
        for (final value in const [
          Rational(1, 3),
          Rational(1, 128),
          Rational(100, 7),
          Rational(1, 10000000),
        ]) {
          expect(writer.writeInFull(value), isNull, reason: '$value');
        }
      });

      test('writes every digit of a long number, and one past the size a '
          'whole number of a double holds', () {
        expect(
          writer.writeInFull(const Rational(12345678123456, 1000000)),
          '12345678.123456',
        );
        expect(
          writer.writeInFull(const Rational(Rational.maxMagnitude)),
          '9007199254740992',
        );
      });

      test('with the marks of a language', () {
        expect(
          writer.writeInFull(
            const Rational(-12345125, 1000),
            groupThousands: true,
            marks: const NumberMarks(decimal: ',', group: '.', minus: '−'),
          ),
          '−12.345,125',
        );
      });
    });

    test('money keeps its two decimals, the short form one, and a price two '
        'and every one it has, and a waste factor what it has', () {
      String write(double value, DecimalRules rules) =>
          const DecimalNumberFormatter().write(value, rules);
      expect(write(196800, DecimalRules.money), '196800.00');
      expect(write(81.635, DecimalRules.money), '81.64');
      expect(write(20, DecimalRules.shortMoney), '20.0');
      expect(write(24.65, DecimalRules.shortMoney), '24.7');
      expect(write(6.5, DecimalRules.rate), '6.50');
      expect(write(0.0125, DecimalRules.rate), '0.0125');
      expect(write(0.004, DecimalRules.rate), '0.004');
      expect(write(0.00000012345, DecimalRules.rate), '0.00000012345');
      expect(write(7, DecimalRules.waste), '7');
      expect(write(12.34567, DecimalRules.waste), '12.34567');
    });

    test('the smallest number a kind writes is the last of its decimals for '
        'a small number, and 1 for whole numbers (rule B8)', () {
      expect(DecimalRules.length.smallestStep, '0.0001');
      expect(DecimalRules.acres.smallestStep, '0.0001');
      expect(DecimalRules.shortMoney.smallestStep, '0.1');
      expect(DecimalRules.whole.smallestStep, '1');
    });
  });
}
