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
          bothInInches: true,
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
            bothInInches: true,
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
          arithmetic.combine(area, Operator.multiply, length),
        );
        expect((mixed as Volume).unit, Unit.foot, reason: '$area × $length');
      }
    });

    test('an inch area scaled by a bare number answers in feet: '
        '2in² × 3 = 0.04ft² (row 336), 6in² ÷ 3 too, and every other '
        'area keeps its unit', () {
      final scaled = value(
        arithmetic.combine(squareInches(2), Operator.multiply, const Scalar(3)),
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
          arithmetic.combine(squareInches(6), Operator.divide, const Scalar(3)),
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

  group('CA-1444: a chain of yards alone answers in yards (product manager '
      'decision of 6 November 2026)', () {
    const formatter = QuantityFormatter();
    Length yards(int yards) =>
        Length(yards * 3 * Length.ticksPerFoot, unit: Unit.yard);
    String text(ArithmeticOutcome outcome) =>
        formatter.format((outcome as ArithmeticValue).value);

    test('3yd + 2yd = 5yd and 3yd − 2yd = 1yd', () {
      expect(text(arithmetic.combine(yards(3), Operator.add, yards(2))), '5yd');
      expect(
        text(arithmetic.combine(yards(3), Operator.subtract, yards(2))),
        '1yd',
      );
    });

    test('3yd × 2 = 6yd in either order, and 3yd ÷ 2 = 1.5yd', () {
      expect(
        text(arithmetic.combine(yards(3), Operator.multiply, const Scalar(2))),
        '6yd',
      );
      expect(
        text(arithmetic.combine(const Scalar(2), Operator.multiply, yards(3))),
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
          arithmetic.combine(yards(3), Operator.multiply, const Scalar(1 / 3)),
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
}
