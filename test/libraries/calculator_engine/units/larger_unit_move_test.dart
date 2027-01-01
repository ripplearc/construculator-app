import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Length inches(num amount, Unit unit) => Length.exact(
    Rational((amount * 100).round(), 100) * unit.inchesPer,
    unit: unit,
  );

  Area area(double amount, Unit unit) => switch (unit) {
    Unit.acre => Area(
      amount *
          Area.squareFeetPerAcre *
          Area.squareInchesPerSquareFoot *
          Area.squareTicksPerSquareInch,
      unit: unit,
    ),
    _ => Area(amount * unit.ticksPerUnit * unit.ticksPerUnit, unit: unit),
  };

  Volume volume(double amount, Unit unit) {
    final feet = unit.ticksPerUnit / Length.ticksPerFoot;
    return Volume(amount * feet * feet * feet, unit: unit);
  }

  Weight weight(double amount, Unit unit) => Weight(
    amount *
        unit.hundredthsOfPoundPer(
          poundsPerTon: QuantityParser.defaultPoundsPerTon,
        ),
    unit: unit,
  );

  String shown(Quantity value) {
    final offered = formatter.asOffered(value);
    return formatter.isTooLarge(offered)
        ? 'Too large'
        : formatter.format(offered);
  }

  group('LargerUnitMove (CA-1571; Section 5.3, "Too large")', () {
    for (final (kind, value, text) in [
      ('in', inches(19999999, Unit.inch), '19,999,999in'),
      ('ft', inches(19999999.99, Unit.foot), '19,999,999.99ft'),
      ('yd', inches(19999999.99, Unit.yard), '19,999,999.99yd'),
      ('mm', inches(19999999, Unit.millimetre), '19,999,999mm'),
      ('cm', inches(19999999.99, Unit.centimetre), '19,999,999.99cm'),
      ('ft²', area(19999999.99, Unit.foot), '19,999,999.99ft²'),
      ('yd²', area(19999999.99, Unit.yard), '19,999,999.99yd²'),
      ('ft³', volume(19999999.99, Unit.foot), '19,999,999.99ft³'),
      ('yd³', volume(19999999.99, Unit.yard), '19,999,999.99yd³'),
      ('lbs', weight(19999999.99, Unit.pound), '19,999,999.99lbs'),
      ('kg', weight(19999999.99, Unit.kilogram), '19,999,999.99kg'),
      ('ton', weight(19999999.99, Unit.ton), '19,999,999.99 ton'),
    ]) {
      test('a value at the limit in $kind stays in $kind: $text', () {
        expect(shown(value), text);
      });
    }

    for (final (step, value, text) in [
      ('in → ft', inches(20000000, Unit.inch), '1666666ft 8in'),
      ('ft → yd', inches(20000000, Unit.foot), '6,666,666.67yd'),
      ('ft in → yd', inches(20000000, Unit.footInch), '6,666,666.67yd'),
      ('mm → m', inches(20000000, Unit.millimetre), '20,000m'),
      ('cm → m', inches(20000000, Unit.centimetre), '200,000m'),
      ('in² → ft²', area(20000000, Unit.inch), '138,888.89ft²'),
      ('ft² → acre', area(20000000, Unit.foot), '459.1368acre'),
      ('yd² → acre', area(20000000, Unit.yard), '4,132.2314acre'),
      ('mm² → m²', area(20000000, Unit.millimetre), '20m²'),
      ('cm² → m²', area(20000000, Unit.centimetre), '2,000m²'),
      ('in³ → ft³', volume(20000000, Unit.inch), '11,574.07ft³'),
      ('ft³ → yd³', volume(20000000, Unit.foot), '740,740.74yd³'),
      ('mm³ → m³', volume(20000000, Unit.millimetre), '0.02m³'),
      ('cm³ → m³', volume(20000000, Unit.centimetre), '20m³'),
      ('lbs → ton', weight(20000000, Unit.pound), '10,000 ton'),
      ('kg → m tons', weight(20000000, Unit.kilogram), '20,000 m tons'),
    ]) {
      test('one past the limit moves one step, $step: $text', () {
        expect(shown(value), text);
      });
    }

    for (final (steps, value, text) in [
      ('in → ft → yd', inches(300000000, Unit.inch), '8,333,333.33yd'),
      ('in² → ft² → acre', area(5000000000, Unit.inch), '797.1125acre'),
      ('in³ → ft³ → yd³', volume(50000000000, Unit.inch), '1,071,673.53yd³'),
    ]) {
      test('a value still over after one step moves two, $steps: $text', () {
        expect(shown(value), text);
      });
    }

    for (final (unit, value) in [
      ('yd', inches(20000000, Unit.yard)),
      ('m', inches(20000000, Unit.metre)),
      ('ft past the yard', inches(60000000, Unit.foot)),
      ('mm past the metre', inches(20000000000, Unit.millimetre)),
      ('acre', area(20000000, Unit.acre)),
      ('m²', area(20000000, Unit.metre)),
      ('ft² past the acre', area(20000000.0 * 43560, Unit.foot)),
      ('yd³', volume(20000000, Unit.yard)),
      ('m³', volume(20000000, Unit.metre)),
      ('bf', const Volume(20000000 / 12, unit: Unit.boardFoot)),
      ('ton', weight(20000000, Unit.ton)),
      ('m tons', weight(20000000, Unit.metricTon)),
    ]) {
      test('a value over the limit in the largest unit fits none: $unit', () {
        expect(shown(value), 'Too large');
      });
    }

    test('a count and an angle have no larger unit, and the limit itself is '
        'shown', () {
      expect(shown(const Scalar(19999999.99)), '19,999,999.99');
      expect(shown(const Scalar(20000000)), 'Too large');
      expect(shown(const Angle(20000000)), 'Too large');
    });

    test('money has no larger unit and is never Too large: \$24.6M (decision '
        'tree row 473)', () {
      expect(const Money(2460000000).inTheNextLargerUnit, isNull);
      expect(shown(const Money(2460000000)), r'$24.6M');
    });

    for (final (kind, value, text) in [
      ('ft', inches(-20000000, Unit.foot), '-6,666,666.67yd'),
      ('yd', inches(-20000000, Unit.yard), 'Too large'),
      ('ft²', area(-49000000, Unit.foot), '-1,124.8852acre'),
      ('acre', area(-20000000, Unit.acre), 'Too large'),
      ('ft³', volume(-30000000, Unit.foot), '-1,111,111.11yd³'),
      ('mm³', volume(-20000000, Unit.millimetre), '-0.02m³'),
      ('lbs', weight(-20000000, Unit.pound), '-10,000 ton'),
      ('ton', weight(-20000000, Unit.ton), 'Too large'),
    ]) {
      test('a value below zero in $kind moves as the same value above zero '
          'does: $text', () {
        expect(shown(value), text);
      });
    }

    test('the number the screen writes decides, at the unit\'s own rounding: '
        '19,999,999.6mm writes 20,000,000mm and moves, 19,999,999.4mm does '
        'not (decision tree row 424)', () {
      expect(shown(inches(19999999.6, Unit.millimetre)), '20,000m');
      expect(shown(inches(19999999.4, Unit.millimetre)), '19,999,999mm');
    });

    test('the moved value is the same quantity, kept exactly, and a volume '
        'keeps the unit it was first made in (rule 4.15)', () {
      final feet = inches(20000000, Unit.foot);
      final yards = formatter.asOffered(feet) as Length;
      expect(yards.unit, Unit.yard);
      expect(yards.inches.numerator, feet.inches.numerator);
      expect(yards.inches.denominator, feet.inches.denominator);

      final poured = volume(20000000, Unit.foot);
      final moved = formatter.asOffered(poured) as Volume;
      expect(moved.cubicFeet, poured.cubicFeet);
      expect(moved.firstMadeIn, Unit.foot);
    });

    test('an answer that moved goes back to the unit it had before, and one '
        'that did not move stays: 16,000ft² read in acres, and 1,000,000yd³ '
        'made from feet (decision tree row 810)', () {
      final moved = formatter.asLanded(area(49000000, Unit.foot));
      final read = area(16000, Unit.foot).spelledIn(Unit.acre);
      final poured = formatter.asLanded(volume(27000000, Unit.foot));

      expect(formatter.format(moved), '1,124.8852acre');
      expect(formatter.beforeTheMove(moved), area(49000000, Unit.foot));
      expect(formatter.beforeTheMove(read), read);
      expect(formatter.format(poured), '1,000,000yd³');
      expect(formatter.beforeTheMove(poured), poured);
    });

    test('a long ton moves by its own pounds', () {
      const longTons = QuantityFormatter(
        preferences: CalculatorPreferences(
          tonDefinition: TonDefinition.longTon,
        ),
      );
      final moved = longTons.asOffered(weight(22400000, Unit.pound));
      expect(longTons.format(moved), '10,000 ton');
    });
  });

  group('an area in acres keeps four decimals, moved there or not (number '
      'rules of 17 December 2026; decision tree row 331)', () {
    test('49,000,000ft² reads 1,124.8852acre', () {
      expect(shown(area(49000000, Unit.foot)), '1,124.8852acre');
    });

    test('16,000ft² read in acres keeps 0.3673acre, and so does an area at '
        'the limit in ft²: 459.1368acre', () {
      expect(
        formatter.format(area(16000, Unit.foot).spelledIn(Unit.acre)),
        '0.3673acre',
      );
      expect(
        formatter.format(area(19999999, Unit.foot).spelledIn(Unit.acre)),
        '459.1368acre',
      );
    });
  });

  group('QuantityFormatter.beforeTheMove (decision tree row 810; CA-1571)', () {
    const formatter = QuantityFormatter();

    test('an area or a volume picked in feet and inches goes on in ft² or '
        'ft³', () {
      const squareTicks = 4096.0 * 144 * 30000000;
      final area = formatter.beforeTheMove(
        const Area(squareTicks, unit: Unit.acre, firstMadeIn: Unit.yard),
        picked: Unit.footInch,
      );
      expect(area, const Area(squareTicks, firstMadeIn: Unit.yard));

      final volume = formatter.beforeTheMove(
        const Volume(30000000, unit: Unit.yard, firstShownIn: Unit.yard),
        picked: Unit.footInch,
      );
      expect((volume as Volume).unit, Unit.foot);
    });

    test('an acre picked for an area and board feet picked for a volume are '
        'units of theirs', () {
      const squareTicks = 4096.0 * 144 * 43560 * 30000000;
      final area = formatter.beforeTheMove(
        const Area(squareTicks, unit: Unit.metre),
        picked: Unit.acre,
      );
      expect((area as Area).unit, Unit.acre);

      final lumber = formatter.beforeTheMove(
        const Volume(2000000, unit: Unit.yard),
        picked: Unit.boardFoot,
      );
      expect((lumber as Volume).unit, Unit.boardFoot);
    });

    test('an answer that did not move keeps its unit, and an angle, a number '
        'and money have no other', () {
      const metres = Length(64, unit: Unit.metre, firstMadeIn: Unit.centimetre);
      expect(formatter.beforeTheMove(metres), same(metres));
      for (final answer in const [Angle(30), Scalar(30000000), Money(1e12)]) {
        expect(
          formatter.beforeTheMove(answer, picked: Unit.foot),
          same(answer),
        );
      }
    });
  });

  test('a length a rule writes in the unit of its sides is made in that '
      'unit, so the next step never goes back to a unit of one side', () {
    const millimetres = Length(64, unit: Unit.millimetre);
    expect(millimetres.spelledIn(Unit.metre).firstMadeIn, Unit.millimetre);
    expect(millimetres.madeIn(Unit.metre).firstMadeIn, Unit.metre);
    expect(millimetres.madeIn(Unit.metre).unit, Unit.metre);

    final perimeter = const DeterministicRules()
        .answersFor(const {
          'Length': Length(64, unit: Unit.millimetre),
          'Width': Length(6400, unit: Unit.metre),
        })
        .singleWhere((answer) => answer.key == 'Perimeter')
        .value;
    expect((perimeter as Length).firstMadeIn, perimeter.unit);
  });
}
