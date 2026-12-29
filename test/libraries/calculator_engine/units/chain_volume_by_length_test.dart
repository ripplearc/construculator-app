import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const arithmetic = ChainArithmetic();

  Length feet(int feet) => Length(feet * Length.ticksPerFoot, unit: Unit.foot);
  Length inches(int inches) =>
      Length(inches * Length.ticksPerInch, unit: Unit.inch);

  group('a volume divided by a length (CA-1624)', () {
    test('row 648: in³ ÷ inches is in², and any other pair of units takes '
        'the unit of its system: 450in³ ÷ 9in = 50in²', () {
      for (final (volume, length, unit, squareInches) in [
        (const Volume(450 / 1728, unit: Unit.inch), inches(9), Unit.inch, 50),
        (const Volume(450 / 1728, unit: Unit.inch), feet(1), Unit.foot, 37.5),
        (const Volume(450 / 1728), inches(9), Unit.foot, 50),
      ]) {
        final area =
            (arithmetic.combine(volume, Operator.divide, length)
                        as ArithmeticValue)
                    .value
                as Area;
        expect(area.unit, unit);
        expect(area.squareFeet * 144, closeTo(squareInches, 1e-9));
      }
    });

    test('an answer above 19,999,999.99in² is in ft² and not Too large: '
        '9999999in³ ÷ 0.1in = 694,444.38ft², while 19999999in³ ÷ 1in stays '
        'in in² (UX Design Doc Section 5.3)', () {
      final tenthOfAnInch = Length.exact(
        const Rational(1, 10),
        unit: Unit.inch,
      );
      for (final (cubicInches, length, text) in [
        (9999999, tenthOfAnInch, '694,444.38ft²'),
        (-9999999, tenthOfAnInch, '-694,444.38ft²'),
        (19999999, inches(1), '19,999,999in²'),
      ]) {
        final area =
            (arithmetic.combine(
                          Volume(cubicInches / 1728, unit: Unit.inch),
                          Operator.divide,
                          length,
                        )
                        as ArithmeticValue)
                    .value
                as Area;
        expect(const QuantityFormatter().format(area), text);
        expect(area.firstMadeIn, area.unit);
      }
    });
  });
}
