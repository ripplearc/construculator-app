import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  test(
    'the limit is read with the decimals typed on the way, in the first unit '
    'only',
    () {
      final yards = Length.exact(
        const Rational(19999999994, 1000) * Unit.yard.inchesPer,
        unit: Unit.yard,
      );
      expect(formatter.isTooLarge(yards), isFalse);
      expect(
        formatter.isTooLarge(yards, typed: TypedDecimals(3, unit: Unit.yard)),
        isTrue,
      );
      expect(
        formatter.isTooLarge(yards, typed: TypedDecimals(3, unit: Unit.foot)),
        isFalse,
      );
    },
  );

  test('a tiny value that its typed decimals still show is a number, not '
      'words', () {
    final yards = Length.exact(
      const Rational(3 * 36, 100000).reduced,
      unit: Unit.yard,
    );
    expect(formatter.format(yards), 'Under 0.0001yd');
    expect(
      formatter.format(yards, typed: TypedDecimals(5, unit: Unit.yard)),
      '0.00003yd',
    );
    expect(
      formatter.format(yards, typed: TypedDecimals(5, unit: Unit.metre)),
      'Under 0.0001yd',
    );
  });

  test('a price and a waste factor keep every decimal they were typed with '
      '(number display rules of 17 December 2026, part N10)', () {
    expect(
      formatter.formatRate(
        const CostRate(unit: RateUnit.squareInch, dollars: 0.08545),
      ),
      '\$0.08545/in²',
    );
    expect(formatter.formatWaste(12.345), '12.345%');
  });
}
