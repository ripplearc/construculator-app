import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;

  Area squareFeet(double squareFeet, {Unit unit = Unit.foot}) =>
      Area(squareFeet * squareTicksPerSquareFoot, unit: unit);

  Volume cubicFeet(double cubicFeet, {Unit unit = Unit.foot}) =>
      Volume(cubicFeet, unit: unit);

  group('RateUnit', () {
    test('a value is priced per the unit it is shown in: ft², yd², m², in², '
        'ft³, yd³, m³ and board feet, per thousand (Section 9, "Cost")', () {
      expect(RateUnit.of(squareFeet(1)), RateUnit.squareFoot);
      expect(RateUnit.of(squareFeet(1, unit: Unit.yard)), RateUnit.squareYard);
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.metre)),
        RateUnit.squareMetre,
      );
      expect(RateUnit.of(squareFeet(1, unit: Unit.inch)), RateUnit.squareInch);
      expect(RateUnit.of(cubicFeet(1)), RateUnit.cubicFoot);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.yard)), RateUnit.cubicYard);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.metre)), RateUnit.cubicMetre);
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.boardFoot)),
        RateUnit.thousandBoardFeet,
      );
      expect(RateUnit.thousandBoardFeet.quantityPer, 1000);
    });

    test('an area in cm² or mm² is priced at the m² rate and a volume in cm³ '
        'or mm³ at the m³ rate; there is no smaller price unit (row 677)', () {
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.centimetre)),
        RateUnit.squareMetre,
      );
      expect(
        RateUnit.of(squareFeet(1, unit: Unit.millimetre)),
        RateUnit.squareMetre,
      );
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.centimetre)),
        RateUnit.cubicMetre,
      );
      expect(
        RateUnit.of(cubicFeet(1, unit: Unit.millimetre)),
        RateUnit.cubicMetre,
      );
    });

    test('an acre, an in³ (row 589), a length, a weight, an angle and a bare '
        'number are priced per nothing', () {
      expect(RateUnit.of(squareFeet(1, unit: Unit.acre)), isNull);
      expect(RateUnit.of(cubicFeet(1, unit: Unit.inch)), isNull);
      expect(RateUnit.of(const Length(768, unit: Unit.foot)), isNull);
      expect(RateUnit.of(const Weight(100)), isNull);
      expect(RateUnit.of(const Angle(30)), isNull);
      expect(RateUnit.of(const Scalar(5)), isNull);
    });

    test('the basis after the slash: ft², yd³, sheet, 1,000bf', () {
      expect(RateUnit.squareFoot.basis, 'ft²');
      expect(RateUnit.squareInch.basis, 'in²');
      expect(RateUnit.cubicYard.basis, 'yd³');
      expect(RateUnit.cubicMetre.basis, 'm³');
      expect(RateUnit.sheet.basis, 'sheet');
      expect(RateUnit.thousandBoardFeet.basis, '1,000bf');
    });
  });

  group('CostRate', () {
    test('a rate of zero or more dollars with a waste of zero or more '
        'prices; a rate or a waste below zero, or not a number, does not', () {
      const unit = RateUnit.squareFoot;
      expect(const CostRate(unit: unit, dollars: 0).isUsable, isTrue);
      expect(const CostRate(unit: unit, dollars: 12.3).isUsable, isTrue);
      expect(
        const CostRate(unit: unit, dollars: 12.3, wastePercent: 0).isUsable,
        isTrue,
      );
      expect(const CostRate(unit: unit, dollars: -0.01).isUsable, isFalse);
      expect(
        const CostRate(unit: unit, dollars: 12.3, wastePercent: -1).isUsable,
        isFalse,
      );
      expect(const CostRate(unit: unit, dollars: double.nan).isUsable, isFalse);
      expect(
        const CostRate(unit: unit, dollars: double.infinity).isUsable,
        isFalse,
      );
      expect(
        const CostRate(
          unit: unit,
          dollars: 1,
          wastePercent: double.infinity,
        ).isUsable,
        isFalse,
      );
    });

    test('copyWith keeps the unit and replaces the dollars or the waste', () {
      const rate = CostRate(unit: RateUnit.cubicYard, dollars: 150);
      expect(
        rate.copyWith(dollars: 15),
        const CostRate(unit: RateUnit.cubicYard, dollars: 15),
      );
      expect(
        rate.copyWith(wastePercent: 7),
        const CostRate(unit: RateUnit.cubicYard, dollars: 150, wastePercent: 7),
      );
    });
  });
}
