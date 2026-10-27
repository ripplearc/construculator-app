import 'dart:math' as math;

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

  double toDouble(Rational exact) => exact.toDouble();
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

      test('B9: a ratio of two lengths is exact, 36ft ÷ 12ft carries 3 and '
          '10ft ÷ 3ft carries 10/3 that scales 3ft back to exactly 10ft, and '
          'a ratio that outgrows a Rational falls back to a double', () {
        final three =
            value(arithmetic.combine(feet(36), Operator.divide, feet(12)))
                as Scalar;
        expect(three.exact, isA<Rational>().having(toDouble, 'value', 3));
        final tenThirds =
            value(arithmetic.combine(feet(10), Operator.divide, feet(3)))
                as Scalar;
        expect(
          tenThirds.exact,
          isA<Rational>().having(toDouble, 'value', 10 / 3),
        );
        final scaled =
            value(arithmetic.combine(feet(3), Operator.multiply, tenThirds))
                as Length;
        expect(scaled.inches.toDouble(), 120);
        final huge = Length.exact(const Rational(1 << 52), unit: Unit.inch);
        final third = Length.exact(const Rational(1, 3), unit: Unit.inch);
        final fallback =
            value(arithmetic.combine(huge, Operator.divide, third)) as Scalar;
        expect(fallback.exact, isNull);
        expect(fallback.value, greaterThan(0));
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
            const Weight(40, unit: Unit.pound),
          ),
          const ArithmeticValue(Weight(60, unit: Unit.kilogram)),
        );
        expect(
          arithmetic.combine(const Angle(30), Operator.add, const Angle(15)),
          const ArithmeticValue(Angle(45)),
        );
      });

      test('a difference that is zero within the float noise of its operands '
          'is zero, and a real small difference is kept', () {
        const noise = 1e-9;
        expect(
          arithmetic.combine(
            const Area(1e6 + noise),
            Operator.subtract,
            const Area(1e6),
          ),
          const ArithmeticValue(Area(0)),
        );
        expect(
          arithmetic.combine(
            const Volume(1e6),
            Operator.add,
            const Volume(-1e6 - noise),
          ),
          const ArithmeticValue(Volume(0)),
        );
        expect(
          arithmetic.combine(
            const Weight(1e6 + noise),
            Operator.subtract,
            const Weight(1e6),
          ),
          const ArithmeticValue(Weight(0)),
        );
        final sum = arithmetic.combine(
          const Scalar(0.1),
          Operator.add,
          const Scalar(0.2),
        );
        expect(
          arithmetic.combine(
            (sum as ArithmeticValue).value,
            Operator.subtract,
            const Scalar(0.3),
          ),
          const ArithmeticValue(Scalar(0)),
        );
        const kept = 0.0009765625;
        expect(
          arithmetic.combine(
            const Area(1048576 + kept),
            Operator.subtract,
            const Area(1048576),
          ),
          const ArithmeticValue(Area(kept)),
          reason: 'one part in a billion is a real difference',
        );
        expect(
          value(
            arithmetic.combine(
              const Scalar(9999999),
              Operator.subtract,
              const Scalar(9999998.99999),
            ),
          ),
          isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-5, 1e-9)),
          reason: 'one part in 2 × 10¹³ is a typed difference, kept',
        );
        expect(
          value(
            arithmetic.combine(
              const Scalar(9999999),
              Operator.subtract,
              const Scalar(9999998.9999999),
            ),
          ),
          isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-7, 1e-9)),
          reason: 'one part in 2 × 10¹⁵, the fourteenth digit, is kept too',
        );
        expect(
          value(
            arithmetic.combine(
              const Scalar(1.00000000000001),
              Operator.subtract,
              const Scalar(1),
            ),
          ),
          isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-14, 1e-16)),
        );
        expect(
          value(
            arithmetic.combine(
              const Area(1e6 + 1e-7),
              Operator.subtract,
              const Area(1e6),
            ),
          ),
          isA<Area>().having((a) => a.squareTicks, 'squareTicks', isNot(0)),
          reason: 'one part in 10¹³ is above the band',
        );
        expect(
          arithmetic.combine(const Area(0), Operator.subtract, const Area(0)),
          const ArithmeticValue(Area(0)),
        );
      });

      test('B14: the band is measured against the largest value of the same '
          'kind the chain reached before the step too, so the residue of an '
          'earlier step is zero and a real small difference is kept', () {
        const residue = 1e-9;
        expect(
          arithmetic.combine(
            const Area(0.1 + residue),
            Operator.subtract,
            const Area(0.1),
            earlier: const [Area(1e6), Area(0.1 + residue)],
          ),
          const ArithmeticValue(Area(0)),
        );
        expect(
          arithmetic.combine(
            const Volume(0.1 + residue),
            Operator.subtract,
            const Volume(0.1),
            earlier: const [Volume(-1e6)],
          ),
          const ArithmeticValue(Volume(0)),
          reason: 'the size of a negative value counts',
        );
        expect(
          arithmetic.combine(
            const Weight(0.1 + residue),
            Operator.subtract,
            const Weight(0.1),
            earlier: const [Weight(1e6)],
          ),
          const ArithmeticValue(Weight(0)),
        );
        expect(
          value(
            arithmetic.combine(
              const Weight(0.1 + residue),
              Operator.subtract,
              const Weight(0.1),
              earlier: const [Area(1e6), Volume(1e6)],
            ),
          ),
          isA<Weight>().having(
            (w) => w.hundredthsOfPound,
            'hundredthsOfPound',
            isNot(0),
          ),
          reason: 'a value of another kind does not widen the band',
        );
        expect(
          value(
            arithmetic.combine(
              const Weight(0.1 + 1e-6),
              Operator.subtract,
              const Weight(0.1),
              earlier: const [Weight(1e6)],
            ),
          ),
          isA<Weight>().having(
            (w) => w.hundredthsOfPound,
            'hundredthsOfPound',
            closeTo(1e-6, 1e-12),
          ),
          reason: 'one part in 10¹² of the largest value is a real difference',
        );
      });

      test('B4: two exact bare numbers add and subtract exactly, so a typed '
          'difference is kept whatever digit it sits in', () {
        Scalar typed(String digits) =>
            Scalar(double.parse(digits), exact: Rational.tryParse(digits));
        Scalar difference(String left, String right) =>
            value(
                  arithmetic.combine(
                    typed(left),
                    Operator.subtract,
                    typed(right),
                  ),
                )
                as Scalar;
        const tenToThe14 = 100000000000000;
        expect(
          difference('3.00000000000001', '3'),
          isA<Scalar>()
              .having((s) => s.value, 'value', 1e-14)
              .having((s) => s.exact, 'exact', const Rational(1, tenToThe14)),
        );
        expect(difference('5.00000000000001', '5').value, 1e-14);
        expect(
          difference('9.99999999999999', '9.99999999999998').exact,
          const Rational(1, tenToThe14),
        );
        expect(
          difference('9999999.99999999', '9999999.99999998').exact,
          const Rational(1, 100000000),
        );
        final sum = value(
          arithmetic.combine(
            typed('19999999'),
            Operator.add,
            typed('0.00000001'),
          ),
        );
        expect(
          value(arithmetic.combine(sum, Operator.subtract, typed('19999999'))),
          isA<Scalar>()
              .having((s) => s.value, 'value', 1e-8)
              .having((s) => s.exact, 'exact', const Rational(1, 100000000)),
          reason: 'a difference in the sixteenth digit survives the chain',
        );
        final pointThree = value(
          arithmetic.combine(typed('0.1'), Operator.add, typed('0.2')),
        );
        expect(
          value(
            arithmetic.combine(pointThree, Operator.subtract, typed('0.3')),
          ),
          isA<Scalar>()
              .having((s) => s.value, 'value', 0)
              .having((s) => s.exact, 'exact', Rational.zero),
          reason: 'a true zero is exactly zero, with no band to help',
        );
      });

      test('B4: a bare number that came through double math falls back to '
          'the band, and so does an exact sum that outgrows a Rational', () {
        expect(
          value(
            arithmetic.combine(
              const Scalar(3.00000000000001),
              Operator.subtract,
              const Scalar(3, exact: Rational(3)),
            ),
          ),
          isA<Scalar>()
              .having((s) => s.value, 'value', 0)
              .having((s) => s.exact, 'exact', isNull),
        );
        const limit = Rational.maxMagnitude;
        expect(
          value(
            arithmetic.combine(
              const Scalar(1e-14, exact: Rational(1, 100000000000000)),
              Operator.add,
              const Scalar(1 / limit, exact: Rational(1, limit)),
            ),
          ),
          isA<Scalar>()
              .having((s) => s.value, 'value', 1e-14 + 1 / limit)
              .having((s) => s.exact, 'exact', isNull),
          reason: 'the exact sum would need a denominator past 2⁵³',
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

    test('B4: two exact bare numbers multiply and divide exactly, and one '
        'that outgrows a Rational is taken in doubles', () {
      const tenth = Scalar(0.1, exact: Rational(1, 10));
      const three = Scalar(3, exact: Rational(3));
      final product = value(
        arithmetic.combine(tenth, Operator.multiply, three),
      );
      expect(
        product,
        isA<Scalar>()
            .having((s) => s.value, 'value', 0.3)
            .having((s) => s.exact, 'exact', const Rational(3, 10)),
      );
      expect(
        value(
          arithmetic.combine(
            product,
            Operator.subtract,
            const Scalar(0.3, exact: Rational(3, 10)),
          ),
        ),
        isA<Scalar>().having((s) => s.exact, 'exact', Rational.zero),
      );
      final third = value(
        arithmetic.combine(
          const Scalar(1, exact: Rational(1)),
          Operator.divide,
          three,
        ),
      );
      expect(
        third,
        isA<Scalar>().having((s) => s.exact, 'exact', const Rational(1, 3)),
      );
      expect(
        value(arithmetic.combine(third, Operator.multiply, three)),
        isA<Scalar>()
            .having((s) => s.value, 'value', 1)
            .having((s) => s.exact, 'exact', const Rational(1)),
      );
      const nearTheLimit = Scalar(9999999.99, exact: Rational(999999999, 100));
      expect(
        value(
          arithmetic.combine(nearTheLimit, Operator.multiply, nearTheLimit),
        ),
        isA<Scalar>()
            .having((s) => s.value, 'value', 9999999.99 * 9999999.99)
            .having((s) => s.exact, 'exact', isNull),
      );
      expect(
        arithmetic.combine(three, Operator.divide, const Scalar(0)),
        const ArithmeticFailed(CalculationError.divisionByZero),
      );
    });

    test('a length scaled by an exact quotient stays exact: 1 ÷ 3 × 1in is '
        'a third of an inch, not a whole tick', () {
      final third = value(
        arithmetic.combine(
          const Scalar(1, exact: Rational(1)),
          Operator.divide,
          const Scalar(3, exact: Rational(3)),
        ),
      );
      expect(
        arithmetic.combine(third, Operator.multiply, inches(1)),
        const ArithmeticValue(
          Length.exact(Rational(1, 3), unit: Unit.footInch),
        ),
      );
      expect(
        arithmetic.combine(inches(1), Operator.divide, third),
        const ArithmeticValue(Length.exact(Rational(3), unit: Unit.footInch)),
      );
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

    test(
      'a factor that came through double math is read to the fifteen '
      'digits a double holds, so its float noise does not move the length',
      () {
        final noisy = double.parse('0.30000000000000004');
        expect(
          arithmetic.combine(
            const Length(5, unit: Unit.inch),
            Operator.multiply,
            Scalar(noisy),
          ),
          const ArithmeticValue(
            Length.exact(Rational(3, 128), unit: Unit.footInch),
          ),
        );
        expect(
          arithmetic.combine(
            const Length(5, unit: Unit.inch),
            Operator.divide,
            Scalar(noisy),
          ),
          const ArithmeticValue(
            Length.exact(Rational(25, 96), unit: Unit.footInch),
          ),
        );
        expect(
          arithmetic.combine(
            Length.exact(
              Unit.metre.inchesPer * const Rational(10),
              unit: Unit.metre,
            ),
            Operator.multiply,
            Scalar(math.sin(math.pi / 6)),
          ),
          ArithmeticValue(
            Length.exact(
              Unit.metre.inchesPer * const Rational(5),
              unit: Unit.metre,
            ),
          ),
          reason: 'sin 30° is 0.49999999999999994 as a double',
        );
        expect(
          arithmetic.combine(
            Length.exact(Unit.metre.inchesPer, unit: Unit.metre),
            Operator.multiply,
            const Scalar(0.05),
          ),
          ArithmeticValue(
            Length.exact(
              Unit.metre.inchesPer * const Rational(1, 20),
              unit: Unit.metre,
            ),
          ),
          reason: 'a factor below 0.1 is read without its trailing zeros',
        );
        expect(
          arithmetic.combine(
            const Length(1, unit: Unit.inch),
            Operator.multiply,
            const Scalar(1e14),
          ),
          const ArithmeticValue(Length(100000000000000, unit: Unit.footInch)),
          reason: 'a whole number keeps the zeros it ends in',
        );
        expect(
          arithmetic.combine(
            const Length(Length.ticksPerInch, unit: Unit.inch),
            Operator.multiply,
            const Scalar(0.123456789012345),
          ),
          const ArithmeticValue(
            Length.exact(
              Rational(24691357802469, 200000000000000),
              unit: Unit.footInch,
            ),
          ),
          reason: 'all fifteen digits are kept',
        );
      },
    );

    test('a factor whose fifteen digits outgrow a Rational with the length '
        'scales the length kept to 1/512 of a tick, never from its whole '
        'ticks', () {
      final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
      final tangent = math.tan(89 * math.pi / 180);
      final scaled =
          value(arithmetic.combine(metre, Operator.multiply, Scalar(tangent)))
              as Length;
      expect(scaled.preciseTicks, closeTo(metre.preciseTicks * tangent, 1e-3));
      expect(scaled.unit, Unit.metre);
      final divided =
          value(arithmetic.combine(metre, Operator.divide, Scalar(1 / tangent)))
              as Length;
      expect(divided.preciseTicks, closeTo(metre.preciseTicks * tangent, 1e-3));
      expect(
        arithmetic.combine(
          const Length(Length.maxTicks, unit: Unit.inch),
          Operator.multiply,
          Scalar(tangent),
        ),
        const ArithmeticFailed(CalculationError.outOfRange),
      );
      expect(
        arithmetic.combine(metre, Operator.multiply, const Scalar(1e-20)),
        const ArithmeticFailed(CalculationError.tooSmall),
        reason:
            'a factor with no plain fifteen-digit spelling is kept too, and '
            'a real length below 1/512 of a tick is Too small',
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
      Area area(Length side) =>
          (arithmetic.combine(side, Operator.multiply, side) as ArithmeticValue)
                  .value
              as Area;
      const twoToThe32Inches = Length.exact(Rational(1 << 32), unit: Unit.inch);
      const squareFeetOfTwoToThe64SquareInches = 128102389400760770.0;
      expect(
        area(twoToThe32Inches).squareFeet,
        closeTo(squareFeetOfTwoToThe64SquareInches, 64),
      );
      expect(formatter.isTooLarge(area(twoToThe32Inches)), isTrue);
      const squareRootOfMaxInt = Length.exact(
        Rational(3037000500),
        unit: Unit.inch,
      );
      const squareFeetOfMaxIntSquareInches = 64051194701390620.0;
      expect(
        area(squareRootOfMaxInt).squareFeet,
        closeTo(squareFeetOfMaxIntSquareInches, 64),
      );
      expect(formatter.isTooLarge(area(squareRootOfMaxInt)), isTrue);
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

    group('typed areas, volumes and weights stay exact (CA-1236)', () {
      const squareMetre = Rational(25000000, 16129);
      Area squareMetres(Rational amount) => Area(
        amount.toDouble() * squareMetre.toDouble() * 4096,
        unit: Unit.metre,
        exactSquareInches: amount * squareMetre,
      );
      Weight kilograms(Rational amount) => Weight(
        amount.toDouble() * 220.462262,
        unit: Unit.kilogram,
        exactHundredthsOfPound: amount * const Rational(110231131, 500000),
      );
      Volume cubicFeet(Rational amount) =>
          Volume(amount.toDouble(), unit: Unit.foot, exactCubicFeet: amount);

      test('a sum of exact values is exact, so a real 1e-8 after a total '
          'near the limit is never taken for float noise', () {
        final huge = squareMetres(const Rational(19999999));
        final tiny = squareMetres(const Rational(1, 100000000));
        final cancelled = value(
          arithmetic.combine(huge, Operator.subtract, huge),
        );
        final area =
            value(
                  arithmetic.combine(
                    cancelled,
                    Operator.add,
                    tiny,
                    earlier: [huge],
                  ),
                )
                as Area;
        expect(area.exactSquareInches, const Rational(1, 64516));
        expect(area.squareTicks, greaterThan(0));
        final below =
            value(
                  arithmetic.combine(
                    cancelled,
                    Operator.subtract,
                    tiny,
                    earlier: [huge],
                  ),
                )
                as Area;
        expect(below.squareTicks, lessThan(0));
        final heavy = kilograms(const Rational(19999999));
        final weight =
            value(
                  arithmetic.combine(
                    value(arithmetic.combine(heavy, Operator.subtract, heavy)),
                    Operator.add,
                    kilograms(const Rational(1, 100000000)),
                    earlier: [heavy],
                  ),
                )
                as Weight;
        expect(weight.hundredthsOfPound, greaterThan(0));
        final volume =
            value(
                  arithmetic.combine(
                    cubicFeet(const Rational(10)),
                    Operator.subtract,
                    cubicFeet(const Rational(99, 10)),
                  ),
                )
                as Volume;
        expect(volume.exactCubicFeet, const Rational(1, 10));
        expect(volume.cubicFeet, 0.1);
      });

      test('100m² − 99.9m² − 0.1m² is exactly 0, without the band', () {
        final step = value(
          arithmetic.combine(
            squareMetres(const Rational(100)),
            Operator.subtract,
            squareMetres(const Rational(999, 10)),
          ),
        );
        final area =
            value(
                  arithmetic.combine(
                    step,
                    Operator.subtract,
                    squareMetres(const Rational(1, 10)),
                  ),
                )
                as Area;
        expect(area.exactSquareInches, Rational.zero);
        expect(area.squareTicks, 0);
      });

      test('an exact sum keeps the sum\'s unit: 1ft² + 1m² under Metric is '
          'm², and a volume or weight keeps its first unit', () {
        const metric = ChainArithmetic(system: MeasurementSystem.metric);
        final squareFoot = Area(
          Length.ticksPerFoot * Length.ticksPerFoot * 1.0,
          exactSquareInches: const Rational(144),
        );
        final area =
            value(
                  metric.combine(
                    squareFoot,
                    Operator.add,
                    squareMetres(const Rational(1)),
                  ),
                )
                as Area;
        expect(area.unit, Unit.metre);
        expect(area.exactSquareInches, squareMetre + const Rational(144));
        expect(
          area.squareTicks,
          (squareMetre + const Rational(144)).toDouble() * 4096,
        );
        final pounds = Weight(100, exactHundredthsOfPound: const Rational(100));
        final weight =
            value(
                  arithmetic.combine(
                    kilograms(const Rational(1)),
                    Operator.add,
                    pounds,
                  ),
                )
                as Weight;
        expect(weight.unit, Unit.kilogram);
        final volume =
            value(
                  arithmetic.combine(
                    Volume(
                      1,
                      unit: Unit.yard,
                      exactCubicFeet: const Rational(1),
                    ),
                    Operator.add,
                    cubicFeet(const Rational(1)),
                  ),
                )
                as Volume;
        expect(volume.unit, Unit.yard);
      });

      test('a sum with an operand kept as a double still takes the band', () {
        final exact = squareMetres(const Rational(100));
        final noisy = Area(exact.squareTicks * (1 + 1e-16), unit: Unit.metre);
        final area =
            value(arithmetic.combine(exact, Operator.subtract, noisy)) as Area;
        expect(area.squareTicks, 0);
        expect(area.exactSquareInches, isNull);
      });

      test('a ratio of two exact areas or weights is an exact number: '
          '(100m² − 99.9m²) ÷ 0.1m² is exactly 1', () {
        final difference = value(
          arithmetic.combine(
            squareMetres(const Rational(100)),
            Operator.subtract,
            squareMetres(const Rational(999, 10)),
          ),
        );
        final ratio =
            value(
                  arithmetic.combine(
                    difference,
                    Operator.divide,
                    squareMetres(const Rational(1, 10)),
                  ),
                )
                as Scalar;
        expect(ratio.exact, const Rational(1));
        expect(ratio.value, 1);
        final weights =
            value(
                  arithmetic.combine(
                    kilograms(const Rational(3)),
                    Operator.divide,
                    kilograms(const Rational(2)),
                  ),
                )
                as Scalar;
        expect(weights.exact, const Rational(3, 2));
        final inexact =
            value(
                  arithmetic.combine(
                    Area(3, unit: Unit.metre),
                    Operator.divide,
                    squareMetres(const Rational(1)),
                  ),
                )
                as Scalar;
        expect(inexact.exact, isNull);
      });

      test('a product of exact lengths is an exact area, and an exact area '
          'times an exact length an exact volume: 3m × 4m × 1ft', () {
        final area =
            value(
                  arithmetic.combine(
                    const Length.exact(Rational(15000, 127), unit: Unit.metre),
                    Operator.multiply,
                    const Length.exact(Rational(20000, 127), unit: Unit.metre),
                  ),
                )
                as Area;
        expect(area.exactSquareInches, squareMetre * const Rational(12));
        for (final (left, right) in [(area, feet(1)), (feet(1), area)]) {
          final volume =
              value(arithmetic.combine(left, Operator.multiply, right))
                  as Volume;
          expect(
            volume.exactCubicFeet,
            squareMetre * const Rational(12) / const Rational(144),
          );
        }
      });

      test('an exact value scaled by an exact number stays exact, and by a '
          'number that came through double math does not', () {
        final area = squareMetres(const Rational(3));
        final times =
            value(
                  arithmetic.combine(
                    area,
                    Operator.multiply,
                    const Scalar(2, exact: Rational(2)),
                  ),
                )
                as Area;
        expect(times.exactSquareInches, squareMetre * const Rational(6));
        final over =
            value(
                  arithmetic.combine(
                    area,
                    Operator.divide,
                    const Scalar(2, exact: Rational(2)),
                  ),
                )
                as Area;
        expect(over.exactSquareInches, squareMetre * const Rational(3, 2));
        final volume =
            value(
                  arithmetic.combine(
                    cubicFeet(const Rational(3)),
                    Operator.multiply,
                    const Scalar(2, exact: Rational(2)),
                  ),
                )
                as Volume;
        expect(volume.exactCubicFeet, const Rational(6));
        final weight =
            value(
                  arithmetic.combine(
                    kilograms(const Rational(3)),
                    Operator.divide,
                    const Scalar(2, exact: Rational(2)),
                  ),
                )
                as Weight;
        expect(
          weight.exactHundredthsOfPound,
          const Rational(330693393, 1000000),
        );
        final sine =
            value(
                  arithmetic.combine(
                    area,
                    Operator.multiply,
                    const Scalar(0.5),
                  ),
                )
                as Area;
        expect(sine.exactSquareInches, isNull);
      });

      test('an exact sum that outgrows a Rational falls back to doubles and '
          'the band', () {
        final big = squareMetres(const Rational(19999999));
        final odd = Area(
          3,
          unit: Unit.metre,
          exactSquareInches: const Rational(1, 9007199254740991),
        );
        final area = value(arithmetic.combine(big, Operator.add, odd)) as Area;
        expect(area.exactSquareInches, isNull);
        expect(area.squareTicks, big.squareTicks + 3);
      });

      test('B15: an exact area ÷ a length, an exact volume ÷ an area and an '
          'exact volume ÷ a length divide the exact values', () {
        final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
        final threeMetres = Length.exact(
          Unit.metre.inchesPer * const Rational(3),
          unit: Unit.metre,
        );
        expect(
          arithmetic.combine(
            squareMetres(const Rational(3)),
            Operator.divide,
            metre,
          ),
          ArithmeticValue(threeMetres),
        );
        final cubicMetres = Volume(
          3 * 35.31466672148859,
          unit: Unit.metre,
          exactCubicFeet:
              squareMetre * Unit.metre.inchesPer * const Rational(3, 1728),
        );
        expect(
          arithmetic.combine(
            cubicMetres,
            Operator.divide,
            squareMetres(const Rational(1)),
          ),
          ArithmeticValue(threeMetres),
        );
        final area =
            value(arithmetic.combine(cubicMetres, Operator.divide, metre))
                as Area;
        expect(area.exactSquareInches, squareMetre * const Rational(3));
        expect(
          area.squareTicks,
          (squareMetre * const Rational(3)).toDouble() * 4096,
        );
        expect(area.unit, Unit.metre);
      });

      test('B15: a quotient whose exact value outgrows a Rational, or an '
          'operand with no exact value, divides the doubles', () {
        final odd = Length.exact(
          const Rational(9007199254740991, 9007199254740990),
          unit: Unit.inch,
        );
        final quotient =
            value(
                  arithmetic.combine(
                    squareMetres(const Rational(3)),
                    Operator.divide,
                    odd,
                  ),
                )
                as Length;
        expect(
          quotient.preciseTicks,
          closeTo(
            squareMetres(const Rational(3)).squareTicks / odd.preciseTicks,
            1e-3,
          ),
        );
        final volume = Volume(2, exactCubicFeet: const Rational(2));
        final area =
            value(arithmetic.combine(volume, Operator.divide, odd)) as Area;
        expect(area.exactSquareInches, isNull);
        expect(
          area.squareTicks,
          closeTo(2 * 768 * 768 * 768 / odd.preciseTicks, 1e-3),
        );
        final kept =
            value(
                  arithmetic.combine(
                    const Volume(2),
                    Operator.divide,
                    squareMetres(const Rational(1)),
                  ),
                )
                as Length;
        final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
        final doubleArea = Area(
          squareMetres(const Rational(1)).squareTicks,
          unit: Unit.metre,
        );
        final side =
            value(arithmetic.combine(doubleArea, Operator.divide, metre))
                as Length;
        expect(
          side.preciseTicks,
          closeTo(doubleArea.squareTicks / metre.preciseTicks, 1e-2),
          reason:
              'a double area is divided by the exact length, not its whole '
              'ticks',
        );
        const doubleVolume = Volume(35.31466672148859, unit: Unit.metre);
        final face =
            value(arithmetic.combine(doubleVolume, Operator.divide, metre))
                as Area;
        expect(
          face.squareTicks,
          closeTo(
            doubleVolume.cubicFeet * 768 * 768 * 768 / metre.preciseTicks,
            1,
          ),
          reason:
              'a double volume is divided by the exact length, not its whole '
              'ticks',
        );
        expect(
          arithmetic.combine(
            const Area(double.nan, unit: Unit.metre),
            Operator.divide,
            metre,
          ),
          const ArithmeticFailed(CalculationError.outOfRange),
          reason: 'a quotient that is not a number is refused, not kept',
        );
        expect(
          kept.preciseTicks,
          closeTo(
            2 * 768 * 768 * 768 / squareMetres(const Rational(1)).squareTicks,
            1e-3,
          ),
        );
      });
    });

    group('a length scaled by a number that came through double math', () {
      final metre = Length.exact(Unit.metre.inchesPer, unit: Unit.metre);
      final sine45 = Scalar(math.sin(math.pi / 4));

      test('keeps the float-noise band of one kept 1/512 of a tick in a sum '
          'or difference, so its true zero reads 0', () {
        final scaled =
            value(arithmetic.combine(metre, Operator.multiply, sine45))
                as Length;
        expect(scaled.cameThroughDoubleMath, isTrue);
        final squared =
            value(arithmetic.combine(scaled, Operator.multiply, sine45))
                as Length;
        final twice =
            value(
                  arithmetic.combine(
                    squared,
                    Operator.multiply,
                    const Scalar(2, exact: Rational(2)),
                  ),
                )
                as Length;
        expect(twice.cameThroughDoubleMath, isTrue);
        expect(twice.inches, isNot(metre.inches));
        for (final (left, right) in [(twice, metre), (metre, twice)]) {
          final difference =
              value(arithmetic.combine(left, Operator.subtract, right))
                  as Length;
          expect(difference.inches, const Rational(0));
          expect(difference.cameThroughDoubleMath, isTrue);
        }
        final stepAway = Length.exact(
          twice.inches + const Rational(1, 64 * 512),
          unit: Unit.metre,
        );
        expect(
          (value(arithmetic.combine(twice, Operator.subtract, stepAway))
                  as Length)
              .inches,
          const Rational(0),
          reason: 'one kept part of a tick is still the noise',
        );
        final twoStepsAway = Length.exact(
          twice.inches + const Rational(2, 64 * 512),
          unit: Unit.metre,
        );
        expect(
          (value(arithmetic.combine(twice, Operator.add, twoStepsAway))
                  as Length)
              .inches,
          twice.inches * const Rational(2) + const Rational(2, 64 * 512),
        );
        expect(
          (value(arithmetic.combine(twice, Operator.subtract, twoStepsAway))
                  as Length)
              .inches,
          const Rational(-2, 64 * 512),
          reason: 'two kept parts of a tick are a real difference',
        );
      });

      test('a typed length keeps every part of a tick, without the band', () {
        final stepAway = Length.exact(
          metre.inches + const Rational(1, 64 * 512),
          unit: Unit.metre,
        );
        final difference =
            value(arithmetic.combine(stepAway, Operator.subtract, metre))
                as Length;
        expect(difference.inches, const Rational(1, 64 * 512));
        expect(difference.cameThroughDoubleMath, isFalse);
        expect(
          (value(
                    arithmetic.combine(
                      metre,
                      Operator.multiply,
                      const Scalar(2, exact: Rational(2)),
                    ),
                  )
                  as Length)
              .cameThroughDoubleMath,
          isFalse,
        );
      });

      test('keeps the mark through an exact scaling and a respelling', () {
        final scaled =
            value(arithmetic.combine(metre, Operator.divide, sine45)) as Length;
        expect(scaled.cameThroughDoubleMath, isTrue);
        expect(
          (value(
                    arithmetic.combine(
                      scaled,
                      Operator.divide,
                      const Scalar(2, exact: Rational(2)),
                    ),
                  )
                  as Length)
              .cameThroughDoubleMath,
          isTrue,
        );
        expect(scaled.spelledIn(Unit.foot).cameThroughDoubleMath, isTrue);
        expect(
          Length.computed(
            1,
            unit: Unit.inch,
            cameThroughDoubleMath: true,
          ).cameThroughDoubleMath,
          isTrue,
        );
      });
    });

    group('CA-1339: an exact fraction that outgrows a Rational', () {
      const formatter = QuantityFormatter();
      const lastExact = Rational.maxMagnitude - 1;
      const nearOne = Length.exact(
        Rational(lastExact, lastExact - 2),
        unit: Unit.inch,
      );
      Quantity valueOf(ArithmeticOutcome outcome) =>
          (outcome as ArithmeticValue).value;
      ArithmeticOutcome chain(
        Quantity start,
        List<(Operator, Quantity)> steps,
      ) => steps.fold<ArithmeticOutcome>(
        ArithmeticValue(start),
        (running, step) => switch (running) {
          ArithmeticValue(:final value) => arithmetic.combine(
            value,
            step.$1,
            step.$2,
          ),
          ArithmeticFailed() => running,
        },
      );

      test('a chain of small fractions whose exact answer still fits renders: '
          '65085/555951ft + 81712/3171mm ÷ 48011 reads Under 1/16in', () {
        final outcome = chain(
          Length.exact(
            const Rational(65085, 555951) * Unit.foot.inchesPer,
            unit: Unit.foot,
          ),
          [
            (
              Operator.add,
              Length.exact(
                const Rational(81712, 3171) * Unit.millimetre.inchesPer,
                unit: Unit.millimetre,
              ),
            ),
            (Operator.divide, const Scalar(48011)),
          ],
        );
        final exact = valueOf(outcome) as Length;
        expect(exact.preciseTicks, closeTo(0.0032250542393091807, 1e-15));
        expect(exact.inches.denominator, greaterThan(Length.maxTicks ~/ 12));
        expect(formatter.format(exact), 'Under 1/16in');
      });

      test(
        'a sum, a scaling and a division that outgrow the store are kept',
        () {
          const half = Length.exact(Rational(1, 2), unit: Unit.inch);
          final sum = valueOf(arithmetic.combine(nearOne, Operator.add, half));
          expect(formatter.format(sum), '0ft 1-1/2in');
          expect((sum as Length).preciseTicks, closeTo(96, 1e-9));
          expect(
            formatter.format(
              valueOf(
                arithmetic.combine(
                  nearOne,
                  Operator.multiply,
                  const Scalar(0.5),
                ),
              ),
            ),
            '0ft 0-1/2in',
          );
          expect(
            formatter.format(
              valueOf(
                arithmetic.combine(nearOne, Operator.divide, const Scalar(2)),
              ),
            ),
            '0ft 0-1/2in',
          );
        },
      );

      test('a length is kept exactly while its exact fraction fits, however '
          'small, and is Too small only once the fraction outgrows the store: '
          '1in ÷ 9999999, once, twice and three times', () {
        const inch = Length(Length.ticksPerInch, unit: Unit.inch);
        const divisor = Scalar(9999999);
        final once = valueOf(
          arithmetic.combine(inch, Operator.divide, divisor),
        );
        expect((once as Length).inches, const Rational(1, 9999999));
        expect(
          formatter.format(once),
          'Under 1/16in',
          reason: '1/9999999in is below 1/32768in, and its fraction fits',
        );
        final twice = valueOf(
          arithmetic.combine(once, Operator.divide, divisor),
        );
        expect((twice as Length).inches, const Rational(1, 9999999 * 9999999));
        expect(
          arithmetic.combine(twice, Operator.divide, divisor),
          const ArithmeticFailed(CalculationError.tooSmall),
          reason:
              'the third division outgrows the store, and what double '
              'math keeps of it is below 1/32768in',
        );
        final hundredth = valueOf(
          arithmetic.combine(inch, Operator.divide, const Scalar(100)),
        );
        expect(formatter.format(hundredth), 'Under 1/16in');
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(
                hundredth,
                Operator.divide,
                const Scalar(1000),
              ),
            ),
          ),
          'Under 1/16in',
        );
        expect(
          arithmetic.combine(
            const Length.exact(Rational(1, lastExact), unit: Unit.inch),
            Operator.add,
            const Length.exact(Rational(1, lastExact - 2), unit: Unit.inch),
          ),
          const ArithmeticFailed(CalculationError.tooSmall),
          reason: 'the sum of the two fractions outgrows the store',
        );
      });

      test('a length scaled by a typed number whose exact product outgrows '
          'a Rational is scaled in double math, kept to 1/512 of a tick', () {
        const length = Length.exact(
          Rational(999999929, 999999937),
          unit: Unit.inch,
        );
        const factor = Scalar(
          999999893 / 333333331,
          exact: Rational(999999893, 333333331),
        );
        final scaled =
            valueOf(arithmetic.combine(length, Operator.multiply, factor))
                as Length;
        expect(
          scaled.preciseTicks,
          closeTo(length.preciseTicks * factor.value, 1e-2),
        );
        final divided =
            valueOf(arithmetic.combine(length, Operator.divide, factor))
                as Length;
        expect(
          divided.preciseTicks,
          closeTo(length.preciseTicks / factor.value, 1e-2),
        );
      });

      test('a tiny quotient whose fraction fits is a length, never Too '
          'small: 1in ÷ 40000 reads Under 1/16in, 1mm ÷ 2000 reads Under '
          '1mm, and 1in ÷ 100000 × 100000 is 1in again', () {
        const inch = Length.exact(Rational(1), unit: Unit.inch);
        final fortyThousandth = valueOf(
          arithmetic.combine(inch, Operator.divide, const Scalar(40000)),
        );
        expect(
          (fortyThousandth as Length).inches,
          const Rational(1, 40000),
          reason: '1/40000in is below 1/32768in, and is kept as it is',
        );
        expect(formatter.format(fortyThousandth), 'Under 1/16in');
        final millimetre = Length.exact(
          Unit.millimetre.inchesPer,
          unit: Unit.millimetre,
        );
        final twoThousandth = valueOf(
          arithmetic.combine(millimetre, Operator.divide, const Scalar(2000)),
        );
        expect(
          (twoThousandth as Length).inches,
          Unit.millimetre.inchesPer / const Rational(2000),
        );
        expect(formatter.format(twoThousandth), 'Under 1mm');
        final back = valueOf(
          chain(inch, const [
            (Operator.divide, Scalar(100000)),
            (Operator.multiply, Scalar(100000)),
          ]),
        );
        expect((back as Length).inches, const Rational(1));
        expect(formatter.format(back), '0ft 1in');
      });

      test('a length made from an area is Too small below that too, and a '
          'true zero is still zero', () {
        final squareInch = Area(
          Area.squareTicksPerSquareInch.toDouble(),
          unit: Unit.inch,
        );
        const longRun = Length(99999999 * Length.ticksPerFoot, unit: Unit.foot);
        expect(
          arithmetic.combine(squareInch, Operator.divide, longRun),
          const ArithmeticFailed(CalculationError.tooSmall),
        );
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(
                const Area(0, unit: Unit.foot),
                Operator.divide,
                const Length(4 * Length.ticksPerFoot, unit: Unit.foot),
              ),
            ),
          ),
          '0ft 0in',
        );
      });

      test('a length scaled by a number with no finite decimal spelling is '
          'Too small when it rounds to no tick, and a zero length stays '
          'zero: 1in × 1e-7', () {
        const noDecimalSpelling = Scalar(1e-7);
        expect(
          arithmetic.combine(inches(1), Operator.multiply, noDecimalSpelling),
          const ArithmeticFailed(CalculationError.tooSmall),
        );
        expect(
          arithmetic.combine(inches(1), Operator.divide, const Scalar(1e22)),
          const ArithmeticFailed(CalculationError.tooSmall),
        );
        expect(
          arithmetic.combine(
            const Length(5000001, unit: Unit.inch),
            Operator.multiply,
            noDecimalSpelling,
          ),
          ArithmeticValue(Length.computed(0.5, unit: Unit.footInch)),
          reason: 'a hair over half a tick is kept to 1/512 of a tick',
        );
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(
                const Length(4999999, unit: Unit.inch),
                Operator.multiply,
                noDecimalSpelling,
              ),
            ),
          ),
          'Under 1/16in',
          reason: 'a hair under half a tick is kept, where it used to read 0in',
        );
        expect(
          arithmetic.combine(inches(0), Operator.multiply, noDecimalSpelling),
          const ArithmeticValue(Length(0, unit: Unit.footInch)),
        );
      });

      test('a sum near the limit keeps its small part exactly, so taking '
          'the big part away again gives the small part back, never 0ft 0in '
          'and never Too small', () {
        const big = Length(19999999 * Length.ticksPerFoot, unit: Unit.foot);
        const tiny = Length.exact(Rational(1, 9999973), unit: Unit.inch);
        final sum = valueOf(arithmetic.combine(big, Operator.add, tiny));
        expect(formatter.format(sum), '19999999ft 0in');
        expect((sum as Length).inches, big.inches + tiny.inches);
        final left = valueOf(arithmetic.combine(sum, Operator.subtract, big));
        expect((left as Length).inches, tiny.inches);
        expect(formatter.format(left), 'Under 1/16in');
        expect(
          arithmetic.combine(tiny, Operator.multiply, const Scalar(1)),
          const ArithmeticValue(
            Length.exact(Rational(1, 9999973), unit: Unit.footInch),
          ),
          reason: 'a typed length below 1/32768in computes as it is',
        );
        expect(
          arithmetic.combine(
            tiny,
            Operator.add,
            const Length(0, unit: Unit.inch),
          ),
          const ArithmeticValue(
            Length.exact(Rational(1, 9999973), unit: Unit.footInch),
          ),
        );
        const inch = Length(Length.ticksPerInch, unit: Unit.inch);
        expect(
          arithmetic.combine(inch, Operator.divide, const Scalar(9999973)),
          const ArithmeticValue(
            Length.exact(Rational(1, 9999973), unit: Unit.footInch),
          ),
          reason: '1in ÷ 9999973 is below 1/32768in, and its fraction fits',
        );
        final hair = valueOf(
          arithmetic.combine(inch, Operator.divide, const Scalar(9999)),
        );
        final walked = valueOf(
          arithmetic.combine(
            valueOf(arithmetic.combine(hair, Operator.add, big)),
            Operator.subtract,
            big,
          ),
        );
        expect((walked as Length).inches, (hair as Length).inches);
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(walked, Operator.multiply, const Scalar(9999)),
            ),
          ),
          '0ft 1in',
          reason: 'the small part walked through the sum exactly',
        );
        expect(
          arithmetic.combine(
            const Length.exact(
              Rational(1, Length.ticksPerInch * Length.partsPerTick * 2 + 1),
              unit: Unit.inch,
            ),
            Operator.multiply,
            const Scalar(1),
          ),
          const ArithmeticValue(
            Length.exact(
              Rational(1, Length.ticksPerInch * Length.partsPerTick * 2 + 1),
              unit: Unit.footInch,
            ),
          ),
          reason: 'under half of 1/32768in is kept too while it is exact',
        );
        expect(
          arithmetic.combine(
            const Length(1, unit: Unit.inch),
            Operator.multiply,
            const Scalar(1 / 700),
          ),
          const ArithmeticFailed(CalculationError.tooSmall),
          reason:
              '1/700 has no decimal the store keeps, so the result left '
              'the exact path, and one tick ÷ 700 is under one part of a '
              'tick, though above half of it',
        );
        expect(
          formatter.format(
            valueOf(arithmetic.combine(big, Operator.subtract, big)),
          ),
          '0ft 0in',
          reason: 'a true zero is still zero',
        );
      });

      test('a length scaled by a number with no finite spelling keeps '
          'a result under one tick instead of rounding it to nothing: '
          '[SIN] 1 × 1/64in and [SIN] 30 × 1/256in', () {
        const sine1 = Scalar(0.01745240643728351);
        const sine30 = Scalar(0.49999999999999994);
        expect(
          formatter.format(
            valueOf(arithmetic.combine(inches(1), Operator.multiply, sine1)),
          ),
          'Under 1/16in',
        );
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(
                const Length.exact(Rational(1, 256), unit: Unit.inch),
                Operator.multiply,
                sine30,
              ),
            ),
          ),
          'Under 1/16in',
        );
        expect(
          formatter.format(
            valueOf(
              arithmetic.combine(
                const Length.exact(Rational(1, 256), unit: Unit.inch),
                Operator.divide,
                Scalar(1 / sine30.value),
              ),
            ),
          ),
          'Under 1/16in',
        );
        expect(
          formatter.format(
            valueOf(arithmetic.combine(feet(1), Operator.multiply, sine30)),
          ),
          '0ft 6in',
          reason: 'a result of whole ticks is still rounded to them',
        );
      });

      test('a kept length past the tick limit is still out of range', () {
        expect(
          arithmetic.combine(
            const Length.exact(Rational(lastExact), unit: Unit.inch),
            Operator.multiply,
            const Scalar(0.3),
          ),
          const ArithmeticFailed(CalculationError.outOfRange),
        );
      });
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
