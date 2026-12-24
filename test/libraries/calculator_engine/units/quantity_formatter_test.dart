import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const squareTicksPerSquareFoot =
      Area.squareTicksPerSquareInch * Area.squareInchesPerSquareFoot;
  const twentyTwoFeet = 22 * Length.ticksPerFoot;
  const widthTicks = 18 * Length.ticksPerFoot + 8 * Length.ticksPerInch;

  group('QuantityFormatter', () {
    group('lengths, as Section 6 spells them', () {
      test('a bare fraction of an inch reads 1/2in, never 0-1/2in (decision '
          'tree row 110)', () {
        expect(formatter.format(const Length(32, unit: Unit.inch)), '1/2in');
        expect(formatter.format(const Length(-32, unit: Unit.inch)), '-1/2in');
        expect(formatter.format(const Length(96, unit: Unit.inch)), '1-1/2in');
        expect(formatter.format(const Length(0, unit: Unit.inch)), '0in');
        expect(
          formatter.format(const Length(32, unit: Unit.footInch)),
          '0ft 0-1/2in',
          reason: 'a compound keeps its whole inches in front of the fraction',
        );
      });

      test('footInchTokens writes a ft-in reading as the trade types it: '
          'whole feet, whole inches, the fraction at the resolution', () {
        expect(
          formatter.footInchTokens(
            Length.computed(1000 / 25.4 * 64, unit: Unit.footInch),
          ),
          const [
            Token(digits: '3', unit: Unit.foot),
            Token(digits: '3', unit: Unit.inch),
            Token(digits: '3', denominator: '8', unit: Unit.inch),
          ],
        );
        expect(
          formatter.footInchTokens(const Length(24 * 64, unit: Unit.footInch)),
          const [
            Token(digits: '2', unit: Unit.foot),
            Token(digits: '0', unit: Unit.inch),
          ],
        );
        expect(
          formatter.footInchTokens(
            Length.computed(11.97 * 64, unit: Unit.footInch),
          ),
          const [
            Token(digits: '1', unit: Unit.foot),
            Token(digits: '0', unit: Unit.inch),
          ],
          reason: 'a fraction that rounds to a whole inch carries up',
        );
      });

      test('tokens reads a conversion chip the way format writes it, '
          'ungrouped: inches as whole and fraction, every other unit as its '
          'number with its power (decision tree row 201)', () {
        final metre = Length.computed(1000 / 25.4 * 64, unit: Unit.inch);
        expect(formatter.format(metre), '39-3/8in');
        expect(formatter.tokens(metre), const [
          Token(digits: '39', unit: Unit.inch),
          Token(digits: '3', denominator: '8', unit: Unit.inch),
        ]);
        const sevenSixteenths = Length(28, unit: Unit.inch);
        expect(formatter.format(sevenSixteenths), '7/16in');
        expect(formatter.tokens(sevenSixteenths), const [
          Token(digits: '7', denominator: '16', unit: Unit.inch),
        ]);
        expect(formatter.tokens(const Length(24 * 64, unit: Unit.inch)), const [
          Token(digits: '24', unit: Unit.inch),
        ]);
        expect(
          formatter.tokens(const Length(22 * 64, unit: Unit.footInch)),
          formatter.footInchTokens(const Length(22 * 64, unit: Unit.footInch)),
        );
        final metres = Length.computed(
          twentyTwoFeet.toDouble(),
          unit: Unit.metre,
        );
        expect(formatter.tokens(metres), const [
          Token(digits: '6.71', unit: Unit.metre),
        ]);
        final millimetres = Length.computed(
          twentyTwoFeet.toDouble(),
          unit: Unit.millimetre,
        );
        expect(formatter.format(millimetres), '6,705.6mm');
        expect(formatter.tokens(millimetres), const [
          Token(digits: '6705.6', unit: Unit.millimetre),
        ]);
        final yards = Area(16000.0 * squareTicksPerSquareFoot, unit: Unit.yard);
        expect(formatter.format(yards), '1,777.78yd²');
        expect(formatter.tokens(yards), const [
          Token(digits: '1777.78', unit: Unit.yard, power: 2),
        ]);
        final acres = Area(16000.0 * squareTicksPerSquareFoot, unit: Unit.acre);
        expect(formatter.format(acres), '0.3673acre');
        expect(formatter.tokens(acres), const [
          Token(digits: '0.3673', unit: Unit.acre),
        ]);
        const tenBoardFeet = Volume(10 / 12, unit: Unit.foot);
        expect(formatter.format(tenBoardFeet), '0.83ft³');
        expect(formatter.tokens(tenBoardFeet), const [
          Token(digits: '0.83', unit: Unit.foot, power: 3),
        ]);
        const asBoardFeet = Volume(10 / 12, unit: Unit.boardFoot);
        expect(formatter.format(asBoardFeet), '10bf');
        expect(formatter.tokens(asBoardFeet), const [
          Token(digits: '10', unit: Unit.boardFoot),
        ]);
        const fivePounds = Weight(500, unit: Unit.ton);
        expect(formatter.format(fivePounds), '0.0025 ton');
        expect(formatter.tokens(fivePounds), const [
          Token(digits: '0.0025', unit: Unit.ton, unitAfterSpace: true),
        ]);
        expect(
          formatter.tokens(const Weight(500000, unit: Unit.pound)),
          const [Token(digits: '5000', unit: Unit.pound)],
          reason: 'only a ton is written after a space',
        );
        expect(formatter.tokens(const Scalar(1.5)), isEmpty);
        expect(formatter.tokens(const Angle(45)), isEmpty);
      });

      test('22ft in feet, inches, yards and metres', () {
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.foot)),
          '22ft',
        );
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.inch)),
          '264in',
        );
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.yard)),
          '7.33yd',
        );
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.metre)),
          '6.71m',
        );
      });

      test('the ft-in compound and millimetres of 264in', () {
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.footInch)),
          '22ft 0in',
        );
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.millimetre)),
          '6,705.6mm',
        );
      });

      test('a computed length is rounded once, at display (C3)', () {
        final diagonal = Length.computed(
          13 * Length.ticksPerFoot * math.sqrt2,
          unit: Unit.foot,
        );
        expect(formatter.format(diagonal), '18.38ft');
        expect(
          formatter.format(const Length(14120, unit: Unit.foot)),
          '18.39ft',
        );
        expect(
          formatter.format(diagonal.spelledIn(Unit.footInch)),
          '18ft 4-5/8in',
        );
        expect(formatter.format(diagonal.spelledIn(Unit.metre)), '5.6m');
        expect(
          formatter.format(Length.computed(1.9, unit: Unit.inch)),
          'Under 1/16in',
        );
        expect(formatter.format(const Length(2, unit: Unit.inch)), '1/16in');
        expect(
          formatter.format(Length.computed(1.9, unit: Unit.footInch)),
          'Under 1/16in',
        );
        expect(
          formatter.format(const Length(2, unit: Unit.footInch)),
          '0ft 0-1/16in',
        );
        expect(
          formatter.format(Length.computed(255.9, unit: Unit.footInch)),
          '0ft 4in',
        );
        expect(formatter.formatStoredLength(diagonal), '220.62in');
      });

      test('18ft 8in as a compound, in inches and in metres', () {
        expect(
          formatter.format(const Length(widthTicks, unit: Unit.footInch)),
          '18ft 8in',
        );
        expect(
          formatter.format(const Length(widthTicks, unit: Unit.inch)),
          '224in',
        );
        expect(
          formatter.format(const Length(widthTicks, unit: Unit.metre)),
          '5.69m',
        );
      });

      test('fractions in inches: 12-1/16in and 0ft 0-7/16in', () {
        expect(
          formatter.format(const Length(772, unit: Unit.inch)),
          '12-1/16in',
        );
        expect(
          formatter.format(const Length(28, unit: Unit.footInch)),
          '0ft 0-7/16in',
        );
      });

      test('reduces the fraction: 12/16 reads 3/4 and 8/16 reads 1/2', () {
        expect(formatter.format(const Length(560, unit: Unit.inch)), '8-3/4in');
        expect(
          formatter.format(const Length(96, unit: Unit.footInch)),
          '0ft 1-1/2in',
        );
      });

      test('a remainder that rounds up to a whole inch carries', () {
        expect(formatter.format(const Length(63, unit: Unit.inch)), '1in');
        expect(
          formatter.format(const Length(767, unit: Unit.footInch)),
          '1ft 0in',
        );
      });

      test('the feet of a compound are grouped: 4,368ft 0in (CA-1644)', () {
        expect(
          formatter.format(
            const Length(4368 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
          '4,368ft 0in',
        );
      });

      test('inches group their thousands as a result and not as an entry', () {
        const length = Length(200 * Length.ticksPerFoot, unit: Unit.inch);
        expect(formatter.format(length), '2,400in');
        expect(formatter.format(length, groupThousands: false), '2400in');
      });

      test('centimetres keep two decimals', () {
        expect(
          formatter.format(const Length(twentyTwoFeet, unit: Unit.centimetre)),
          '670.56cm',
        );
      });

      test('a negative length carries one sign in front', () {
        expect(
          formatter.format(const Length(-772, unit: Unit.inch)),
          '-12-1/16in',
        );
        expect(
          formatter.format(const Length(-widthTicks, unit: Unit.footInch)),
          '-18ft 8in',
        );
        expect(formatter.format(const Length(-768, unit: Unit.foot)), '-1ft');
      });
    });

    group('CA-1190: a typed length is rendered from its exact value', () {
      test('a typed length near the limit renders in metres and the '
          'conversions instead of throwing', () {
        const huge = Length.exact(Rational(100000000000001), unit: Unit.inch);
        expect(
          formatter.format(huge.spelledIn(Unit.metre)),
          '2,540,000,000,000m',
        );
        expect(
          const UnitConverter()
              .offersFor(huge, system: MeasurementSystem.imperial)
              .map(formatter.format),
          ['8,333,333,333,330ft 5in', '2,540,000,000,000,000mm'],
        );
        expect(
          formatter.format(huge.spelledIn(Unit.inch)),
          '100,000,000,000,000in',
        );
      });

      const decimalFeet = Length.exact(Rational(5196, 25), unit: Unit.foot);

      test('17.32 ft reads 17.32ft, and 17ft 3-13/16in as a compound', () {
        expect(formatter.format(decimalFeet), '17.32ft');
        expect(
          formatter.format(decimalFeet.spelledIn(Unit.footInch)),
          '17ft 3-13/16in',
        );
        expect(
          formatter.format(decimalFeet.spelledIn(Unit.inch)),
          '207-13/16in',
        );
      });

      test('a metre typed exactly reads 1m, 100cm and 1,000mm', () {
        const metre = Length.exact(Rational(5000, 127), unit: Unit.metre);
        expect(formatter.format(metre), '1m');
        expect(formatter.format(metre.spelledIn(Unit.centimetre)), '100cm');
        expect(formatter.format(metre.spelledIn(Unit.millimetre)), '1,000mm');
      });

      test('a stored size keeps its typed decimal inch', () {
        const sheet = Length.exact(Rational(1181, 25), unit: Unit.inch);
        expect(formatter.formatStoredLength(sheet), '47.24in');
      });

      test('a negative exact length carries one sign in front', () {
        expect(
          formatter.format(
            const Length.exact(Rational(-5196, 25), unit: Unit.footInch),
          ),
          '-17ft 3-13/16in',
        );
        expect(
          formatter.format(
            const Length.exact(Rational(-433, 25), unit: Unit.inch),
          ),
          '-17-5/16in',
        );
      });

      test('a negative length smaller than the first step is written in '
          'words, never as -0', () {
        const tiny = Rational(-1, 128);
        expect(
          formatter.format(const Length.exact(tiny, unit: Unit.inch)),
          'Below zero',
        );
        expect(
          formatter.format(const Length.exact(tiny, unit: Unit.footInch)),
          'Below zero',
        );
        expect(
          formatter.format(Length.computed(-0.9, unit: Unit.footInch)),
          'Below zero',
        );
        const firstStep = Rational(-1, 16);
        expect(
          formatter.format(const Length.exact(firstStep, unit: Unit.inch)),
          '-1/16in',
        );
        expect(
          formatter.format(const Length.exact(firstStep, unit: Unit.footInch)),
          '-0ft 0-1/16in',
        );
      });
    });

    group('a fraction near the limit renders without overflowing', () {
      const lastExact = Rational.maxMagnitude - 1;
      const aboutOneInch = Length.exact(
        Rational(lastExact, lastExact - 2),
        unit: Unit.footInch,
      );

      test('the feet are split off without a Rational quotient', () {
        expect(formatter.format(aboutOneInch), '0ft 1in');
        expect(
          formatter.format(
            const Length.exact(Rational(1, lastExact), unit: Unit.footInch),
          ),
          'Under 1/16in',
        );
        expect(formatter.footInchTokens(aboutOneInch), const [
          Token(digits: '0', unit: Unit.foot),
          Token(digits: '1', unit: Unit.inch),
        ]);
      });

      test('the fraction step is read without a Rational product', () {
        expect(
          formatter.format(
            const Length.exact(
              Rational(lastExact - 4, lastExact - 2),
              unit: Unit.inch,
            ),
          ),
          '1in',
        );
      });
    });

    group('CA-1236: a real value under the rounding reads in words', () {
      const tick = Length(1, unit: Unit.footInch);
      const minusTick = Length(-1, unit: Unit.footInch);

      test('Example 2: a compound is Under 1/16in, or Below zero', () {
        expect(formatter.format(tick), 'Under 1/16in');
        expect(formatter.format(minusTick), 'Below zero');
        expect(
          formatter.format(const Length(0, unit: Unit.footInch)),
          '0ft 0in',
        );
        expect(
          formatter.format(const Length(-2, unit: Unit.footInch)),
          '-0ft 0-1/16in',
        );
      });

      test('inches alike, and the step follows the fraction setting', () {
        expect(
          formatter.format(const Length(1, unit: Unit.inch)),
          'Under 1/16in',
        );
        expect(
          formatter.format(const Length(-1, unit: Unit.inch)),
          'Below zero',
        );
        expect(formatter.format(const Length(0, unit: Unit.inch)), '0in');
        const sixtyFourths = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.sixtyFourth,
          ),
        );
        const quarterTick = Length.exact(Rational(1, 256), unit: Unit.footInch);
        expect(sixtyFourths.format(quarterTick), 'Under 1/64in');
        expect(sixtyFourths.format(tick), '0ft 0-1/64in');
      });

      test('a decimal length names the smallest step its unit shows', () {
        for (final unit in [
          Unit.foot,
          Unit.yard,
          Unit.metre,
          Unit.centimetre,
          Unit.millimetre,
        ]) {
          Length tenThousandths(Rational count) => Length.exact(
            unit.inchesPer * const Rational(1, 10000) * count,
            unit: unit,
          );
          final written = unit.suffix;
          for (final (count, text) in [
            (const Rational(4, 10), 'Under 0.0001$written'),
            (const Rational(1, 2), '0.0001$written'),
            (const Rational(1), '0.0001$written'),
            (const Rational(-4, 10), 'Below zero'),
            (const Rational(-1), '-0.0001$written'),
            (const Rational(0), '0$written'),
          ]) {
            expect(
              formatter.format(tenThousandths(count)),
              text,
              reason: '$unit × $count',
            );
          }
        }
      });

      test('the words of a metre are the same at every decimals setting, '
          'because a length below 0.1m keeps two significant digits', () {
        String metres(MetreDisplay display, Rational millimetres) =>
            QuantityFormatter(
              preferences: CalculatorPreferences(metreDisplay: display),
            ).format(
              Length.exact(
                millimetres * Unit.millimetre.inchesPer,
                unit: Unit.metre,
              ),
            );
        for (final display in MetreDisplay.values) {
          for (final (millimetres, text) in [
            (const Rational(40), '0.04m'),
            (const Rational(7, 10), '0.0007m'),
            (const Rational(4, 100), 'Under 0.0001m'),
            (const Rational(-4, 100), 'Below zero'),
          ]) {
            expect(metres(display, millimetres), text, reason: display.name);
          }
        }
      });

      test('Example 3: an area and a volume, in every unit', () {
        const eighthSquared = Area(64, unit: Unit.foot);
        expect(formatter.format(eighthSquared), '0.0001ft²');
        expect(
          formatter.format(const Area(16, unit: Unit.foot)),
          'Under 0.0001ft²',
        );
        expect(
          formatter.format(const Area(-64, unit: Unit.metre)),
          'Below zero',
        );
        expect(
          formatter.format(eighthSquared.spelledIn(Unit.acre)),
          'Under 0.0001acre',
        );
        expect(formatter.format(const Area(0, unit: Unit.foot)), '0ft²');
        expect(formatter.format(const Volume(4e-5)), 'Under 0.0001ft³');
        expect(
          formatter.format(const Volume(-4e-5, unit: Unit.yard)),
          'Below zero',
        );
        expect(
          formatter.format(const Volume(4e-6, unit: Unit.boardFoot)),
          'Under 0.0001bf',
        );
        expect(formatter.format(const Volume(0)), '0ft³');
      });

      test('B5: a weight reads the same way, in every unit', () {
        const thousandthOfAPound = Weight(0.1, unit: Unit.pound);
        const hairOfAPound = Weight(0.004, unit: Unit.pound);
        expect(formatter.format(thousandthOfAPound), '0.001lbs');
        expect(
          formatter.format(const Weight(-0.1, unit: Unit.pound)),
          '-0.001lbs',
        );
        expect(formatter.format(hairOfAPound), 'Under 0.0001lbs');
        expect(
          formatter.format(const Weight(-0.004, unit: Unit.pound)),
          'Below zero',
        );
        expect(formatter.format(const Weight(0, unit: Unit.pound)), '0lbs');
        expect(
          formatter.format(const Weight(200, unit: Unit.ton)),
          '0.001 ton',
        );
        expect(
          formatter.format(const Weight(8, unit: Unit.ton)),
          'Under 0.0001 ton',
          reason: 'the unit after a number is always ton, never tons',
        );
        expect(formatter.format(const Weight(0, unit: Unit.ton)), '0 ton');
        expect(
          formatter.format(hairOfAPound.spelledIn(Unit.kilogram)),
          'Under 0.0001kg',
        );
        expect(
          formatter.format(const Weight(-8, unit: Unit.metricTon)),
          'Below zero',
        );
      });
    });

    group('CA-1236: the largest number a value shows', () {
      test('19,999,999.99 is shown, 20,000,000 is Too large', () {
        expect(formatter.isTooLarge(const Scalar(19999999.99)), isFalse);
        expect(formatter.isTooLarge(const Scalar(20000000)), isTrue);
        expect(formatter.isTooLarge(const Scalar(-20000000)), isTrue);
        expect(formatter.isTooLarge(const Scalar(19999999.98 + 0.01)), isFalse);
        expect(formatter.isTooLarge(const Scalar(double.infinity)), isTrue);
      });

      test('a very large negative value is too large before it is written, '
          'whatever its kind', () {
        expect(formatter.isTooLarge(const Scalar(-1e40)), isTrue);
        expect(
          formatter.isTooLarge(const Length(-(1 << 53), unit: Unit.foot)),
          isTrue,
        );
        expect(formatter.isTooLarge(const Area(-1e40)), isTrue);
        expect(formatter.isTooLarge(const Volume(-1e40)), isTrue);
        expect(formatter.isTooLarge(const Weight(-1e40)), isTrue);
        expect(formatter.isTooLarge(const Angle(-1e40)), isTrue);
        expect(
          formatter.isTooLarge(const Volume(-1e40, unit: Unit.yard)),
          isTrue,
        );
        expect(
          formatter.isTooLarge(const Weight(-1e40, unit: Unit.ton)),
          isTrue,
        );
        for (final infinite in [
          const Area(double.infinity),
          const Volume(double.infinity),
          const Weight(double.infinity),
          const Angle(double.negativeInfinity),
        ]) {
          expect(formatter.isTooLarge(infinite), isTrue, reason: '$infinite');
        }
      });

      test('in the unit the value is written in', () {
        const feet = 20000000 * Length.ticksPerFoot;
        expect(
          formatter.isTooLarge(const Length(feet, unit: Unit.foot)),
          isTrue,
        );
        expect(
          formatter.isTooLarge(const Length(feet, unit: Unit.footInch)),
          isTrue,
        );
        expect(
          formatter.isTooLarge(
            const Length(feet - Length.ticksPerFoot, unit: Unit.footInch),
          ),
          isFalse,
        );
        expect(
          formatter.isTooLarge(const Length(feet, unit: Unit.yard)),
          isFalse,
        );
        expect(
          formatter.isTooLarge(
            const Area(2e7 * squareTicksPerSquareFoot, unit: Unit.foot),
          ),
          isTrue,
        );
        expect(
          formatter.isTooLarge(
            const Area(2e7 * squareTicksPerSquareFoot, unit: Unit.yard),
          ),
          isFalse,
        );
        expect(
          formatter.isTooLarge(
            const Area(2e7 * squareTicksPerSquareFoot, unit: Unit.acre),
          ),
          isFalse,
        );
        expect(formatter.isTooLarge(const Volume(2e7)), isTrue);
        expect(
          formatter.isTooLarge(const Volume(2e7, unit: Unit.yard)),
          isFalse,
        );
        expect(
          formatter.isTooLarge(const Volume(2e6, unit: Unit.boardFoot)),
          isTrue,
        );
        expect(formatter.isTooLarge(const Weight(2e9)), isTrue);
        expect(
          formatter.isTooLarge(const Weight(2e9, unit: Unit.ton)),
          isFalse,
        );
        expect(formatter.isTooLarge(const Angle(2e7)), isTrue);
        expect(formatter.isTooLarge(const Angle(19999999)), isFalse);
      });

      test('on the number the formatter writes, at its own rounding', () {
        Length typed(String number, Unit unit) {
          final value = Rational.tryParse(number);
          if (value == null) throw StateError('$number is not a number');
          return Length.exact(value * unit.inchesPer, unit: unit);
        }

        final millimetres = typed('19999999.996', Unit.millimetre);
        expect(formatter.format(millimetres), '20,000,000mm');
        expect(formatter.isTooLarge(millimetres), isTrue);
        const inches = Length(19999999 * 64 + 63, unit: Unit.inch);
        expect(formatter.format(inches), '20,000,000in');
        expect(formatter.isTooLarge(inches), isTrue);
        const halfInch = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.half,
          ),
        );
        const feetInches = Length(
          19999999 * Length.ticksPerFoot + 11 * 64 + 48,
          unit: Unit.footInch,
        );
        expect(halfInch.format(feetInches), '20,000,000ft 0in');
        expect(halfInch.isTooLarge(feetInches), isTrue);
        expect(formatter.isTooLarge(feetInches), isFalse);
        const oneDecimal = QuantityFormatter(
          preferences: CalculatorPreferences(
            metreDisplay: MetreDisplay.oneDecimal,
          ),
        );
        final metres = typed('19999999.96', Unit.metre);
        expect(oneDecimal.isTooLarge(metres), isTrue);
        expect(formatter.isTooLarge(metres), isFalse);
        final justUnder = typed(
          '239999999.95',
          Unit.inch,
        ).spelledIn(Unit.footInch);
        expect(formatter.format(justUnder), '19,999,999ft 11-15/16in');
        expect(formatter.isTooLarge(justUnder), isFalse);
        expect(formatter.format(const Scalar(-19999999.994)), '-19,999,999.99');
        expect(formatter.isTooLarge(const Scalar(-19999999.994)), isFalse);
        expect(formatter.isTooLarge(const Scalar(-19999999.995)), isTrue);
      });

      test('a value past 2⁶³ is too large though its text is not', () {
        expect(formatter.isTooLarge(const Area(1e40)), isTrue);
        expect(formatter.isTooLarge(const Scalar(1e22)), isTrue);
        expect(formatter.isTooLarge(const Scalar(double.nan)), isTrue);
      });
    });

    group('the unit an answer lands in, which its limit is judged in', () {
      const metric = QuantityFormatter(
        preferences: CalculatorPreferences(system: MeasurementSystem.metric),
      );

      test('a volume in feet of 27ft³ or more is in cubic yards under '
          'Imperial, one below it and any under Metric stay in feet (row 589 '
          'Case 4)', () {
        String landed(
          double cubicFeet, [
          QuantityFormatter reader = formatter,
        ]) => reader.format(reader.asLanded(Volume(cubicFeet)));

        expect(landed(27), '1yd³');
        expect(landed(26.99), '26.99ft³');
        expect(landed(-27), '-27ft³');
        expect(landed(27, metric), '27ft³');
      });

      test('a volume in another unit and any other kind keep their unit', () {
        for (final value in const <Quantity>[
          Volume(5400, unit: Unit.metre),
          Volume(5400, unit: Unit.boardFoot),
          Area(1e12),
          Length(1000000, unit: Unit.foot),
          Weight(10000),
          Scalar(5400),
          Money(540000),
        ]) {
          expect(formatter.asLanded(value), value);
        }
      });

      test('27,000,000ft³ is above the limit as written and inside it as it '
          'lands', () {
        const volume = Volume(27000000);
        expect(formatter.isTooLarge(volume), isTrue);
        expect(formatter.isTooLarge(formatter.asLanded(volume)), isFalse);
      });

      test('a sum of money is never Too large: it takes the short form (row '
          '473)', () {
        const cost = Money(2460000000);
        expect(formatter.format(cost), r'$24.6M');
        expect(formatter.isTooLarge(cost), isFalse);
        expect(formatter.isTooLarge(const Money(1e15)), isFalse);
      });
    });

    test('a value is written in full when a number other than 0 can be read: '
        'a true zero, "Under" and "Below zero" are not', () {
      for (final (value, isWritten) in const <(Quantity, bool)>[
        (Length(20, unit: Unit.footInch), true),
        (Length(-20, unit: Unit.footInch), true),
        (Length(0, unit: Unit.footInch), false),
        (Weight(0.01, unit: Unit.kilogram), false),
        (Weight(-0.01, unit: Unit.kilogram), false),
        (Weight(1, unit: Unit.kilogram), true),
        (Money(0), false),
        (Money(0.2), false),
        (Money(-0.2), false),
        (Money(4), true),
        (Angle(0.0000004), false),
        (Angle(-0.5), true),
        (Scalar(0), false),
        (Scalar(0.000001), true),
        (Scalar(-0.000001), true),
        (Scalar(0.0000009), false),
      ]) {
        expect(
          formatter.isWrittenInFull(value),
          isWritten,
          reason: formatter.format(value),
        );
      }
    });

    group('fractional resolution, one row per setting', () {
      const tenInchesOverThree = Length(213, unit: Unit.footInch);

      test('10in ÷ 3 at every step from 1/2 to 1/64', () {
        const expected = {
          FractionResolution.half: '0ft 3-1/2in',
          FractionResolution.quarter: '0ft 3-1/4in',
          FractionResolution.eighth: '0ft 3-3/8in',
          FractionResolution.sixteenth: '0ft 3-5/16in',
          FractionResolution.thirtySecond: '0ft 3-11/32in',
          FractionResolution.sixtyFourth: '0ft 3-21/64in',
        };
        for (final entry in expected.entries) {
          final rendered = QuantityFormatter(
            preferences: CalculatorPreferences(fractionResolution: entry.key),
          ).format(tenInchesOverThree);
          expect(rendered, entry.value, reason: entry.key.name);
        }
      });
    });

    group('metre display, one row per setting', () {
      test('22ft in metres at 0.0, 0.00 and 0.000', () {
        const expected = {
          MetreDisplay.oneDecimal: '6.7m',
          MetreDisplay.twoDecimals: '6.71m',
          MetreDisplay.threeDecimals: '6.706m',
        };
        for (final entry in expected.entries) {
          final rendered = QuantityFormatter(
            preferences: CalculatorPreferences(metreDisplay: entry.key),
          ).format(const Length(twentyTwoFeet, unit: Unit.metre));
          expect(rendered, entry.value, reason: entry.key.name);
        }
      });
    });

    group('R3 (decision C6): the length as written', () {
      Length inchesOf(int numerator, int denominator) =>
          Length.exact(Rational(numerator, denominator), unit: Unit.inch);
      Length metresOf(int tenThousandths) =>
          Length.exact(Rational(tenThousandths, 254), unit: Unit.metre);

      test('inches and feet and inches round to the fractional resolution, '
          'a half step up and away from zero, as format writes them', () {
        expect(
          formatter.lengthAsWritten(inchesOf(48 * 64 + 1, 64)),
          inchesOf(48, 1),
        );
        expect(
          formatter.lengthAsWritten(inchesOf(48 * 32 + 1, 32)),
          inchesOf(48 * 16 + 1, 16),
        );
        expect(
          formatter.lengthAsWritten(inchesOf(-(3 * 32 + 1), 32)),
          inchesOf(-(3 * 16 + 1), 16),
        );
        expect(formatter.format(inchesOf(-(3 * 32 + 1), 32)), '-3-1/16in');
        const halves = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.half,
          ),
        );
        expect(
          halves.lengthAsWritten(inchesOf(3 * 4 + 1, 4)),
          inchesOf(3 * 2 + 1, 2),
        );
        expect(
          halves.lengthAsWritten(inchesOf(3 * 16 + 3, 16)),
          inchesOf(3, 1),
        );
        final pastATick = Length.exact(
          const Rational(80 * 12 * 64 + 1, 64),
          unit: Unit.footInch,
        );
        expect(
          formatter.lengthAsWritten(pastATick),
          const Length.exact(Rational(80 * 12), unit: Unit.footInch),
        );
        const sixtyFourths = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.sixtyFourth,
          ),
        );
        expect(sixtyFourths.lengthAsWritten(pastATick), pastATick);
      });

      test('metres keep the decimals of the setting, every other unit two, '
          'and a length below 1 those that show two significant digits', () {
        expect(formatter.lengthAsWritten(metresOf(240049)), metresOf(240000));
        expect(formatter.lengthAsWritten(metresOf(240050)), metresOf(240100));
        const oneDecimal = QuantityFormatter(
          preferences: CalculatorPreferences(
            metreDisplay: MetreDisplay.oneDecimal,
          ),
        );
        expect(oneDecimal.lengthAsWritten(metresOf(240500)), metresOf(241000));
        const threeDecimals = QuantityFormatter(
          preferences: CalculatorPreferences(
            metreDisplay: MetreDisplay.threeDecimals,
          ),
        );
        expect(
          threeDecimals.lengthAsWritten(metresOf(240049)),
          metresOf(240050),
        );
        expect(
          formatter.lengthAsWritten(
            Length.exact(
              const Rational(480005 * 5, 127000),
              unit: Unit.millimetre,
            ),
          ),
          Length.exact(const Rational(48001 * 5, 12700), unit: Unit.millimetre),
        );
        expect(
          formatter.lengthAsWritten(
            Length.exact(
              const Rational(480004 * 5, 127000),
              unit: Unit.millimetre,
            ),
          ),
          Length.exact(const Rational(480 * 5, 127), unit: Unit.millimetre),
        );
        expect(formatter.lengthAsWritten(metresOf(744)), metresOf(740));
        expect(
          formatter.lengthAsWritten(
            Length.exact(const Rational(833 * 12, 10000), unit: Unit.foot),
          ),
          Length.exact(const Rational(83 * 12, 1000), unit: Unit.foot),
        );
        expect(
          formatter.lengthAsWritten(
            Length.exact(const Rational(80005 * 12, 1000), unit: Unit.foot),
          ),
          Length.exact(const Rational(8001 * 12, 100), unit: Unit.foot),
        );
        expect(
          formatter.lengthAsWritten(
            Length.exact(const Rational(30004 * 36, 1000), unit: Unit.yard),
          ),
          Length.exact(const Rational(30 * 36), unit: Unit.yard),
        );
        expect(
          formatter.lengthAsWritten(
            Length.exact(
              const Rational(480004 * 50, 1000 * 127),
              unit: Unit.centimetre,
            ),
          ),
          Length.exact(const Rational(480 * 50, 127), unit: Unit.centimetre),
        );
      });

      test('the written length keeps its unit and writes the same text', () {
        for (final length in [
          Length.exact(
            const Rational(800049999999999, 10000000000000) * Rational(12),
            unit: Unit.foot,
          ),
          inchesOf(48 * 64 + 1, 64),
          metresOf(240049),
          metresOf(240050),
          Length.exact(const Rational(80005 * 12, 1000), unit: Unit.foot),
          Length.exact(
            const Rational(80 * 12 * 64 + 1, 64),
            unit: Unit.footInch,
          ),
        ]) {
          final written = formatter.lengthAsWritten(length);
          expect(written.unit, length.unit);
          expect(formatter.format(written), formatter.format(length));
        }
      });

      test('a length kept too finely to divide into steps is returned as it '
          'is', () {
        final fine = inchesOf((1 << 53) - 1, (1 << 53) - 3);
        expect(
          () => fine.inches / const Rational(1, 16),
          throwsA(isA<RationalOverflow>()),
        );
        expect(formatter.lengthAsWritten(fine), same(fine));
      });
    });

    group('areas', () {
      const lot = Area(16000.0 * squareTicksPerSquareFoot);

      test('410.67ft² from 22ft × 18ft 8in', () {
        expect(
          formatter.format(const Area(twentyTwoFeet * widthTicks * 1.0)),
          '410.67ft²',
        );
      });

      test('16,000ft² and its offered spellings', () {
        expect(formatter.format(lot), '16,000ft²');
        expect(formatter.format(lot.spelledIn(Unit.yard)), '1,777.78yd²');
        expect(formatter.format(lot.spelledIn(Unit.inch)), '2,304,000in²');
        expect(formatter.format(lot.spelledIn(Unit.metre)), '1,486.45m²');
        expect(formatter.format(lot.spelledIn(Unit.acre)), '0.3673acre');
      });

      test('a small area shows two significant digits in a big unit', () {
        const twoSquareInches = Area(
          2.0 * Area.squareTicksPerSquareInch,
          unit: Unit.inch,
        );
        expect(formatter.format(twoSquareInches), '2in²');
        expect(
          formatter.format(twoSquareInches.spelledIn(Unit.yard)),
          '0.0015yd²',
        );
      });
    });

    group('volumes', () {
      test(
        '136.88ft³, and the same volume in yards, metres and board feet',
        () {
          const volume = Volume(136.8833333);
          expect(formatter.format(volume), '136.88ft³');
          expect(formatter.format(volume.spelledIn(Unit.yard)), '5.07yd³');
          expect(formatter.format(volume.spelledIn(Unit.metre)), '3.88m³');
          expect(
            formatter.format(volume.spelledIn(Unit.boardFoot)),
            '1,642.6bf',
          );
        },
      );

      test('2,106ft³ groups its thousands', () {
        expect(formatter.format(const Volume(2106)), '2,106ft³');
      });
    });

    group('money (Section 9, "Cost"; decision tree rows 473 and 590)', () {
      test('a sum always has two decimals and grouped thousands: '
          '\$196,800.00, \$0.18, \$0.00, and -\$5.50 below zero', () {
        expect(formatter.format(const Money(19680000)), '\$196,800.00');
        expect(formatter.format(const Money(18)), '\$0.18');
        expect(formatter.format(const Money(0)), '\$0.00');
        expect(formatter.format(const Money(-550)), '-\$5.50');
        expect(
          formatter.format(const Money(19680000), groupThousands: false),
          '\$196800.00',
        );
      });

      test('cents are rounded half up at display: 2,306.5 cents read '
          '\$23.07, and the limit itself is written in full', () {
        expect(formatter.format(const Money(2306.5)), '\$23.07');
        expect(formatter.format(const Money(2306.4999)), '\$23.06');
        expect(formatter.format(const Money(1999999999)), '\$19,999,999.99');
      });

      test('above \$19,999,999.99 a sum is written in millions with one '
          'decimal, and from 1,000M in billions, half up (row 473)', () {
        expect(formatter.format(const Money(2460000000)), '\$24.6M');
        expect(formatter.format(const Money(2000000000)), '\$20.0M');
        expect(formatter.format(const Money(2465000000)), '\$24.7M');
        expect(formatter.format(const Money(99994999999)), '\$999.9M');
        expect(formatter.format(const Money(99999999999)), '\$1.0B');
        expect(formatter.format(const Money(100000000000)), '\$1.0B');
        expect(formatter.format(const Money(123456789012)), '\$1.2B');
        expect(formatter.format(const Money(-2460000000)), '-\$24.6M');
      });

      test('a sum the cents round to \$19,999,999.99 is written in full, as '
          'the shown amount decides, and one that rounds above it is short '
          '(row 473: "At 19,999,999.99 or less the normal chip shows")', () {
        expect(formatter.format(const Money(1999999999.4)), '\$19,999,999.99');
        expect(
          QuantityFormatter.isShortForm(const Money(1999999999.4)),
          isFalse,
        );
        expect(formatter.format(const Money(1999999999.5)), '\$20.0M');
        expect(
          QuantityFormatter.isShortForm(const Money(1999999999.5)),
          isTrue,
        );
        expect(QuantityFormatter.isShortForm(const Money(-2460000000)), isTrue);
      });

      test('a sum above zero and under half a cent reads "<\$0.01", never '
          '\$0.00 (rule 4.15: "a cost above zero and under one cent reads '
          'Cost: <\$0.01"; decision tree row 340); half a cent is \$0.01 '
          'and nothing above zero reads \$0.00 (row 467)', () {
        expect(formatter.format(const Money(0.13)), '<\$0.01');
        expect(formatter.format(const Money(0.4999)), '<\$0.01');
        expect(formatter.format(const Money(0.5)), '\$0.01');
        expect(formatter.format(const Money(0)), '\$0.00');
      });

      test('a sum below zero that rounds to no cent reads "Below zero", '
          'never \$0.00 and never "-<\$0.01" (decision tree row 678)', () {
        expect(formatter.format(const Money(-0.3)), 'Below zero');
        expect(formatter.format(const Money(-0.4999)), 'Below zero');
        expect(formatter.format(const Money(-0.5)), '-\$0.01');
        expect(formatter.format(const Money(-0.0)), '\$0.00');
      });

      test('a sum past 1e21 dollars is still the short form in plain digits, '
          'never scientific (Section 5, "Too large")', () {
        expect(formatter.format(const Money(1.5e23)), '\$1,500,000,000,000.0B');
        expect(
          formatter.format(const Money(1.234e34)),
          '\$123,400,000,000,000,000,000,000.0B',
        );
        expect(
          formatter.format(const Money(-1.5e23)),
          '-\$1,500,000,000,000.0B',
        );
      });

      test('a price under a cent keeps up to four decimals with trailing '
          'zeros dropped and two always kept: \$0.004/ft², \$0.0125/ft², '
          '\$6.50/ft² (decision tree rows 593 and 679)', () {
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.squareFoot, dollars: 0.004),
          ),
          '\$0.004/ft²',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.squareFoot, dollars: 0.0125),
          ),
          '\$0.0125/ft²',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.squareFoot, dollars: 0.00004),
          ),
          '\$0.00/ft²',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.squareFoot, dollars: 6.5),
          ),
          '\$6.50/ft²',
        );
      });

      test('a rate reads as dollars per basis with two decimals: '
          '\$12.30/ft², \$14.50/sheet, \$412.00/1,000bf (rows 233, 590)', () {
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
          ),
          '\$12.30/ft²',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.sheet, dollars: 14.5),
          ),
          '\$14.50/sheet',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.thousandBoardFeet, dollars: 412),
          ),
          '\$412.00/1,000bf',
        );
        expect(
          formatter.formatRate(
            const CostRate(unit: RateUnit.cubicYard, dollars: 1500),
          ),
          '\$1,500.00/yd³',
        );
      });

      test('a waste factor reads as a plain percent: 0%, 7%, 12.5% '
          '(rows 233 and 235)', () {
        expect(formatter.formatWaste(0), '0%');
        expect(formatter.formatWaste(7), '7%');
        expect(formatter.formatWaste(12.5), '12.5%');
        expect(formatter.formatWaste(1000), '1000%');
      });

      test('money has no tokens to type and no units to offer', () {
        expect(formatter.tokens(const Money(100)), isEmpty);
        expect(
          const UnitConverter().offersFor(
            const Money(100),
            system: MeasurementSystem.imperial,
          ),
          isEmpty,
        );
      });
    });

    group('weights', () {
      const seventyEightPounds = Weight(7800, unit: Unit.pound);

      test('78lbs and its offered spellings', () {
        expect(formatter.format(seventyEightPounds), '78lbs');
        expect(
          formatter.format(seventyEightPounds.spelledIn(Unit.kilogram)),
          '35.38kg',
        );
        expect(
          formatter.format(seventyEightPounds.spelledIn(Unit.ton)),
          '0.039 ton',
        );
      });

      test('a metric ton takes its space and no plural', () {
        expect(
          formatter.format(const Weight(12 * 220462.262, unit: Unit.metricTon)),
          '12 m ton',
        );
      });

      test('6.5lbs after 78lbs ÷ 12', () {
        expect(formatter.format(const Weight(650, unit: Unit.pound)), '6.5lbs');
      });
    });

    group('pounds per ton, one row per setting', () {
      test('re-renders 22.28 ton as 19.89 ton without changing the weight', () {
        const weight = Weight(22.28 * 2000 * 100, unit: Unit.ton);
        const expected = {
          TonDefinition.shortTon: '22.28 ton',
          TonDefinition.longTon: '19.89 ton',
        };
        for (final entry in expected.entries) {
          final rendered = QuantityFormatter(
            preferences: CalculatorPreferences(tonDefinition: entry.key),
          ).format(weight);
          expect(rendered, entry.value, reason: entry.key.name);
        }
      });
    });

    group('angles and scalars', () {
      test('degrees show two decimals and keep their zeros', () {
        expect(formatter.format(const Angle(26.5651)), '26.57°');
        expect(formatter.format(const Angle(53.1)), '53.10°');
        expect(formatter.format(const Angle(90)), '90.00°');
        expect(formatter.format(const Angle(0)), '0.00°');
        expect(formatter.format(const Angle(-90)), '-90.00°');
      });

      test('the angle drawer asks for more decimals of the seconds (rule '
          '4.16, CA-1367), a rounding that reaches 60 seconds carrying', () {
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(0.00001),
            secondsDecimals: 2,
          ),
          '0°00\'00.04"',
        );
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(89.99999),
            secondsDecimals: 2,
          ),
          '89°59\'59.96"',
        );
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(89.99999),
            secondsDecimals: 1,
          ),
          '90°00\'00.0"',
          reason: '59.964 rounds to 60.0 and carries',
        );
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(89.99999),
            secondsDecimals: 0,
          ),
          '90°00\'00"',
        );
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(-38.5),
            secondsDecimals: 3,
          ),
          '-38°30\'00.000"',
        );
        expect(
          formatter.formatDegreesMinutesSeconds(
            const Angle(31.4542),
            secondsDecimals: 1,
          ),
          '31°27\'15.1"',
        );
      });

      test('a pitch reads as inches per 12in of run or as a grade (C3)', () {
        const sixteenInTwelve = Angle(53.13010235415598);
        expect(
          formatter.format(
            sixteenInTwelve.spelledAs(AngleSpelling.risePerFoot),
          ),
          '16in/12in',
        );
        expect(
          formatter.format(sixteenInTwelve.spelledAs(AngleSpelling.grade)),
          '133.33%',
        );
        const sevenPercent = Angle(4.004362249);
        expect(formatter.format(sevenPercent), '4.00°');
        expect(
          formatter.format(sevenPercent.spelledAs(AngleSpelling.risePerFoot)),
          '13/16in/12in',
        );
        expect(
          formatter.format(sevenPercent.spelledAs(AngleSpelling.grade)),
          '7%',
        );
        expect(
          formatter.format(
            const Angle(26.56505117707799, spelling: AngleSpelling.grade),
          ),
          '50%',
        );
      });

      test('rule 4.15: a tiny pitch reads in words, never 0in/12in or 0%, and '
          'a flat pitch still reads 0', () {
        expect(
          formatter.format(
            const Angle(0.1, spelling: AngleSpelling.risePerFoot),
          ),
          'Under 1/16in/12in',
        );
        expect(
          formatter.format(
            const Angle(-0.1, spelling: AngleSpelling.risePerFoot),
          ),
          'Below zero',
        );
        expect(
          formatter.format(const Angle(0, spelling: AngleSpelling.risePerFoot)),
          '0in/12in',
        );
        expect(
          formatter.format(
            const Angle(0.3, spelling: AngleSpelling.risePerFoot),
          ),
          '1/16in/12in',
          reason: 'a rise that rounds to a step reads the step',
        );
        expect(
          formatter.format(const Angle(0.01, spelling: AngleSpelling.grade)),
          '0.017%',
        );
        expect(
          formatter.format(const Angle(0.00002, spelling: AngleSpelling.grade)),
          'Under 0.0001%',
        );
        expect(
          formatter.format(
            const Angle(-0.00002, spelling: AngleSpelling.grade),
          ),
          'Below zero',
        );
        expect(
          formatter.format(const Angle(0, spelling: AngleSpelling.grade)),
          '0%',
        );
      });

      group('degrees, minutes and seconds, as a survey sheet writes them', () {
        String dms(double degrees) => formatter.format(
          Angle(degrees, spelling: AngleSpelling.degreesMinutesSeconds),
        );
        double degreesOf(double radians) => radians * 180 / math.pi;

        test(
          'S107: a whole-degree answer keeps its minutes, zero included',
          () {
            expect(dms(0), '0°00\'00"');
            expect(dms(degreesOf(math.asin(0.5))), '30°00\'00"');
          },
        );

        test('S107: seconds show when there are some, both spellings', () {
          final arctangent = degreesOf(math.atan(12 / 23));
          expect(formatter.format(Angle(arctangent)), '27.55°');
          expect(dms(arctangent), '27°33\'10"');
        });

        test('S108 and walkthrough 16.3: the answer, written both ways', () {
          expect(dms(degreesOf(math.atan(0.12))), '6°50\'34"');
          expect(dms(degreesOf(math.asin(12 / 23))), '31°26\'56"');
          expect(dms(38 + 30 / 60 + 45 / 3600), '38°30\'45"');
        });

        test('pads minutes and seconds to two digits, never degrees', () {
          expect(dms(45.0333), '45°02\'00"');
          expect(dms(5 + 5 / 60 + 5 / 3600), '5°05\'05"');
          expect(dms(120), '120°00\'00"');
        });

        test('rounds to the nearest second and carries into the degree', () {
          expect(dms(29.99999), '30°00\'00"');
          expect(dms(29.5 / 3600 + 10), '10°00\'30"');
        });

        test('a negative angle carries the prototype\'s minus sign', () {
          expect(dms(-30.5), '-30°30\'00"');
        });

        test('a negative angle that rounds to zero reads 0°00\'00"', () {
          expect(dms(-0.00001), '0°00\'00"');
        });

        test('a negative angle takes a hyphen in both spellings', () {
          expect(dms(-31.448981389379565), '-31°26\'56"');
          expect(
            const QuantityFormatter().format(const Angle(-38.5)),
            '-38.50°',
          );
        });

        test('groups the thousands of the degrees as a result, not as an '
            'entry', () {
          expect(dms(1234.5), '1,234°30\'00"');
          expect(
            formatter.format(
              const Angle(
                1234.5,
                spelling: AngleSpelling.degreesMinutesSeconds,
              ),
              groupThousands: false,
            ),
            '1234°30\'00"',
          );
        });

        test('a very large angle reads the same whole degrees in both '
            'spellings', () {
          expect(
            formatter.format(const Angle(1e16)),
            '10,000,000,000,000,000.00°',
          );
          expect(dms(1e16), '10,000,000,000,000,000°00\'00"');
          expect(dms(1e12 + 0.5), '1,000,000,000,000°00\'00"');
        });
      });

      test('a scalar keeps two decimals and groups: 78 × 56 = 4,368', () {
        expect(formatter.format(const Scalar(4368)), '4,368');
        expect(formatter.format(const Scalar(3)), '3');
        expect(formatter.format(const Scalar(62.5)), '62.5');
      });

      test('a ratio below 0.1 keeps two significant digits', () {
        expect(formatter.format(const Scalar(1 / 78)), '0.013');
        expect(formatter.format(const Scalar(0.0029)), '0.0029');
        expect(formatter.format(const Scalar(-0.0129)), '-0.013');
      });

      test('zero reads 0', () {
        expect(formatter.format(const Scalar(0)), '0');
      });

      test('a count keeps the zeros of its two decimals, also one saved '
          'with a count of decimals of its own', () {
        for (final decimals in [null, 2, 3]) {
          String count(double value) => formatter.format(
            Scalar(value, decimals: decimals, padsDecimals: true),
          );
          expect(count(12.5), '12.50', reason: '$decimals');
          expect(count(1 / 32), '0.031', reason: '$decimals');
        }
      });
    });

    group('stored sizes, one row per system', () {
      const sheetWidth = Length(48 * Length.ticksPerInch, unit: Unit.inch);
      const metricSheet = Length(3023, unit: Unit.inch);

      test('a piece reads width x height, each side as a stored length: '
          '48in x 96in under Imperial, 1219mm x 2438mm under Metric '
          '(Section 9; decision tree row 214)', () {
        const sheet = PieceSize(
          width: sheetWidth,
          height: Length(96 * Length.ticksPerInch, unit: Unit.inch),
        );
        expect(formatter.formatPieceSize(sheet), '48in x 96in');
        expect(
          const QuantityFormatter(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ).formatPieceSize(sheet),
          '1219mm x 2438mm',
        );
        expect(
          formatter.formatPieceSize(
            const PieceSize(height: sheetWidth, width: metricSheet),
          ),
          '47.23in x 48in',
          reason: 'the width comes first whatever the sizes',
        );
      });

      test(
        'render in inches under Imperial and whole millimetres under Metric',
        () {
          const expected = {
            MeasurementSystem.imperial: ('48in', '47.23in'),
            MeasurementSystem.metric: ('1219mm', '1200mm'),
          };
          for (final entry in expected.entries) {
            final sized = QuantityFormatter(
              preferences: CalculatorPreferences(system: entry.key),
            );
            expect(
              sized.formatStoredLength(sheetWidth),
              entry.value.$1,
              reason: entry.key.name,
            );
            expect(
              sized.formatStoredLength(metricSheet),
              entry.value.$2,
              reason: entry.key.name,
            );
          }
        },
      );

      test('never group their thousands', () {
        expect(
          formatter.formatStoredLength(
            const Length(2400 * Length.ticksPerInch, unit: Unit.inch),
          ),
          '2400in',
        );
      });
    });

    group('densities, one row per unit', () {
      test('4,050 lbs/yd³ of concrete in every display unit', () {
        const expected = {
          DensityUnit.poundsPerCubicYard: '4,050lbs/yd³',
          DensityUnit.poundsPerCubicFoot: '150lbs/ft³',
          DensityUnit.tonsPerCubicYard: '2.03tons/yd³',
          DensityUnit.kilogramsPerCubicMetre: '2,403kg/m³',
        };
        for (final entry in expected.entries) {
          final rendered = QuantityFormatter(
            preferences: CalculatorPreferences(densityUnit: entry.key),
          ).formatDensity(4050);
          expect(rendered, entry.value, reason: entry.key.name);
        }
      });

      test('tons per cubic yard follow the ton definition', () {
        const longTon = QuantityFormatter(
          preferences: CalculatorPreferences(
            densityUnit: DensityUnit.tonsPerCubicYard,
            tonDefinition: TonDefinition.longTon,
          ),
        );
        expect(longTon.formatDensity(4480), '2tons/yd³');
      });
    });

    group('number spelling', () {
      test(
        'rounds half away from zero on the decimal spelling, as ICU does',
        () {
          expect(
            formatter.format(const Weight(100.5, unit: Unit.pound)),
            '1.01lbs',
          );
          expect(
            formatter.format(const Weight(267.5, unit: Unit.pound)),
            '2.68lbs',
          );
        },
      );

      test('carries a round-up through every nine', () {
        expect(
          formatter.format(const Weight(99999.5, unit: Unit.pound)),
          '1,000lbs',
        );
        expect(
          formatter.format(const Length(230398, unit: Unit.yard)),
          '100yd',
        );
      });

      test('drops trailing zeros and a trailing point', () {
        expect(formatter.format(const Scalar(1.5)), '1.5');
        expect(formatter.format(const Scalar(100)), '100');
      });

      test('writes a number too small for a plain spelling in words', () {
        expect(
          formatter.format(const Weight(1e-5, unit: Unit.pound)),
          'Under 0.0001lbs',
        );
        expect(
          formatter.format(Length.computed(0.1, unit: Unit.metre)),
          'Under 0.0001m',
        );
      });
    });

    group('small numbers of 17 December 2026 (CA-1639)', () {
      Volume cubicYards(double amount) => Volume(amount * 27, unit: Unit.yard);
      Area squareFeet(double amount) => Area(amount * squareTicksPerSquareFoot);
      Length metric(Rational millimetres, Unit unit) =>
          Length.exact(millimetres * const Rational(5, 127), unit: unit);

      test('rows 5, 6, 10, 12 and 25: a volume below 1 shows two significant '
          'digits, up to four decimals, on both sides of zero', () {
        expect(formatter.format(cubicYards(0.0045)), '0.0045yd³');
        expect(formatter.format(cubicYards(0.00042)), '0.0004yd³');
        expect(formatter.format(cubicYards(0.994)), '0.99yd³');
        expect(formatter.format(cubicYards(0.0996)), '0.1yd³');
        expect(formatter.format(cubicYards(-2 / 27)), '-0.074yd³');
      });

      test('rows 3 and 19: typed decimals count beside the significant '
          'digits, the larger of the two', () {
        String typed(double amount, int decimals) => formatter.format(
          cubicYards(amount),
          typedDecimals: decimals,
          homeUnit: Unit.yard,
        );
        expect(typed(0.074, 3), '0.074yd³');
        expect(typed(1.23456 / 7, 5), '0.17637yd³');
        expect(typed(0.0045, 1), '0.0045yd³');
      });

      test('rows 29 and 30: a small area in feet, yards and metres', () {
        final sixSquareInches = squareFeet(6 / 144);
        expect(formatter.format(sixSquareInches), '0.042ft²');
        expect(
          formatter.format(sixSquareInches.spelledIn(Unit.yard)),
          '0.0046yd²',
        );
        expect(
          formatter.format(sixSquareInches.spelledIn(Unit.metre)),
          '0.0039m²',
        );
        expect(formatter.format(squareFeet(1 / 64 / 144)), '0.0001ft²');
      });

      test('rows 40 and 41: a light weight in tons is never 0 ton', () {
        final twoCubicInchesOfConcrete = Weight(
          2 / 46656 * 4050 * 100,
          unit: Unit.ton,
        );
        expect(formatter.format(twoCubicInchesOfConcrete), '0.0001 ton');
        expect(
          formatter.format(const Weight(7800, unit: Unit.ton)),
          '0.039 ton',
        );
      });

      test('rows 67 and 68: 4in in feet reads 0.33ft and 1in 0.083ft', () {
        expect(
          formatter.format(Length.exact(const Rational(4), unit: Unit.foot)),
          '0.33ft',
        );
        expect(
          formatter.format(Length.exact(const Rational(1), unit: Unit.foot)),
          '0.083ft',
        );
      });

      test('rows 75 and 76: metres below 1 show two significant digits, also '
          'at the 0.0 setting, which 1m and more keep', () {
        const oneDecimal = QuantityFormatter(
          preferences: CalculatorPreferences(
            metreDisplay: MetreDisplay.oneDecimal,
          ),
        );
        final short = metric(const Rational(74), Unit.metre);
        expect(formatter.format(short), '0.074m');
        expect(oneDecimal.format(short), '0.074m');
        expect(
          oneDecimal.format(metric(const Rational(740), Unit.metre)),
          '0.74m',
        );
        expect(
          oneDecimal.format(metric(const Rational(1740), Unit.metre)),
          '1.7m',
        );
      });

      test('rows 78 to 81: millimetres keep two decimals', () {
        String millimetres(Rational amount) =>
            formatter.format(metric(amount, Unit.millimetre));
        expect(millimetres(const Rational(1001)), '1,001mm');
        expect(millimetres(const Rational(5, 3)), '1.67mm');
        expect(millimetres(const Rational(3, 4)), '0.75mm');
        expect(millimetres(const Rational(2, 5)), '0.4mm');
        expect(millimetres(const Rational(36576, 10)), '3,657.6mm');
      });

      test('the Meter length display setting is for metres alone', () {
        for (final display in MetreDisplay.values) {
          final set = QuantityFormatter(
            preferences: CalculatorPreferences(metreDisplay: display),
          );
          expect(
            set.format(metric(const Rational(5, 3), Unit.millimetre)),
            '1.67mm',
            reason: '$display',
          );
          expect(
            set.format(metric(const Rational(50, 3), Unit.centimetre)),
            '1.67cm',
            reason: '$display',
          );
        }
      });
    });

    group('number display rules of 17 December 2026 (CA-1638)', () {
      Volume cubicYards(double amount) => Volume(amount * 27, unit: Unit.yard);

      test('row 15: a tie rounds the same way in a volume and in an area', () {
        expect(formatter.format(cubicYards(1.005)), '1.01yd³');
        expect(
          formatter.format(const Area(1.005 * squareTicksPerSquareFoot)),
          '1.01ft²',
        );
      });

      test('a tie rounds away from zero below zero as well', () {
        expect(formatter.format(cubicYards(-1.005)), '-1.01yd³');
        expect(formatter.format(const Angle(-0.125)), '-0.13°');
        expect(formatter.format(const Scalar(-2.345)), '-2.35');
      });

      test('row 17: 3.375ft³ in yards is a tie and reads 0.13yd³', () {
        expect(
          formatter.format(const Volume(3.375).spelledIn(Unit.yard)),
          '0.13yd³',
        );
      });

      test('row 23: 0.074yd³ in feet reads 2ft³', () {
        expect(
          formatter.format(cubicYards(0.074).spelledIn(Unit.foot)),
          '2ft³',
        );
      });

      test('row 24: ten times 2ft³ in yards reads 0.74yd³', () {
        expect(
          formatter.format(const Volume(20).spelledIn(Unit.yard)),
          '0.74yd³',
        );
      });

      test('row 84: a rise of 4.875in at 1/4 is a tie and reads 5in/12in', () {
        const quarters = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.quarter,
          ),
        );
        final pitch = Angle(
          math.atan(4.875 / 12) * 180 / math.pi,
          spelling: AngleSpelling.risePerFoot,
        );
        expect(quarters.format(pitch), '5in/12in');
      });

      test('row 89: an angle that float math left just under 90° reads '
          '90.00°', () {
        expect(formatter.format(const Angle(89.999999999999)), '90.00°');
      });

      test('row 98: a ratio that float math left just under 1 reads 1', () {
        expect(
          formatter.format(const Scalar(0.9999999999999999, decimals: 6)),
          '1',
        );
      });

      test('rows 103, 108 and 110: a count keeps two decimals, a tie away '
          'from zero', () {
        String count(double squareFeet, Length width, Length height) =>
            formatter.format(
              TradeCount(
                trade: Trade.drywall,
                area: Area(squareFeet * squareTicksPerSquareFoot),
                size: PieceSize(width: width, height: height),
              ).value,
            );
        Length inches(int amount) =>
            Length.exact(Rational(amount), unit: Unit.inch);
        Length millimetres(int amount) =>
            Length.exact(Rational(amount * 5, 127), unit: Unit.millimetre);
        expect(count(180, inches(48), inches(96)), '5.63');
        expect(count(180, millimetres(1200), millimetres(3000)), '4.65');
        expect(count(560, inches(48), inches(120)), '14.00');
      });

      test('the seconds of an angle are cleaned before they are rounded', () {
        expect(
          formatter.format(
            const Angle(
              29.999999999999996,
              spelling: AngleSpelling.degreesMinutesSeconds,
            ),
          ),
          '30°00\'00"',
        );
        expect(
          formatter.format(
            const Angle(
              57.5 / 3600,
              spelling: AngleSpelling.degreesMinutesSeconds,
            ),
          ),
          '0°00\'58"',
          reason: '57.5 seconds is a tie that float math leaves just below',
        );
      });

      group('typed decimals', () {
        test('rows 20 and 21: count in the home unit and in no other', () {
          String shown(Unit unit) => formatter.format(
            cubicYards(3.375).spelledIn(unit),
            typedDecimals: 3,
            homeUnit: Unit.yard,
          );
          expect(shown(Unit.yard), '3.375yd³');
          expect(shown(Unit.foot), '91.13ft³');
        });

        test('do not count when the home unit is not given', () {
          expect(
            formatter.format(cubicYards(3.375), typedDecimals: 3),
            '3.38yd³',
          );
        });

        test('reach every kind that is written in decimals', () {
          final texts = [
            formatter.format(
              const Length.exact(Rational(5196, 25), unit: Unit.foot),
              typedDecimals: 3,
              homeUnit: Unit.foot,
            ),
            formatter.format(
              const Length.exact(Rational(12345, 254), unit: Unit.metre),
              typedDecimals: 4,
              homeUnit: Unit.metre,
            ),
            formatter.format(
              const Area(1.2345 * squareTicksPerSquareFoot),
              typedDecimals: 4,
              homeUnit: Unit.foot,
            ),
            formatter.format(
              const Volume(1.2345 / 12, unit: Unit.boardFoot),
              typedDecimals: 4,
              homeUnit: Unit.boardFoot,
            ),
            formatter.format(
              const Weight(123.45, unit: Unit.pound),
              typedDecimals: 4,
              homeUnit: Unit.pound,
            ),
            formatter.format(const Angle(40.125), typedDecimals: 3),
            formatter.format(const Scalar(1.2345), typedDecimals: 4),
          ];
          expect(texts, [
            '17.32ft',
            '1.2345m',
            '1.2345ft²',
            '1.2345bf',
            '1.2345lbs',
            '40.125°',
            '1.2345',
          ]);
        });

        test('of an angle typed in degrees never reach its grade', () {
          expect(
            formatter.format(
              const Angle(30.125, spelling: AngleSpelling.grade),
              typedDecimals: 3,
            ),
            '58.03%',
          );
        });

        test('never reach a fraction, a D:M:S angle or a ratio', () {
          expect(
            formatter.format(
              const Length.exact(Rational(5196, 25), unit: Unit.footInch),
              typedDecimals: 3,
              homeUnit: Unit.footInch,
            ),
            '17ft 3-13/16in',
          );
          expect(
            formatter.format(
              const Angle(
                38.501,
                spelling: AngleSpelling.degreesMinutesSeconds,
              ),
              typedDecimals: 3,
            ),
            '38°30\'04"',
          );
          expect(
            formatter.format(
              const Scalar(5.625, decimals: 2),
              typedDecimals: 3,
            ),
            '5.63',
          );
        });
      });
    });

    test('is equal to another formatter with equal preferences', () {
      final resolution = FractionResolution.values[int.parse('3')];
      expect(
        QuantityFormatter(
          preferences: CalculatorPreferences(fractionResolution: resolution),
        ),
        formatter,
      );
    });
  });
}
