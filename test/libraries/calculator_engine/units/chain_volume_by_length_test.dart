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
  });
}
