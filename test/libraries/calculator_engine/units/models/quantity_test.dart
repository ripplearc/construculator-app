import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Quantity', () {
    group('Length', () {
      test('stores 22ft as 16,896 ticks and reports its dimension', () {
        const length = Length(22 * Length.ticksPerFoot, unit: Unit.foot);
        expect(length.ticks, 16896);
        expect(length.dimension, Dimension.length);
      });

      test('keeps the same ticks when re-spelled in another unit', () {
        const width = Length(
          18 * Length.ticksPerFoot + 8 * Length.ticksPerInch,
          unit: Unit.footInch,
        );
        final inYards = width.spelledIn(Unit.yard);
        expect(inYards.ticks, width.ticks);
        expect(inYards.unit, Unit.yard);
        expect(inYards, isNot(equals(width)));
      });

      test('a computed length keeps its fraction of a tick (C3)', () {
        final computed = Length.computed(14119.5, unit: Unit.foot);
        expect(computed.preciseTicks, 14119.5);
        expect(computed.ticks, 14120);
        expect(Length.computed(14119.4, unit: Unit.foot).ticks, 14119);
        expect(Length.computed(-0.5, unit: Unit.foot).ticks, 0);
        expect(
          Length.computed(2520, unit: Unit.metre),
          const Length(2520, unit: Unit.metre),
        );
        expect(computed.spelledIn(Unit.metre).preciseTicks, 14119.5);
        expect(computed.spelledIn(Unit.metre).unit, Unit.metre);
        expect(const Length(5, unit: Unit.inch).preciseTicks, 5.0);
        expect(computed, isNot(const Length(14120, unit: Unit.foot)));
      });

      test('a computed length is kept to 1/8192 of a tick, a half rounded '
          'away from zero, and a real one never to 0', () {
        expect(
          Length.computed(1 / 3, unit: Unit.inch).preciseTicks,
          2731 / 8192,
        );
        expect(
          Length.computed(2 / 3, unit: Unit.inch).preciseTicks,
          5461 / 8192,
        );
        expect(
          Length.computed(1 / 16384, unit: Unit.inch).inches,
          const Rational(1, 524288),
        );
        expect(
          Length.computed(-1 / 16384, unit: Unit.inch).inches,
          const Rational(-1, 524288),
        );
        const onePart = Rational(1, 524288);
        for (final ticks in [1 / 16385, 1e-20]) {
          final tiny = Length.computed(ticks, unit: Unit.inch);
          expect(tiny.inches, onePart, reason: '$ticks');
          expect(tiny.unroundedTicks, ticks);
          expect(
            Length.computed(-ticks, unit: Unit.inch).inches,
            -onePart,
            reason: '-$ticks',
          );
        }
        expect(Length.computed(0, unit: Unit.inch).inches, Rational.zero);
      });

      test('a real length below 1/32768in is too small to keep, unless it is '
          'still an exact fraction', () {
        const part = 1 / 512;
        for (final (ticks, isTooSmall) in [
          (part, false),
          (-part, false),
          (part * 0.75, true),
          (-part * 0.75, true),
          (1e-20, true),
          (0.0, false),
        ]) {
          expect(
            Length.computed(ticks, unit: Unit.inch).isTooSmallToKeep,
            isTooSmall,
            reason: '$ticks',
          );
        }
        expect(
          const Length.exact(
            Rational(1, 999999999),
            unit: Unit.inch,
          ).isTooSmallToKeep,
          isFalse,
        );
      });

      test('a length too long to count in parts of a tick keeps every digit '
          'its double holds, on both sides of zero', () {
        const longest = Length.maxTicks;
        for (final ticks in [
          longest.toDouble(),
          -longest.toDouble(),
          (1 << 44) + 1 / 256,
          -(1 << 44) - 1 / 256,
          (1 << 44) - 1 / 512,
        ]) {
          expect(
            Length.computed(ticks, unit: Unit.inch).preciseTicks,
            ticks,
            reason: '$ticks',
          );
        }
      });

      test('a computed length says that it was rounded, and a respelling '
          'keeps both marks', () {
        final computed = Length.computed(14119.3, unit: Unit.foot);
        for (final length in [computed, computed.spelledIn(Unit.metre)]) {
          expect(length.isKeptToPartOfATick, isTrue, reason: '${length.unit}');
          expect(length.unroundedTicks, 14119.3, reason: '${length.unit}');
          expect(
            length.cameThroughDoubleMath,
            isTrue,
            reason: '${length.unit}',
          );
        }
        const scaled = Length.exact(
          Rational(12),
          unit: Unit.inch,
          cameThroughDoubleMath: true,
        );
        expect(scaled.spelledIn(Unit.foot).cameThroughDoubleMath, isTrue);
        expect(scaled.spelledIn(Unit.foot).isKeptToPartOfATick, isFalse);
        final typed = Length.exact(const Rational(12), unit: Unit.inch);
        expect(typed.spelledIn(Unit.foot).isKeptToPartOfATick, isFalse);
        expect(typed.spelledIn(Unit.foot).cameThroughDoubleMath, isFalse);
      });

      test('a computed length refuses NaN, infinity and a value past the '
          'tick limit as an assertion', () {
        expect(
          Length.computed(Length.maxTicks.toDouble(), unit: Unit.foot).ticks,
          Length.maxTicks,
        );
        expect(ChainArithmetic.maxTicks, Length.maxTicks);
        for (final ticks in [double.nan, double.infinity, 1e24, -1e16]) {
          expect(
            () => Length.computed(ticks, unit: Unit.foot),
            throwsA(isA<AssertionError>()),
            reason: '$ticks',
          );
        }
      });

      test('is equal to another length with the same ticks and unit', () {
        expect(
          const Length(64, unit: Unit.inch),
          const Length(Length.ticksPerInch, unit: Unit.inch),
        );
      });

      test('refuses a unit that is not a length', () {
        expect(
          () => Length(64, unit: Unit.pound),
          throwsA(isA<AssertionError>()),
        );
      });
    });

    group('Area', () {
      test('reads 22ft × 18ft 8in as 410.67ft²', () {
        const length = Length(22 * Length.ticksPerFoot, unit: Unit.foot);
        const width = Length(
          18 * Length.ticksPerFoot + 8 * Length.ticksPerInch,
          unit: Unit.footInch,
        );
        final area = Area(length.ticks * width.ticks.toDouble());
        expect(area.squareFeet, closeTo(410.67, 0.005));
        expect(area.dimension, Dimension.area);
        expect(area.unit, Unit.foot);
      });

      test('keeps its square ticks when re-spelled in acres', () {
        const area = Area(1);
        expect(
          area.spelledIn(Unit.acre),
          const Area(1, unit: Unit.acre, firstMadeIn: Unit.foot),
        );
      });

      test('a unit tap keeps the unit the area was first made in, and two '
          'areas first made in different units are not equal (row 624)', () {
        final madeInYards = const Area(1, unit: Unit.yard);
        final tapped = madeInYards.spelledIn(Unit.foot);
        expect(madeInYards.firstMadeIn, Unit.yard);
        expect(tapped.unit, Unit.foot);
        expect(tapped.firstMadeIn, Unit.yard);
        expect(tapped, isNot(const Area(1)));
      });

      test('a unit tap keeps the exact area, a third of a square inch', () {
        const third = Rational(1, 3);
        const area = Area(4096 / 3, exactSquareInches: third);
        expect(area.spelledIn(Unit.metre).exactSquareInches, third);
      });

      test('refuses a unit that is neither a length nor acres', () {
        expect(
          () => Area(1, unit: Unit.boardFoot),
          throwsA(isA<AssertionError>()),
        );
      });

      test('refuses the ft-in compound, which cannot be squared', () {
        expect(
          () => Area(1, unit: Unit.footInch),
          throwsA(isA<AssertionError>()),
        );
      });
    });

    group('Volume', () {
      test('counts twelve board feet to the cubic foot', () {
        const volume = Volume(1);
        expect(volume.boardFeet, 12);
        expect(volume.dimension, Dimension.volume);
        expect(volume.unit, Unit.foot);
      });

      test('keeps its cubic feet when re-spelled in board feet', () {
        const volume = Volume(2106);
        expect(
          volume.spelledIn(Unit.boardFoot),
          const Volume(
            2106,
            unit: Unit.boardFoot,
            firstMadeIn: Unit.foot,
            firstShownIn: Unit.foot,
          ),
        );
      });

      test('is first made in its own unit, and a unit tap keeps that unit: '
          'written back, it is the first answer again (rule 4.15)', () {
        const madeInYards = Volume(54, unit: Unit.yard);
        expect(madeInYards.firstMadeIn, Unit.yard);
        final tapped = madeInYards
            .spelledIn(Unit.foot)
            .spelledIn(Unit.boardFoot);
        expect(tapped.unit, Unit.boardFoot);
        expect(tapped.firstMadeIn, Unit.yard);
        expect(tapped, isNot(const Volume(54, unit: Unit.boardFoot)));
        expect(
          const Volume(54, firstMadeIn: Unit.yard, firstShownIn: Unit.foot),
          isNot(const Volume(54)),
        );
        expect(tapped.spelledIn(Unit.yard), madeInYards);
      });

      test('is first shown in the unit an answer lands in, else in its own: '
          '450ft³ lands in yd³ under Imperial and in ft³ under Metric, a '
          'unit tap keeps the unit, and two volumes first shown in different '
          'units are not equal (row 624)', () {
        const made = Volume(450);
        final landed = made.shownAsAnswerUnder(MeasurementSystem.imperial);
        final underMetric = made.shownAsAnswerUnder(MeasurementSystem.metric);
        final tapped = landed.spelledIn(Unit.foot);

        expect(made.firstShownIn, Unit.foot);
        expect(const Volume(27, unit: Unit.yard).firstShownIn, Unit.yard);
        expect(landed.unit, Unit.yard);
        expect(landed.firstMadeIn, Unit.foot);
        expect(landed.firstShownIn, Unit.yard);
        expect(underMetric.firstShownIn, Unit.foot);
        expect(tapped.unit, Unit.foot);
        expect(tapped.firstShownIn, Unit.yard);
        expect(tapped, isNot(made));
        expect(
          tapped.shownAsAnswerUnder(MeasurementSystem.metric).firstShownIn,
          Unit.foot,
        );
      });

      test('a unit tap keeps the exact volume, a third of a cubic foot, and so '
          'does an answer, whether it lands in yd³ or stays in ft³', () {
        const third = Rational(1, 3);
        const small = Volume(1 / 3, exactCubicFeet: third);
        expect(small.spelledIn(Unit.metre).exactCubicFeet, third);
        expect(
          small.shownAsAnswerUnder(MeasurementSystem.imperial).exactCubicFeet,
          third,
        );
        const exact = Rational(100, 3);
        final landed = const Volume(
          100 / 3,
          exactCubicFeet: exact,
        ).shownAsAnswerUnder(MeasurementSystem.imperial);
        expect(landed.unit, Unit.yard);
        expect(landed.exactCubicFeet, exact);
      });

      test('refuses a unit that is neither a length nor board feet', () {
        expect(
          () => Volume(1, unit: Unit.acre),
          throwsA(isA<AssertionError>()),
        );
      });

      test('refuses the ft-in compound, which cannot be cubed', () {
        expect(
          () => Volume(1, unit: Unit.footInch),
          throwsA(isA<AssertionError>()),
        );
      });
    });

    group('Weight', () {
      test('stores 78lbs as 7,800 hundredths of a pound', () {
        const weight = Weight(7800, unit: Unit.pound);
        expect(weight.hundredthsOfPound, 7800);
        expect(weight.dimension, Dimension.weight);
      });

      test('keeps its hundredths of a pound when re-spelled', () {
        const weight = Weight(7800, unit: Unit.pound);
        expect(
          weight.spelledIn(Unit.kilogram),
          const Weight(7800, unit: Unit.kilogram),
        );
      });

      test('refuses a unit that is not a weight', () {
        expect(
          () => Weight(1, unit: Unit.foot),
          throwsA(isA<AssertionError>()),
        );
      });

      test('is written in pounds unless told otherwise', () {
        expect(const Weight(7800).unit, Unit.pound);
      });
    });

    group('Length, kept exactly', () {
      test('a whole number of ticks and the same exact inches are equal', () {
        const fromTicks = Length(2520, unit: Unit.metre);
        const exact = Length.exact(Rational(315, 8), unit: Unit.metre);
        expect(fromTicks, exact);
        expect(fromTicks.inches, const Rational(315, 8));
        expect(exact.ticks, 2520);
      });

      test(
        'a typed decimal foot keeps its value and views the nearest tick',
        () {
          const typed = Length.exact(Rational(5196, 25), unit: Unit.foot);
          expect(typed.inches, const Rational(433, 25) * const Rational(12));
          expect(typed.ticks, 13302);
          expect(typed, isNot(const Length(13302, unit: Unit.foot)));
        },
      );

      test('re-spelling keeps the exact inches', () {
        const typed = Length.exact(Rational(5000, 127), unit: Unit.metre);
        expect(typed.spelledIn(Unit.inch).inches, const Rational(5000, 127));
        expect(typed.spelledIn(Unit.inch).unit, Unit.inch);
      });

      test('a half tick rounds up to the view', () {
        expect(const Length.exact(Rational(1, 128), unit: Unit.inch).ticks, 1);
        expect(const Length.exact(Rational(-1, 128), unit: Unit.inch).ticks, 0);
      });

      test('a length past the tick limit still views its ticks', () {
        const inches = 1199999999999988;
        const typed = Length.exact(Rational(inches), unit: Unit.foot);
        expect(typed.ticks, inches * Length.ticksPerInch);
        expect(
          const Length.exact(Rational(-inches, 4), unit: Unit.inch).ticks,
          -inches ~/ 4 * Length.ticksPerInch,
        );
      });
    });

    group('Angle', () {
      test('holds decimal degrees and equals another of the same size', () {
        final degrees = double.parse('26.57');
        final angle = Angle(degrees);
        expect(angle.degrees, 26.57);
        expect(angle.dimension, Dimension.angle);
        expect(angle, const Angle(26.57));
      });

      test('is written in degrees unless re-spelled, and keeps them', () {
        const angle = Angle(26.57);
        expect(angle.spelling, AngleSpelling.degrees);
        final respelled = angle.spelledAs(AngleSpelling.degreesMinutesSeconds);
        expect(respelled.degrees, 26.57);
        expect(
          respelled,
          const Angle(26.57, spelling: AngleSpelling.degreesMinutesSeconds),
        );
        expect(respelled, isNot(angle));
      });

      test('the Pitch key cycles in/12in, degrees, grade (Section 8)', () {
        const cycle = [
          AngleSpelling.risePerFoot,
          AngleSpelling.degrees,
          AngleSpelling.grade,
          AngleSpelling.risePerFoot,
        ];
        for (var i = 0; i < 3; i++) {
          expect(cycle[i].nextPitchSpelling, cycle[i + 1]);
        }
        expect(
          AngleSpelling.degreesMinutesSeconds.nextPitchSpelling,
          AngleSpelling.grade,
        );
      });
    });

    group('Scalar', () {
      test('holds a bare number and equals another of the same size', () {
        final value = double.parse('78');
        final scalar = Scalar(value);
        expect(scalar.value, 78);
        expect(scalar.dimension, Dimension.scalar);
        expect(scalar, const Scalar(78));
      });

      test('carries its typed decimal exactly and compares by its double', () {
        const typed = Scalar(0.1, exact: Rational(1, 10));
        expect(typed.exact, const Rational(1, 10));
        expect(typed, const Scalar(0.1));
        expect(const Scalar(0.1).exact, isNull);
      });
    });

    test('a switch over the sealed class can name every dimension', () {
      const values = <Quantity>[
        Length(1, unit: Unit.inch),
        Area(1),
        Volume(1),
        Weight(1, unit: Unit.pound),
        Angle(1),
        Scalar(1),
        Money(1),
      ];
      final dimensions = values.map(
        (quantity) => switch (quantity) {
          Length() => Dimension.length,
          Area() => Dimension.area,
          Volume() => Dimension.volume,
          Weight() => Dimension.weight,
          Angle() => Dimension.angle,
          Scalar() => Dimension.scalar,
          Money() => Dimension.money,
        },
      );
      expect(dimensions, Dimension.values);
    });
  });
}
