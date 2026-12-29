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
        expect(
          writer.write(58.026, DecimalRules.grade, typedDecimals: 3),
          '58',
        );
      });
    });

    group('marks', () {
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
        expect(writer.write(-0.001, DecimalRules.area), '0');
      });

      test('a number with no unit stops at twenty decimals', () {
        expect(
          writer.write(3.3e-19, DecimalRules.plain),
          '0.00000000000000000033',
        );
        expect(
          writer.write(3.3e-20, DecimalRules.plain),
          '0.00000000000000000003',
        );
      });

      test('no number is written in the scientific form (rule B11)', () {
        expect(writer.write(3.3e-7, DecimalRules.plain), '0.00000033');
        expect(writer.write(1e-7, DecimalRules.plain), '0.0000001');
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

    test('money keeps its two decimals, the short form one, and a price two '
        'and every other one it was typed with', () {
      String write(double value, DecimalRules rules) =>
          const DecimalNumberFormatter().write(value, rules);
      expect(write(196800, DecimalRules.money), '196800.00');
      expect(write(81.635, DecimalRules.money), '81.64');
      expect(write(20, DecimalRules.shortMoney), '20.0');
      expect(write(24.65, DecimalRules.shortMoney), '24.7');
      expect(write(6.5, DecimalRules.rate), '6.50');
      expect(write(0.0125, DecimalRules.rate), '0.0125');
      expect(write(0.004, DecimalRules.rate), '0.004');
      expect(write(0.00001, DecimalRules.rate), '0.00001');
      expect(write(19999999.1234567, DecimalRules.rate), '19999999.1234567');
      expect(write(0, DecimalRules.rate), '0.00');
    });

    test('a typed number is written as it was typed: never rounded, not even '
        'past twelve digits, and with no zeros at its end', () {
      String write(double value) =>
          const DecimalNumberFormatter().write(value, DecimalRules.typed);
      expect(write(2.555), '2.555');
      expect(write(99.999), '99.999');
      expect(write(1.12345678901234), '1.12345678901234');
      expect(write(0.0000001), '0.0000001');
      expect(write(10), '10');
      expect(write(0), '0');
    });

    test('the rules of a typed number are not those of a rounded one', () {
      expect(DecimalRules.typed, isNot(const DecimalRules.fixed(0)));
    });
  });
}
