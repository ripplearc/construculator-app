import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TypedDecimals', () {
    test('countOf counts the digits after the point, without the zeros at '
        'the end', () {
      for (final (digits, count) in [
        ('0.074', 3),
        ('1.50', 1),
        ('1.05', 2),
        ('12', 0),
        ('120', 0),
        ('12.', 0),
        ('12.00', 0),
        ('0.000', 0),
        ('.5', 1),
        ('', 0),
        ('0.12345678', 8),
      ]) {
        expect(TypedDecimals.countOf(digits), count, reason: '"$digits"');
      }
    });

    test('count in the home unit and in no other', () {
      final yards = TypedDecimals(3, unit: Unit.yard);
      expect(yards.countIn(Unit.yard), 3);
      expect(yards.countIn(Unit.foot), 0);
      expect(yards.countIn(null), 0);
    });

    test('decimal feet and feet with inches are one home unit', () {
      for (final home in [Unit.foot, Unit.footInch]) {
        final feet = TypedDecimals(3, unit: home);
        expect(feet.countIn(Unit.foot), 3);
        expect(feet.countIn(Unit.footInch), 3);
        expect(feet.countIn(Unit.inch), 0);
      }
    });

    test('of a value with no unit always count', () {
      expect(TypedDecimals(3).countIn(null), 3);
    });

    test('of an angle count in the spelling it was typed in, and in every '
        'one when it was typed in none', () {
      const degrees = Angle(30.125);
      final grade = degrees.spelledAs(AngleSpelling.grade);
      final typed = TypedDecimals(3, spelling: AngleSpelling.degrees);
      expect(typed.countFor(degrees), 3);
      expect(typed.countFor(grade), 0);
      expect(TypedDecimals(3).countFor(grade), 3);
      expect(typed, isNot(TypedDecimals(3)));
      expect(
        TypedDecimals(3, unit: Unit.yard),
        isNot(TypedDecimals(3, unit: Unit.metre)),
      );
      expect(TypedDecimals(3), isNot(TypedDecimals(2)));
    });

    test('of a value with a unit count in its home unit', () {
      final yards = TypedDecimals(3, unit: Unit.yard);
      expect(yards.countFor(const Volume(91.125, unit: Unit.yard)), 3);
      expect(yards.countFor(const Volume(91.125)), 0);
    });

    test('a new unit takes the place of the home unit, and of no other', () {
      final yards = TypedDecimals(3, unit: Unit.yard);
      expect(
        yards.withUnitChanged(Unit.yard, Unit.metre),
        TypedDecimals(3, unit: Unit.metre),
      );
      expect(yards.withUnitChanged(Unit.foot, Unit.metre), yards);
      expect(
        TypedDecimals(
          3,
          unit: Unit.foot,
        ).withUnitChanged(Unit.footInch, Unit.metre),
        TypedDecimals(3, unit: Unit.metre),
      );
      final degrees = TypedDecimals(3, spelling: AngleSpelling.degrees);
      expect(degrees.withUnitChanged(null, null), degrees);
    });

    test('a count of zero is none, whatever the unit', () {
      expect(TypedDecimals(0, unit: Unit.yard), TypedDecimals.none);
      expect(TypedDecimals(0, unit: Unit.yard).homeUnit, isNull);
    });
  });
}
