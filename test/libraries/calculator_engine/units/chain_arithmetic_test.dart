import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const arithmetic = ChainArithmetic();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

  Length feet(int feet) => Length(feet * Length.ticksPerFoot, unit: Unit.foot);
  Length inches(int inches) =>
      Length(inches * Length.ticksPerInch, unit: Unit.inch);
  Area squareFeet(double squareFeet, {Unit unit = Unit.foot}) =>
      Area(squareFeet * squareTicksPerSquareFoot, unit: unit);

  Quantity value(ArithmeticOutcome outcome) {
    if (outcome case ArithmeticValue(:final value)) return value;
    throw StateError('expected a value, got $outcome');
  }

  group('ChainArithmetic', () {
    group('×', () {
      test('length × length is an area: 3ft × 4ft = 12ft²', () {
        expect(
          arithmetic.combine(feet(3), Operator.multiply, feet(4)),
          ArithmeticValue(squareFeet(12)),
        );
      });

      test('scalar × length is a length in the trade compound: 78 × 56ft', () {
        expect(
          arithmetic.combine(const Scalar(78), Operator.multiply, feet(56)),
          ArithmeticValue(
            Length(4368 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
        );
        expect(
          arithmetic.combine(feet(56), Operator.multiply, const Scalar(78)),
          ArithmeticValue(
            Length(4368 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
        );
      });

      test('a bare number scales an area in either order: 3 × 12ft²', () {
        expect(
          arithmetic.combine(
            const Scalar(3),
            Operator.multiply,
            squareFeet(12),
          ),
          ArithmeticValue(squareFeet(36)),
        );
        expect(
          arithmetic.combine(
            squareFeet(12),
            Operator.multiply,
            const Scalar(3),
          ),
          ArithmeticValue(squareFeet(36)),
        );
      });

      test('acres and board feet do not vote on the system of an answer', () {
        final volume = arithmetic.combine(
          const Volume(1, unit: Unit.boardFoot),
          Operator.divide,
          const Length(2520, unit: Unit.metre),
        );
        expect((value(volume) as Area).unit, Unit.metre);
        final area = arithmetic.combine(
          const Area(1, unit: Unit.acre),
          Operator.multiply,
          const Length(2520, unit: Unit.metre),
        );
        expect((value(area) as Volume).unit, Unit.metre);
      });

      test('area × length is a volume in cubic feet: 60ft² × 4in = 20ft³', () {
        final volume = value(
          arithmetic.combine(squareFeet(60), Operator.multiply, inches(4)),
        );
        expect(volume, isA<Volume>());
        expect((volume as Volume).cubicFeet, closeTo(20, 1e-9));
        expect(volume.unit, Unit.foot);
        expect(
          value(
            arithmetic.combine(inches(4), Operator.multiply, squareFeet(60)),
          ),
          volume,
        );
      });

      group('decision tree rows 589 and 336: inch areas', () {
        Area squareInches(double squareInches) =>
            Area(squareInches * Area.squareTicksPerSquareInch, unit: Unit.inch);

        test('a typed in² area times a typed length in inches answers in '
            'in³, in either order: 50in² × 9in = 450in³ (row 589)', () {
          final volume = value(
            arithmetic.combine(
              squareInches(50),
              Operator.multiply,
              inches(9),
              bothTyped: true,
            ),
          );
          expect(volume, isA<Volume>());
          expect((volume as Volume).unit, Unit.inch);
          expect(volume.cubicFeet * 1728, closeTo(450, 1e-9));
          expect(
            value(
              arithmetic.combine(
                inches(9),
                Operator.multiply,
                squareInches(50),
                bothTyped: true,
              ),
            ),
            volume,
          );
        });

        test('an in² area or an inch length that was worked out, not typed, '
            'answers in ft³, in either order: 60in² × 9in = 0.31ft³', () {
          for (final (left, right) in [
            (squareInches(60), inches(9)),
            (inches(9), squareInches(60)),
          ]) {
            final volume = value(
              arithmetic.combine(left, Operator.multiply, right),
            );
            expect((volume as Volume).unit, Unit.foot, reason: '$left');
            expect(volume.cubicFeet * 1728, closeTo(540, 1e-9));
          }
        });

        test('feet do not change: 50ft² × 9ft = 450ft³, and a pair that '
            'mixes inches with feet answers in feet', () {
          final feetCubed = value(
            arithmetic.combine(squareFeet(50), Operator.multiply, feet(9)),
          );
          expect((feetCubed as Volume).unit, Unit.foot);
          expect(feetCubed.cubicFeet, closeTo(450, 1e-9));
          for (final (area, length) in [
            (squareInches(50), feet(9)),
            (squareFeet(50), inches(9)),
          ]) {
            final mixed = value(
              arithmetic.combine(
                area,
                Operator.multiply,
                length,
                bothTyped: true,
              ),
            );
            expect(
              (mixed as Volume).unit,
              Unit.foot,
              reason: '$area × $length',
            );
          }
        });

        test('an inch area scaled by a bare number answers in feet: '
            '2in² × 3 = 0.04ft² (row 336), 6in² ÷ 3 too, and every other '
            'area keeps its unit', () {
          final scaled = value(
            arithmetic.combine(
              squareInches(2),
              Operator.multiply,
              const Scalar(3),
            ),
          );
          expect(
            scaled,
            Area(6.0 * Area.squareTicksPerSquareInch, unit: Unit.foot),
          );
          expect(
            value(
              arithmetic.combine(
                const Scalar(3),
                Operator.multiply,
                squareInches(2),
              ),
            ),
            scaled,
          );
          expect(
            value(
              arithmetic.combine(
                squareInches(6),
                Operator.divide,
                const Scalar(3),
              ),
            ),
            Area(2.0 * Area.squareTicksPerSquareInch, unit: Unit.foot),
          );
          expect(
            value(
              arithmetic.combine(
                squareFeet(9, unit: Unit.yard),
                Operator.multiply,
                const Scalar(2),
              ),
            ),
            squareFeet(18, unit: Unit.yard),
          );
        });
      });

      test('a volume keeps its unit: 8bf × 20 = 160bf', () {
        final volume = value(
          arithmetic.combine(
            const Volume(8 / 12, unit: Unit.boardFoot),
            Operator.multiply,
            const Scalar(20),
          ),
        );
        expect((volume as Volume).unit, Unit.boardFoot);
        expect(volume.boardFeet, closeTo(160, 1e-9));
      });

      test(
        'scalar × scalar, weight × scalar, angle × scalar keep their kind',
        () {
          expect(
            arithmetic.combine(
              const Scalar(78),
              Operator.multiply,
              const Scalar(56),
            ),
            const ArithmeticValue(Scalar(4368)),
          );
          expect(
            arithmetic.combine(
              const Scalar(2),
              Operator.multiply,
              const Weight(7800, unit: Unit.pound),
            ),
            const ArithmeticValue(Weight(15600, unit: Unit.pound)),
          );
          expect(
            arithmetic.combine(
              const Angle(45),
              Operator.multiply,
              const Scalar(2),
            ),
            const ArithmeticValue(Angle(90)),
          );
        },
      );

      test('an all-metric answer keeps its metric unit: 2cm × 3cm', () {
        const centimetres = Length(50, unit: Unit.centimetre);
        const millimetres = Length(8, unit: Unit.millimetre);
        expect(
          arithmetic.combine(
            centimetres,
            Operator.multiply,
            const Length(76, unit: Unit.centimetre),
          ),
          const ArithmeticValue(Area(3800, unit: Unit.centimetre)),
        );
        expect(
          arithmetic.combine(millimetres, Operator.multiply, const Scalar(2)),
          const ArithmeticValue(Length(16, unit: Unit.millimetre)),
        );
        expect(
          arithmetic.combine(centimetres, Operator.multiply, millimetres),
          const ArithmeticValue(Area(400, unit: Unit.millimetre)),
        );
        expect(
          arithmetic.combine(millimetres, Operator.multiply, centimetres),
          const ArithmeticValue(Area(400, unit: Unit.millimetre)),
        );
      });

      test('metric lengths answer in metres', () {
        const metre = Length(2520, unit: Unit.metre);
        expect(
          (value(arithmetic.combine(metre, Operator.multiply, metre)) as Area)
              .unit,
          Unit.metre,
        );
        expect(
          (value(arithmetic.combine(metre, Operator.multiply, const Scalar(2)))
                  as Length)
              .unit,
          Unit.metre,
        );
        expect(
          (value(arithmetic.combine(metre, Operator.multiply, feet(1))) as Area)
              .unit,
          Unit.foot,
        );
      });

      test('one imperial length makes the answer imperial: 1mm × 1ft', () {
        const millimetre = Length(3, unit: Unit.millimetre);
        expect(
          (value(arithmetic.combine(millimetre, Operator.multiply, feet(1)))
                  as Area)
              .unit,
          Unit.foot,
        );
        expect(
          (value(arithmetic.combine(feet(1), Operator.add, millimetre))
                  as Length)
              .unit,
          Unit.footInch,
        );
      });

      test('pounds × feet, area × area and volume × length are refused', () {
        const error = ArithmeticFailed(CalculationError.dimensionError);
        expect(
          arithmetic.combine(
            const Weight(7800, unit: Unit.pound),
            Operator.multiply,
            feet(12),
          ),
          error,
        );
        expect(
          arithmetic.combine(squareFeet(1), Operator.multiply, squareFeet(1)),
          error,
        );
        expect(
          arithmetic.combine(const Volume(1), Operator.multiply, feet(1)),
          error,
        );
      });

      test('money follows the generic rows: scaled by a bare number, summed '
          'with money, divided by money into a ratio, and refused against a '
          'length (Section 9: a cost is a sum, not a size)', () {
        expect(
          arithmetic.combine(
            const Money(19680000),
            Operator.multiply,
            const Scalar(2),
          ),
          const ArithmeticValue(Money(39360000)),
        );
        expect(
          arithmetic.combine(
            const Scalar(0.5),
            Operator.multiply,
            const Money(100),
          ),
          const ArithmeticValue(Money(50)),
        );
        expect(
          arithmetic.combine(const Money(100), Operator.add, const Money(50)),
          const ArithmeticValue(Money(150)),
        );
        expect(
          arithmetic.combine(
            const Money(100),
            Operator.subtract,
            const Money(50),
          ),
          const ArithmeticValue(Money(50)),
        );
        expect(
          arithmetic.combine(
            const Money(100),
            Operator.divide,
            const Money(50),
          ),
          const ArithmeticValue(Scalar(2)),
        );
        expect(
          arithmetic.combine(
            const Money(100),
            Operator.divide,
            const Scalar(4),
          ),
          const ArithmeticValue(Money(25)),
        );
        expect(
          arithmetic.combine(const Money(100), Operator.multiply, feet(1)),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
        expect(
          arithmetic.combine(const Money(100), Operator.add, squareFeet(1)),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
      });

      test('money times money and money plus a bare number are dimension '
          'errors, and money divided by no money is a division by zero, as '
          'for any pair the table can divide', () {
        expect(
          arithmetic.combine(
            const Money(100),
            Operator.multiply,
            const Money(50),
          ),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
        expect(
          arithmetic.combine(const Money(100), Operator.add, const Scalar(5)),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
        expect(
          arithmetic.combine(
            const Scalar(5),
            Operator.subtract,
            const Money(100),
          ),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
        expect(
          arithmetic.combine(const Money(100), Operator.divide, const Money(0)),
          const ArithmeticFailed(CalculationError.divisionByZero),
        );
      });
    });

    group('÷', () {
      test('same ÷ same is a scalar: 36ft ÷ 12ft = 3, 500bf ÷ 8bf = 62.5', () {
        expect(
          arithmetic.combine(feet(36), Operator.divide, feet(12)),
          const ArithmeticValue(Scalar(3)),
        );
        expect(
          arithmetic.combine(
            const Volume(500 / 12, unit: Unit.boardFoot),
            Operator.divide,
            const Volume(8 / 12, unit: Unit.boardFoot),
          ),
          const ArithmeticValue(Scalar(62.5)),
        );
      });

      test('area ÷ length is a length: 12ft² ÷ 3ft = 4ft', () {
        expect(
          arithmetic.combine(squareFeet(12), Operator.divide, feet(3)),
          ArithmeticValue(Length(4 * Length.ticksPerFoot, unit: Unit.footInch)),
        );
      });

      test('an area ÷ length quotient is kept to 1/512 of a tick: '
          '1 tick² ÷ 512 ticks', () {
        final sliver =
            value(
                  arithmetic.combine(
                    const Area(1),
                    Operator.divide,
                    const Length(512, unit: Unit.inch),
                  ),
                )
                as Length;
        expect(sliver.inches, const Rational(1, 32768));
        expect(sliver.preciseTicks, 1 / 512);
      });

      test('volume ÷ area is a length and volume ÷ length an area', () {
        expect(
          arithmetic.combine(const Volume(20), Operator.divide, squareFeet(60)),
          ArithmeticValue(Length(4 * Length.ticksPerInch, unit: Unit.footInch)),
        );
        final area = value(
          arithmetic.combine(const Volume(20), Operator.divide, inches(4)),
        );
        expect((area as Area).squareFeet, closeTo(60, 1e-9));
        expect(area.unit, Unit.foot);
      });

      test('a quantity ÷ scalar keeps its kind: 78lbs ÷ 12 = 6.5lbs', () {
        expect(
          arithmetic.combine(
            const Weight(7800, unit: Unit.pound),
            Operator.divide,
            const Scalar(12),
          ),
          const ArithmeticValue(Weight(650, unit: Unit.pound)),
        );
        expect(
          arithmetic.combine(
            const Volume(500 / 12, unit: Unit.boardFoot),
            Operator.divide,
            const Scalar(4),
          ),
          const ArithmeticValue(Volume(125 / 12, unit: Unit.boardFoot)),
        );
        expect(
          arithmetic.combine(inches(10), Operator.divide, const Scalar(3)),
          const ArithmeticValue(
            Length.exact(Rational(10, 3), unit: Unit.footInch),
          ),
        );
      });

      test('scalar ÷ scalar keeps every digit: 1 ÷ 78', () {
        expect(
          arithmetic.combine(
            const Scalar(1),
            Operator.divide,
            const Scalar(78),
          ),
          const ArithmeticValue(Scalar(1 / 78)),
        );
      });

      test('÷ 0 is its own error for a pair the table can divide', () {
        const error = ArithmeticFailed(CalculationError.divisionByZero);
        expect(
          arithmetic.combine(const Scalar(5), Operator.divide, const Scalar(0)),
          error,
        );
        expect(
          arithmetic.combine(feet(12), Operator.divide, const Scalar(0)),
          error,
        );
        expect(arithmetic.combine(feet(12), Operator.divide, feet(0)), error);
        expect(
          arithmetic.combine(squareFeet(12), Operator.divide, feet(0)),
          error,
        );
      });

      test('the dimensions are checked before the zero: 12lbs ÷ 0ft', () {
        const error = ArithmeticFailed(CalculationError.dimensionError);
        expect(
          arithmetic.combine(
            const Weight(1200, unit: Unit.pound),
            Operator.divide,
            feet(0),
          ),
          error,
        );
        expect(
          arithmetic.combine(
            feet(12),
            Operator.divide,
            const Weight(0, unit: Unit.pound),
          ),
          error,
        );
        expect(
          arithmetic.combine(const Scalar(5), Operator.divide, feet(0)),
          error,
        );
      });

      test(
        'a length that overflows the tick range is refused, not clamped',
        () {
          const error = ArithmeticFailed(CalculationError.outOfRange);
          expect(
            arithmetic.combine(feet(1), Operator.multiply, const Scalar(1e20)),
            error,
          );
          expect(
            arithmetic.combine(feet(1), Operator.divide, const Scalar(1e-320)),
            error,
          );
          expect(
            arithmetic.combine(
              Length(ChainArithmetic.maxTicks, unit: Unit.foot),
              Operator.add,
              feet(1),
            ),
            error,
          );
          expect(
            arithmetic.combine(
              Length(ChainArithmetic.maxTicks, unit: Unit.foot),
              Operator.subtract,
              feet(1),
            ),
            isA<ArithmeticValue>(),
          );
        },
      );

      test('a number that overflows to infinity is refused too', () {
        expect(
          arithmetic.combine(
            const Scalar(1e308),
            Operator.multiply,
            const Scalar(10),
          ),
          const ArithmeticFailed(CalculationError.outOfRange),
        );
      });

      test('pounds ÷ feet is a dimension error', () {
        expect(
          arithmetic.combine(
            const Weight(7800, unit: Unit.pound),
            Operator.divide,
            feet(12),
          ),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
      });
    });

    group('+ and −', () {
      test('same dimension adds: 2 + 3, 3ft + 2ft, 2ft − 5ft', () {
        expect(
          arithmetic.combine(const Scalar(2), Operator.add, const Scalar(3)),
          const ArithmeticValue(Scalar(5)),
        );
        expect(
          arithmetic.combine(feet(3), Operator.add, feet(2)),
          ArithmeticValue(Length(5 * Length.ticksPerFoot, unit: Unit.footInch)),
        );
        expect(
          arithmetic.combine(feet(2), Operator.subtract, feet(5)),
          ArithmeticValue(
            Length(-3 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
        );
      });

      test('the first operand\'s unit wins in a sum: 500bf + 1yd³ = 824bf', () {
        final sum = value(
          arithmetic.combine(
            const Volume(500 / 12, unit: Unit.boardFoot),
            Operator.add,
            const Volume(27, unit: Unit.yard),
          ),
        );
        expect((sum as Volume).unit, Unit.boardFoot);
        expect(sum.boardFeet, closeTo(824, 1e-9));
      });

      test('areas, weights and angles add in their own units', () {
        expect(
          arithmetic.combine(
            squareFeet(1, unit: Unit.yard),
            Operator.add,
            squareFeet(2),
          ),
          ArithmeticValue(squareFeet(3, unit: Unit.yard)),
        );
        expect(
          arithmetic.combine(
            const Weight(100, unit: Unit.kilogram),
            Operator.subtract,
            const Weight(40, unit: Unit.metricTon),
          ),
          const ArithmeticValue(Weight(60, unit: Unit.kilogram)),
        );
        expect(
          arithmetic.combine(const Angle(30), Operator.add, const Angle(15)),
          const ArithmeticValue(Angle(45)),
        );
      });

      test('a bare number joined to an angle can only be degrees', () {
        expect(
          arithmetic.combine(const Angle(30), Operator.add, const Scalar(6)),
          const ArithmeticValue(Angle(36)),
        );
        expect(
          arithmetic.combine(
            const Scalar(6),
            Operator.subtract,
            const Angle(30),
          ),
          const ArithmeticValue(Angle(-24)),
        );
      });

      test('Section 6: a sum or difference of D:M:S angles keeps the D:M:S '
          'form; one spelled in degrees, a bare number or × makes degrees', () {
        const dms = AngleSpelling.degreesMinutesSeconds;
        const thirty = Angle(30, spelling: dms);
        const fifteen = Angle(15, spelling: dms);
        expect(
          arithmetic.combine(thirty, Operator.add, fifteen),
          const ArithmeticValue(Angle(45, spelling: dms)),
        );
        expect(
          arithmetic.combine(thirty, Operator.subtract, fifteen),
          const ArithmeticValue(Angle(15, spelling: dms)),
        );
        expect(
          arithmetic.combine(thirty, Operator.add, const Angle(15)),
          const ArithmeticValue(Angle(45)),
        );
        expect(
          arithmetic.combine(const Angle(30), Operator.add, fifteen),
          const ArithmeticValue(Angle(45)),
        );
        expect(
          arithmetic.combine(thirty, Operator.add, const Scalar(6)),
          const ArithmeticValue(Angle(36)),
        );
        expect(
          arithmetic.combine(thirty, Operator.multiply, const Scalar(2)),
          const ArithmeticValue(Angle(60)),
        );
      });

      test('a number + feet and an area + a length are refused', () {
        const error = ArithmeticFailed(CalculationError.dimensionError);
        expect(
          arithmetic.combine(const Scalar(78), Operator.add, feet(12)),
          error,
        );
        expect(
          arithmetic.combine(squareFeet(12), Operator.add, feet(2)),
          error,
        );
        expect(
          arithmetic.combine(
            feet(12),
            Operator.subtract,
            const Weight(1, unit: Unit.pound),
          ),
          error,
        );
      });

      test('millimetres add in millimetres: 1mm + 1mm = 2mm', () {
        const millimetre = Length(3, unit: Unit.millimetre);
        expect(
          arithmetic.combine(millimetre, Operator.add, millimetre),
          const ArithmeticValue(Length(6, unit: Unit.millimetre)),
        );
      });

      test('metric lengths add in metres', () {
        const metre = Length(2520, unit: Unit.metre);
        expect(
          arithmetic.combine(metre, Operator.add, metre),
          const ArithmeticValue(Length(5040, unit: Unit.metre)),
        );
      });

      test('a metric sum answers in the smallest unit typed: 1m + 1mm', () {
        const metre = Length(2520, unit: Unit.metre);
        const millimetre = Length(3, unit: Unit.millimetre);
        expect(
          arithmetic.combine(metre, Operator.add, millimetre),
          const ArithmeticValue(Length(2523, unit: Unit.millimetre)),
        );
        expect(
          arithmetic.combine(millimetre, Operator.add, metre),
          const ArithmeticValue(Length(2523, unit: Unit.millimetre)),
        );
      });

      test('1m + 50cm answers in centimetres, in either order', () {
        const metre = Length(2520, unit: Unit.metre);
        const centimetres = Length(1260, unit: Unit.centimetre);
        expect(
          arithmetic.combine(metre, Operator.add, centimetres),
          const ArithmeticValue(Length(3780, unit: Unit.centimetre)),
        );
        expect(
          arithmetic.combine(centimetres, Operator.subtract, metre),
          const ArithmeticValue(Length(-1260, unit: Unit.centimetre)),
        );
      });
    });

    test('a length scaled by a typed number stays exact', () {
      expect(
        arithmetic.combine(
          const Length(1, unit: Unit.inch),
          Operator.multiply,
          const Scalar(0.5),
        ),
        const ArithmeticValue(
          Length.exact(Rational(1, 128), unit: Unit.footInch),
        ),
      );
      expect(
        arithmetic.combine(
          const Length(-1, unit: Unit.inch),
          Operator.multiply,
          const Scalar(0.5),
        ),
        const ArithmeticValue(
          Length.exact(Rational(-1, 128), unit: Unit.footInch),
        ),
      );
    });

    test(
      'a length made from an area keeps its half tick, rounded once at display',
      () {
        const threeSquareTicks = Area(3);
        const twoTicks = Length(2, unit: Unit.inch);
        expect(
          arithmetic.combine(threeSquareTicks, Operator.divide, twoTicks),
          const ArithmeticValue(
            Length.exact(Rational(3, 128), unit: Unit.footInch),
          ),
        );
        expect(
          arithmetic.combine(const Area(-3), Operator.divide, twoTicks),
          const ArithmeticValue(
            Length.exact(Rational(-3, 128), unit: Unit.footInch),
          ),
        );
      },
    );

    test('a factor too long to keep exactly rounds its length half up', () {
      final tooLong = double.parse('0.30000000000000004');
      expect(
        arithmetic.combine(
          const Length(5, unit: Unit.inch),
          Operator.multiply,
          Scalar(tooLong),
        ),
        const ArithmeticValue(Length(2, unit: Unit.footInch)),
      );
    });

    test('area ÷ length and volume ÷ length divide by the exact length', () {
      const formatter = QuantityFormatter();
      String text(ArithmeticOutcome outcome) =>
          formatter.format(value(outcome));
      final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
      Length centimetres(int count) => Length.exact(
        Unit.centimetre.inchesPer * Rational(count),
        unit: Unit.centimetre,
      );
      final squareMetre = value(
        arithmetic.combine(metre, Operator.multiply, metre),
      );
      expect(
        text(arithmetic.combine(squareMetre, Operator.divide, centimetres(3))),
        '3,333.33cm',
      );
      final sixSquareCentimetres = value(
        arithmetic.combine(centimetres(2), Operator.multiply, centimetres(3)),
      );
      expect(
        text(
          arithmetic.combine(
            sixSquareCentimetres,
            Operator.divide,
            centimetres(2),
          ),
        ),
        '3cm',
      );
      final cubicMetre = value(
        arithmetic.combine(squareMetre, Operator.multiply, metre),
      );
      expect(
        text(arithmetic.combine(cubicMetre, Operator.divide, centimetres(3))),
        '333,333.33cm²',
      );
      expect(
        text(arithmetic.combine(cubicMetre, Operator.divide, squareMetre)),
        '1m',
      );
    });

    test('two lengths multiply as doubles, so a huge area does not wrap', () {
      const formatter = QuantityFormatter();
      String area(Length side) => formatter.format(
        (arithmetic.combine(side, Operator.multiply, side) as ArithmeticValue)
            .value,
      );
      const twoToThe32Inches = Length.exact(Rational(1 << 32), unit: Unit.inch);
      expect(area(twoToThe32Inches), '128,102,389,400,760,770ft²');
      const squareRootOfMaxInt = Length.exact(
        Rational(3037000500),
        unit: Unit.inch,
      );
      expect(area(squareRootOfMaxInt), '64,051,194,701,390,620ft²');
    });

    test('CA-1190: typed lengths stay exact through the arithmetic', () {
      const formatter = QuantityFormatter();
      String text(ArithmeticOutcome outcome) => switch (outcome) {
        ArithmeticValue(:final value) => formatter.format(value),
        ArithmeticFailed(:final error) => error.name,
      };
      const twoCentimetres = Length.exact(
        Rational(100, 127),
        unit: Unit.centimetre,
      );
      const threeCentimetres = Length.exact(
        Rational(150, 127),
        unit: Unit.centimetre,
      );
      expect(
        text(
          arithmetic.combine(
            twoCentimetres,
            Operator.multiply,
            threeCentimetres,
          ),
        ),
        '6cm²',
      );
      const millimetre = Length.exact(Rational(5, 127), unit: Unit.millimetre);
      final thousandMillimetres = arithmetic.combine(
        millimetre,
        Operator.multiply,
        const Scalar(1000),
      );
      expect(
        thousandMillimetres,
        const ArithmeticValue(
          Length.exact(Rational(5000, 127), unit: Unit.millimetre),
        ),
      );
      expect(text(thousandMillimetres), '1,000mm');
      const tenthOfAFoot = Length.exact(Rational(6, 5), unit: Unit.foot);
      Quantity sum = tenthOfAFoot;
      for (var i = 1; i < 1000; i++) {
        sum =
            (arithmetic.combine(sum, Operator.add, tenthOfAFoot)
                    as ArithmeticValue)
                .value;
      }
      expect(sum, const Length.exact(Rational(1200), unit: Unit.footInch));
      expect(formatter.format(sum), '100ft 0in');
    });

    group('a mixed sum follows the System of units setting (CA-1233)', () {
      const formatter = QuantityFormatter();
      const metric = ChainArithmetic(system: MeasurementSystem.metric);
      const metre = Length(2520, unit: Unit.metre);
      final squareMetre = Area(
        Unit.metre.ticksPerUnit * Unit.metre.ticksPerUnit,
        unit: Unit.metre,
      );
      String text(ArithmeticOutcome outcome) =>
          formatter.format((outcome as ArithmeticValue).value);

      test('12ft + 1m reads 15ft 3-3/8in or 4.66m, in either order', () {
        for (final (left, right) in [(feet(12), metre), (metre, feet(12))]) {
          expect(
            text(arithmetic.combine(left, Operator.add, right)),
            '15ft 3-3/8in',
          );
          expect(text(metric.combine(left, Operator.add, right)), '4.66m');
        }
      });

      test('12ft² + 1m² reads 22.76ft² or 2.11m², in either order', () {
        final twelve = squareFeet(12);
        for (final (left, right) in [
          (twelve, squareMetre),
          (squareMetre, twelve),
        ]) {
          expect(
            text(arithmetic.combine(left, Operator.add, right)),
            '22.76ft²',
          );
          expect(text(metric.combine(left, Operator.add, right)), '2.11m²');
        }
      });

      test('1kg + 1lbs reads 3.2lbs or 1.45kg, in either order, and so '
          'does a difference', () {
        const kilogram = Weight(220.46226218487757, unit: Unit.kilogram);
        const pound = Weight(100, unit: Unit.pound);
        for (final (left, right) in [(kilogram, pound), (pound, kilogram)]) {
          expect(text(arithmetic.combine(left, Operator.add, right)), '3.2lbs');
          expect(text(metric.combine(left, Operator.add, right)), '1.45kg');
        }
        expect(
          text(arithmetic.combine(kilogram, Operator.subtract, pound)),
          '1.2lbs',
        );
        expect(
          text(metric.combine(pound, Operator.subtract, kilogram)),
          '-0.55kg',
        );
      });

      test('a weight sum in one system keeps its first unit under either '
          'setting: lbs + ton and m tons + kg', () {
        const pound = Weight(100, unit: Unit.pound);
        const ton = Weight(200000, unit: Unit.ton);
        const metricTon = Weight(220462.26218487757, unit: Unit.metricTon);
        const kilogram = Weight(220.46226218487757, unit: Unit.kilogram);
        for (final setting in [arithmetic, metric]) {
          expect(
            (value(setting.combine(pound, Operator.add, ton)) as Weight).unit,
            Unit.pound,
          );
          expect(
            (value(setting.combine(metricTon, Operator.add, kilogram))
                    as Weight)
                .unit,
            Unit.metricTon,
          );
        }
      });

      group(
        'a mixed product or quotient follows the setting too (CA-1516)',
        () {
          final twoMetres = Length.exact(
            Unit.metre.inchesPer * Rational(2),
            unit: Unit.metre,
          );
          final cubicMetre = Volume(
            Unit.metre.ticksPerUnit *
                Unit.metre.ticksPerUnit *
                Unit.metre.ticksPerUnit /
                (Length.ticksPerFoot *
                    Length.ticksPerFoot *
                    Length.ticksPerFoot),
            unit: Unit.metre,
          );
          final litres550 = Volume(
            cubicMetre.cubicFeet * 0.55,
            unit: Unit.metre,
          );

          test('0.55m³ ÷ 22ft reads 0.88ft² or 0.08m²', () {
            expect(
              text(arithmetic.combine(litres550, Operator.divide, feet(22))),
              '0.88ft²',
            );
            expect(
              text(metric.combine(litres550, Operator.divide, feet(22))),
              '0.08m²',
            );
          });

          test('2m × 3ft and 3ft × 2m read 19.69ft² or 1.83m²', () {
            for (final (left, right) in [
              (twoMetres, feet(3)),
              (feet(3), twoMetres),
            ]) {
              expect(
                text(arithmetic.combine(left, Operator.multiply, right)),
                '19.69ft²',
              );
              expect(
                text(metric.combine(left, Operator.multiply, right)),
                '1.83m²',
              );
            }
          });

          test('an area times a length, in either order', () {
            final exactMetre = Length.exact(
              Unit.metre.inchesPer,
              unit: Unit.metre,
            );
            for (final (left, right) in [
              (squareFeet(12), exactMetre),
              (exactMetre, squareFeet(12)),
            ]) {
              expect(
                text(arithmetic.combine(left, Operator.multiply, right)),
                '39.37ft³',
              );
              expect(
                text(metric.combine(left, Operator.multiply, right)),
                '1.11m³',
              );
            }
          });

          test('an area or a volume divided by a length or an area', () {
            expect(
              text(arithmetic.combine(squareFeet(12), Operator.divide, metre)),
              '3ft 7-7/8in',
            );
            expect(
              text(metric.combine(squareFeet(12), Operator.divide, metre)),
              '1.11m',
            );
            final twelveCubicFeet = Volume(12, unit: Unit.foot);
            expect(
              text(
                arithmetic.combine(
                  twelveCubicFeet,
                  Operator.divide,
                  squareMetre,
                ),
              ),
              '1ft 1-3/8in',
            );
            expect(
              text(
                metric.combine(twelveCubicFeet, Operator.divide, squareMetre),
              ),
              '0.34m',
            );
            expect(
              text(arithmetic.combine(cubicMetre, Operator.divide, feet(12))),
              '2.94ft²',
            );
            expect(
              text(metric.combine(cubicMetre, Operator.divide, feet(12))),
              '0.27m²',
            );
          });

          test('one system alone keeps its own vote under either setting', () {
            expect(
              text(metric.combine(feet(12), Operator.multiply, feet(2))),
              '24ft²',
            );
            expect(
              text(metric.combine(squareFeet(12), Operator.divide, feet(2))),
              '6ft 0in',
            );
            expect(
              text(
                arithmetic.combine(
                  const Length.exact(Rational(10000, 127), unit: Unit.metre),
                  Operator.multiply,
                  const Length.exact(
                    Rational(2500, 127),
                    unit: Unit.centimetre,
                  ),
                ),
              ),
              '10,000cm²',
            );
          });

          test('a zero operand reads 0 in the setting\'s unit: 0m × 3ft and '
              '0ft² ÷ 1m', () {
            const zeroMetres = Length(0, unit: Unit.metre);
            expect(
              text(arithmetic.combine(zeroMetres, Operator.multiply, feet(3))),
              '0ft²',
            );
            expect(
              text(metric.combine(zeroMetres, Operator.multiply, feet(3))),
              '0m²',
            );
            expect(
              text(arithmetic.combine(squareFeet(0), Operator.divide, metre)),
              '0ft 0in',
            );
            expect(
              text(metric.combine(squareFeet(0), Operator.divide, metre)),
              '0m',
            );
          });

          test('a mixed quotient by zero is ÷ 0 under either setting: '
              '12ft² ÷ 0m and 1m³ ÷ 0ft', () {
            const error = ArithmeticFailed(CalculationError.divisionByZero);
            const zeroMetres = Length(0, unit: Unit.metre);
            for (final table in [arithmetic, metric]) {
              expect(
                table.combine(squareFeet(12), Operator.divide, zeroMetres),
                error,
              );
              expect(
                table.combine(cubicMetre, Operator.divide, feet(0)),
                error,
              );
            }
          });

          test('a negative mixed operand carries its sign in the setting\'s '
              'unit: −2m × 3ft and 12ft² ÷ −1m', () {
            const minusTwoMetres = Length(-5040, unit: Unit.metre);
            const minusMetre = Length(-2520, unit: Unit.metre);
            expect(
              text(
                arithmetic.combine(minusTwoMetres, Operator.multiply, feet(3)),
              ),
              '-19.69ft²',
            );
            expect(
              text(metric.combine(minusTwoMetres, Operator.multiply, feet(3))),
              '-1.83m²',
            );
            expect(
              text(
                arithmetic.combine(squareFeet(12), Operator.divide, minusMetre),
              ),
              '-3ft 7-7/8in',
            );
            expect(
              text(metric.combine(squareFeet(12), Operator.divide, minusMetre)),
              '-1.11m',
            );
          });

          test('the metric side typed in millimetres or centimetres still '
              'answers in the setting\'s unit: 500mm × 3ft reads 0.46m², not '
              'mm², and 1cm × 1ft reads 0.03ft²', () {
            const fiveHundredMillimetres = Length.exact(
              Rational(2500, 127),
              unit: Unit.millimetre,
            );
            const centimetre = Length.exact(
              Rational(50, 127),
              unit: Unit.centimetre,
            );
            final squareMetres = value(
              metric.combine(
                fiveHundredMillimetres,
                Operator.multiply,
                feet(3),
              ),
            );
            expect((squareMetres as Area).unit, Unit.metre);
            expect(formatter.format(squareMetres), '0.46m²');
            final squareFeetAnswer = value(
              arithmetic.combine(centimetre, Operator.multiply, feet(1)),
            );
            expect((squareFeetAnswer as Area).unit, Unit.foot);
            expect(formatter.format(squareFeetAnswer), '0.03ft²');
          });

          test('a metric area divided by an imperial length: 1m² ÷ 1ft '
              'reads 10ft 9-3/16in or 3.28m', () {
            expect(
              text(arithmetic.combine(squareMetre, Operator.divide, feet(1))),
              '10ft 9-3/16in',
            );
            expect(
              text(metric.combine(squareMetre, Operator.divide, feet(1))),
              '3.28m',
            );
          });

          test('an imperial volume divided by a metric length: 12ft³ ÷ 1m '
              'reads 3.66ft² or 0.34m²', () {
            final twelveCubicFeet = Volume(12, unit: Unit.foot);
            expect(
              text(arithmetic.combine(twelveCubicFeet, Operator.divide, metre)),
              '3.66ft²',
            );
            expect(
              text(metric.combine(twelveCubicFeet, Operator.divide, metre)),
              '0.34m²',
            );
          });

          test('an all-imperial volume under Metric stays in cubic feet: '
              '12ft² × 2ft', () {
            expect(
              text(metric.combine(squareFeet(12), Operator.multiply, feet(2))),
              '24ft³',
            );
          });

          test('a mixed quotient whose length outgrows the tick range is '
              'refused under either setting: 1e18ft² ÷ 1m', () {
            const error = ArithmeticFailed(CalculationError.outOfRange);
            for (final table in [arithmetic, metric]) {
              expect(
                table.combine(squareFeet(1e18), Operator.divide, metre),
                error,
              );
            }
          });
        },
      );

      test('a volume sum keeps its first operand\'s unit: 1yd³ + 1m³', () {
        final cubicYard = Volume(27, unit: Unit.yard);
        final cubicMetre = Volume(
          Unit.metre.ticksPerUnit *
              Unit.metre.ticksPerUnit *
              Unit.metre.ticksPerUnit /
              (Length.ticksPerFoot * Length.ticksPerFoot * Length.ticksPerFoot),
          unit: Unit.metre,
        );
        for (final table in [arithmetic, metric]) {
          expect(
            text(table.combine(cubicYard, Operator.add, cubicMetre)),
            '2.31yd³',
          );
          expect(
            value(table.combine(cubicMetre, Operator.add, cubicYard)),
            isA<Volume>().having((volume) => volume.unit, 'unit', Unit.metre),
          );
        }
      });

      test('an acre has no system and keeps its unit beside a metric area', () {
        expect(
          value(
            metric.combine(
              squareFeet(43560, unit: Unit.acre),
              Operator.add,
              squareMetre,
            ),
          ),
          isA<Area>().having((area) => area.unit, 'unit', Unit.acre),
        );
      });

      test('one system alone keeps its own rule under either setting', () {
        expect(
          text(metric.combine(feet(12), Operator.add, inches(3))),
          '12ft 3in',
        );
        expect(
          text(
            arithmetic.combine(
              metre,
              Operator.add,
              const Length(1260, unit: Unit.centimetre),
            ),
          ),
          '150.02cm',
        );
        expect(
          text(
            metric.combine(
              squareFeet(1, unit: Unit.yard),
              Operator.add,
              squareFeet(2),
            ),
          ),
          '0.33yd²',
        );
      });

      test('12lbs ÷ 0ft is a dimension error, 5 ÷ 0 its own', () {
        expect(
          arithmetic.combine(
            const Weight(1200),
            Operator.divide,
            const Length(0, unit: Unit.foot),
          ),
          const ArithmeticFailed(CalculationError.dimensionError),
        );
        expect(
          arithmetic.combine(const Scalar(5), Operator.divide, const Scalar(0)),
          const ArithmeticFailed(CalculationError.divisionByZero),
        );
      });
    });

    group('CA-1444: a chain of yards alone answers in yards (product manager '
        'decision of 6 November 2026)', () {
      const formatter = QuantityFormatter();
      Length yards(int yards) =>
          Length(yards * 3 * Length.ticksPerFoot, unit: Unit.yard);
      String text(ArithmeticOutcome outcome) =>
          formatter.format((outcome as ArithmeticValue).value);

      test('3yd + 2yd = 5yd and 3yd − 2yd = 1yd', () {
        expect(
          text(arithmetic.combine(yards(3), Operator.add, yards(2))),
          '5yd',
        );
        expect(
          text(arithmetic.combine(yards(3), Operator.subtract, yards(2))),
          '1yd',
        );
      });

      test('3yd × 2 = 6yd in either order, and 3yd ÷ 2 = 1.5yd', () {
        expect(
          text(
            arithmetic.combine(yards(3), Operator.multiply, const Scalar(2)),
          ),
          '6yd',
        );
        expect(
          text(
            arithmetic.combine(const Scalar(2), Operator.multiply, yards(3)),
          ),
          '6yd',
        );
        expect(
          text(arithmetic.combine(yards(3), Operator.divide, const Scalar(2))),
          '1.5yd',
        );
      });

      test('a factor with no finite spelling still answers in yards', () {
        expect(
          value(
            arithmetic.combine(
              yards(3),
              Operator.multiply,
              const Scalar(1 / 3),
            ),
          ),
          isA<Length>().having((length) => length.unit, 'unit', Unit.yard),
        );
      });

      test('one foot or inch among the yards makes the trade compound, in '
          'either order', () {
        expect(
          text(arithmetic.combine(yards(3), Operator.add, feet(2))),
          '11ft 0in',
        );
        expect(
          text(arithmetic.combine(feet(2), Operator.add, yards(3))),
          '11ft 0in',
        );
        expect(
          text(arithmetic.combine(yards(3), Operator.subtract, inches(1))),
          '8ft 11in',
        );
      });

      test('3yd × 2yd = 6yd² in either order, and the same length twice, '
          '3yd × 3yd, is 9yd² (Q54)', () {
        expect(
          text(arithmetic.combine(yards(3), Operator.multiply, yards(2))),
          '6yd²',
        );
        expect(
          text(arithmetic.combine(yards(2), Operator.multiply, yards(3))),
          '6yd²',
        );
        expect(
          text(arithmetic.combine(yards(3), Operator.multiply, yards(3))),
          '9yd²',
        );
      });

      test('an area of yards times a yard is a volume in yd³, in either '
          'order, and a volume of yards over a yard is an area in yd²', () {
        final sixSquareYards = squareFeet(54, unit: Unit.yard);
        const sixCubicYards = Volume(162, unit: Unit.yard);
        expect(
          text(arithmetic.combine(sixSquareYards, Operator.multiply, yards(1))),
          '6yd³',
        );
        expect(
          text(arithmetic.combine(yards(1), Operator.multiply, sixSquareYards)),
          '6yd³',
        );
        expect(
          text(arithmetic.combine(sixCubicYards, Operator.divide, yards(2))),
          '3yd²',
        );
        expect(
          text(
            arithmetic.combine(sixCubicYards, Operator.divide, sixSquareYards),
          ),
          '1yd',
        );
        expect(
          text(arithmetic.combine(sixSquareYards, Operator.divide, yards(2))),
          '3yd',
        );
      });

      test('one foot or inch beside the yards makes the area or volume '
          'answer in feet, in either order', () {
        expect(
          text(arithmetic.combine(yards(3), Operator.multiply, feet(2))),
          '18ft²',
        );
        expect(
          text(arithmetic.combine(feet(2), Operator.multiply, yards(3))),
          '18ft²',
        );
        expect(
          text(
            arithmetic.combine(
              squareFeet(54, unit: Unit.yard),
              Operator.multiply,
              inches(4),
            ),
          ),
          '18ft³',
        );
        expect(
          text(
            arithmetic.combine(
              const Volume(162, unit: Unit.yard),
              Operator.divide,
              feet(2),
            ),
          ),
          '81ft²',
        );
        expect(
          text(arithmetic.combine(squareFeet(54), Operator.divide, yards(2))),
          '9ft 0in',
        );
      });

      test('a metre beside the yards follows the System of units setting, '
          'as any mix of the systems does', () {
        const metric = ChainArithmetic(system: MeasurementSystem.metric);
        final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
        expect(
          value(arithmetic.combine(yards(2), Operator.multiply, metre)),
          isA<Area>().having((area) => area.unit, 'unit', Unit.foot),
        );
        expect(
          value(metric.combine(yards(2), Operator.multiply, metre)),
          isA<Area>().having((area) => area.unit, 'unit', Unit.metre),
        );
      });

      test('an acre or board feet do not vote, so beside a yard the answer '
          'is in yards, as beside a metre it is metric', () {
        expect(
          value(
            arithmetic.combine(
              squareFeet(43560, unit: Unit.acre),
              Operator.multiply,
              yards(1),
            ),
          ),
          isA<Volume>().having((volume) => volume.unit, 'unit', Unit.yard),
        );
        expect(
          value(
            arithmetic.combine(
              const Volume(27, unit: Unit.boardFoot),
              Operator.divide,
              yards(1),
            ),
          ),
          isA<Area>().having((area) => area.unit, 'unit', Unit.yard),
        );
      });

      test('board feet over an acre has no length to vote, so it answers '
          'in the trade compound, never in yards', () {
        expect(
          text(
            arithmetic.combine(
              const Volume(43560 / 12, unit: Unit.boardFoot),
              Operator.divide,
              squareFeet(43560, unit: Unit.acre),
            ),
          ),
          '0ft 1in',
        );
      });

      test('a zero or negative side keeps the yards: 0yd × 2yd = 0yd², and '
          '-2yd × 2yd = -4yd²', () {
        expect(
          text(arithmetic.combine(yards(0), Operator.multiply, yards(2))),
          '0yd²',
        );
        expect(
          text(arithmetic.combine(yards(-2), Operator.multiply, yards(2))),
          '-4yd²',
        );
      });

      test('a yard answer carries its thousands separator and stays under '
          'the Metric setting', () {
        const metric = ChainArithmetic(system: MeasurementSystem.metric);
        expect(
          text(
            arithmetic.combine(
              yards(19999999),
              Operator.multiply,
              const Scalar(1),
            ),
          ),
          '19,999,999yd',
        );
        expect(text(metric.combine(yards(3), Operator.add, yards(2))), '5yd');
        expect(
          text(metric.combine(yards(3), Operator.multiply, yards(2))),
          '6yd²',
        );
      });
    });

    test('is equal to another table with the same setting', () {
      expect(ChainArithmetic(), arithmetic);
      expect(
        const ChainArithmetic(system: MeasurementSystem.metric),
        isNot(arithmetic),
      );
    });

    test('outcomes compare by what they carry', () {
      final degrees = double.parse('90');
      expect(ArithmeticValue(Angle(degrees)), const ArithmeticValue(Angle(90)));
      final error = CalculationError.values[int.parse('1')];
      expect(
        ArithmeticFailed(error),
        const ArithmeticFailed(CalculationError.divisionByZero),
      );
    });
  });
}
