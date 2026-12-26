import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

  group('small numbers of 17 December 2026 (CA-1639)', () {
    Volume cubicYards(double amount) => Volume(amount * 27, unit: Unit.yard);
    Area squareFeet(double amount) => Area(amount * squareTicksPerSquareFoot);
    Length metric(Rational millimetres, Unit unit) =>
        Length.exact(millimetres * const Rational(5, 127), unit: unit);

    test('rows 5, 6, 10, 12 and 25: a volume below 1 shows two significant '
        'digits, up to four decimals, on both sides of zero', () {
      expect(formatter.format(cubicYards(0.0045)), '0.0045yd³');
      expect(formatter.format(cubicYards(0.00042)), '0.0004yd³');
      expect(formatter.format(cubicYards(0.994)), '0.99yd³');
      expect(formatter.format(cubicYards(0.0996)), '0.1yd³');
      expect(formatter.format(cubicYards(-2 / 27)), '-0.074yd³');
    });

    test('rows 3 and 19: typed decimals count beside the significant '
        'digits, the larger of the two', () {
      String typed(double amount, int decimals) => formatter.format(
        cubicYards(amount),
        typedDecimals: decimals,
        homeUnit: Unit.yard,
      );
      expect(typed(0.074, 3), '0.074yd³');
      expect(typed(1.23456 / 7, 5), '0.17637yd³');
      expect(typed(0.0045, 1), '0.0045yd³');
    });

    test('rows 29 and 30: a small area in feet, yards and metres', () {
      final sixSquareInches = squareFeet(6 / 144);
      expect(formatter.format(sixSquareInches), '0.042ft²');
      expect(
        formatter.format(sixSquareInches.spelledIn(Unit.yard)),
        '0.0046yd²',
      );
      expect(
        formatter.format(sixSquareInches.spelledIn(Unit.metre)),
        '0.0039m²',
      );
      expect(formatter.format(squareFeet(1 / 64 / 144)), '0.0001ft²');
    });

    test('a small area shows two significant digits in a big unit', () {
      const twoSquareInches = Area(
        2.0 * Area.squareTicksPerSquareInch,
        unit: Unit.inch,
      );
      expect(formatter.format(twoSquareInches), '2in²');
      expect(
        formatter.format(twoSquareInches.spelledIn(Unit.yard)),
        '0.0015yd²',
      );
    });

    test('rows 40 and 41: a light weight in tons is never 0 ton', () {
      final twoCubicInchesOfConcrete = Weight(
        2 / 46656 * 4050 * 100,
        unit: Unit.ton,
      );
      expect(formatter.format(twoCubicInchesOfConcrete), '0.0001 ton');
      expect(formatter.format(const Weight(7800, unit: Unit.ton)), '0.039 ton');
    });

    test('rows 67 and 68: 4in in feet reads 0.33ft and 1in 0.083ft', () {
      expect(
        formatter.format(Length.exact(const Rational(4), unit: Unit.foot)),
        '0.33ft',
      );
      expect(
        formatter.format(Length.exact(const Rational(1), unit: Unit.foot)),
        '0.083ft',
      );
    });

    test('rows 75 and 76: metres below 1 show two significant digits, also '
        'at the 0.0 setting, which 1m and more keep', () {
      const oneDecimal = QuantityFormatter(
        preferences: CalculatorPreferences(
          metreDisplay: MetreDisplay.oneDecimal,
        ),
      );
      final short = metric(const Rational(74), Unit.metre);
      expect(formatter.format(short), '0.074m');
      expect(oneDecimal.format(short), '0.074m');
      expect(
        oneDecimal.format(metric(const Rational(740), Unit.metre)),
        '0.74m',
      );
      expect(
        oneDecimal.format(metric(const Rational(1740), Unit.metre)),
        '1.7m',
      );
    });

    test('rows 78 to 81: millimetres keep two decimals', () {
      String millimetres(Rational amount) =>
          formatter.format(metric(amount, Unit.millimetre));
      expect(millimetres(const Rational(1001)), '1,001mm');
      expect(millimetres(const Rational(5, 3)), '1.67mm');
      expect(millimetres(const Rational(3, 4)), '0.75mm');
      expect(millimetres(const Rational(2, 5)), '0.4mm');
      expect(millimetres(const Rational(36576, 10)), '3,657.6mm');
    });

    test('the Meter length display setting is for metres alone', () {
      for (final display in MetreDisplay.values) {
        final set = QuantityFormatter(
          preferences: CalculatorPreferences(metreDisplay: display),
        );
        expect(
          set.format(metric(const Rational(5, 3), Unit.millimetre)),
          '1.67mm',
          reason: '$display',
        );
        expect(
          set.format(metric(const Rational(50, 3), Unit.centimetre)),
          '1.67cm',
          reason: '$display',
        );
      }
    });

    test('a length below 1 is counted on with the two significant digits it '
        'shows: 0.0744m as 0.074m and 0.0833ft as 0.083ft', () {
      expect(
        formatter.lengthAsWritten(metric(const Rational(744, 10), Unit.metre)),
        metric(const Rational(74), Unit.metre),
      );
      expect(
        formatter.lengthAsWritten(
          Length.exact(const Rational(833 * 12, 10000), unit: Unit.foot),
        ),
        Length.exact(const Rational(83 * 12, 1000), unit: Unit.foot),
      );
    });

    test('a count keeps the zeros of its two decimals, also one saved '
        'with a count of decimals of its own', () {
      for (final decimals in [null, 2, 3]) {
        String count(double value) => formatter.format(
          Scalar(value, decimals: decimals, padsDecimals: true),
        );
        expect(count(12.5), '12.50', reason: '$decimals');
        expect(count(1 / 32), '0.031', reason: '$decimals');
      }
    });

    test('a value typed with more decimals than its unit shows is a number '
        'in its home unit, and in words in another', () {
      final typed = cubicYards(0.00001);
      String shown(Volume value) =>
          formatter.format(value, typedDecimals: 5, homeUnit: Unit.yard);
      expect(shown(typed), '0.00001yd³');
      expect(shown(cubicYards(0.000001)), 'Under 0.0001yd³');
      expect(shown(typed.spelledIn(Unit.metre)), 'Under 0.0001m³');
    });
  });

  test('a computed length is written from its exact value on the strip and '
      'on the chip it lands: the diagonal of 13ft by 13ft is 18.38ft', () {
    final diagonal = Length.computed(
      13 * Length.ticksPerFoot * math.sqrt2,
      unit: Unit.foot,
    );
    expect(formatter.format(diagonal), '18.38ft');
    expect(formatter.tokens(diagonal), const [
      Token(digits: '18.38', unit: Unit.foot),
    ]);
  });
}
