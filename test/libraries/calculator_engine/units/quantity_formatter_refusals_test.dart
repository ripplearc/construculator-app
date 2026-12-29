import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  group('QuantityFormatter', () {
    group('CA-1201: a number the formatter cannot write is refused', () {
      const limit = QuantityFormatter.largestExactInteger;
      final refused = throwsA(
        isA<RangeError>().having(
          (error) => error.message,
          'message',
          QuantityFormatter.tooLargeToDisplay,
        ),
      );
      String dms(double degrees) => formatter.format(
        Angle(degrees, spelling: AngleSpelling.degreesMinutesSeconds),
      );

      test('the last exact whole number is written, 2⁵³ is refused', () {
        expect(
          formatter.format(const Scalar(limit - 1, decimals: 0)),
          '9,007,199,254,740,000',
          reason: 'twelve significant digits are kept',
        );
        expect(
          () => formatter.format(const Scalar(limit, decimals: 0)),
          refused,
        );
        expect(
          formatter.formatDensity(limit - 1),
          '9,007,199,254,740,000lbs/yd³',
        );
        expect(() => formatter.formatDensity(limit), refused);
      });

      test('the limit is read on the number, whatever decimals it keeps', () {
        expect(
          formatter.format(const Scalar(90071992547409.92)),
          '90,071,992,547,400',
        );
        expect(
          formatter.format(const Angle(limit - 1)),
          '9,007,199,254,740,000°',
        );
        expect(() => formatter.format(const Angle(limit)), refused);
        expect(() => formatter.format(const Angle(-limit)), refused);
      });

      test('D:M:S is refused when its seconds reach 2⁵³', () {
        expect(dms(2501999792983.6), '2,501,999,792,980°20\'00"');
        expect(() => dms(2501999792983.61), refused);
      });

      test('a number that used to clamp at 2⁶³ or read in exponent form is '
          'refused instead', () {
        expect(
          () => formatter.format(const Scalar(99999999999 * 99999999999)),
          refused,
        );
        expect(() => formatter.format(const Scalar(1e25)), refused);
        expect(() => formatter.format(const Scalar(9.2e18)), refused);
        expect(() => formatter.format(const Angle(1e16)), refused);
        expect(() => dms(1e16), refused);
      });

      test('NaN and both infinities are refused on every path', () {
        for (final number in [
          double.nan,
          double.infinity,
          double.negativeInfinity,
        ]) {
          expect(() => formatter.format(Scalar(number)), refused);
          expect(() => formatter.format(Scalar(number, decimals: 6)), refused);
          expect(() => formatter.format(Area(number)), refused);
          expect(() => formatter.format(Volume(number)), refused);
          expect(() => formatter.format(Weight(number)), refused);
          expect(() => formatter.format(Angle(number)), refused);
          expect(() => dms(number), refused);
          expect(
            () => formatter.format(
              Angle(number, spelling: AngleSpelling.risePerFoot),
            ),
            refused,
          );
          expect(
            () =>
                formatter.format(Angle(number, spelling: AngleSpelling.grade)),
            refused,
          );
          expect(() => formatter.formatDensity(number), refused);
          expect(() => formatter.formatWaste(number), refused);
          expect(() => formatter.formatCostEntry(number), refused);
          expect(
            () => formatter.formatDegrees(Angle(number), decimals: 3),
            refused,
          );
          expect(
            () => formatter.formatDegreesMinutesSeconds(
              Angle(number),
              secondsDecimals: 2,
            ),
            refused,
          );
        }
      });

      test('the chain refuses such an answer before it is written', () {
        expect(formatter.isTooLarge(const Scalar(limit)), isTrue);
        expect(
          formatter.isTooLarge(const Scalar(double.negativeInfinity)),
          isTrue,
        );
        expect(
          formatter.isTooLarge(
            const Angle(
              double.nan,
              spelling: AngleSpelling.degreesMinutesSeconds,
            ),
          ),
          isTrue,
        );
      });

      test('a pitch a hair under 90° is too large in the rise and grade '
          'spellings, where the written number is past 2⁵³ though the '
          'degrees are not', () {
        const nearlyUpright = 89.99999999999999;
        expect(formatter.isTooLarge(const Angle(nearlyUpright)), isFalse);
        expect(
          formatter.isTooLarge(
            const Angle(nearlyUpright, spelling: AngleSpelling.risePerFoot),
          ),
          isTrue,
        );
        expect(
          formatter.isTooLarge(
            const Angle(nearlyUpright, spelling: AngleSpelling.grade),
          ),
          isTrue,
        );
        expect(
          formatter.isTooLarge(
            const Angle(45, spelling: AngleSpelling.risePerFoot),
          ),
          isFalse,
        );
      });
    });

    test('an answer still to land is written in the unit it lands in once '
        'its own is above the limit, and in its own below it', () {
      for (final (value, text) in const <(Quantity, String)>[
        (Volume(27000000), '1,000,000yd³'),
        (Volume(480), '480ft³'),
        (Volume(19999999.99), '19,999,999.99ft³'),
        (Weight(100), '1lbs'),
      ]) {
        expect(formatter.format(formatter.asOffered(value)), text);
      }
    });

    test('a value too large to write is written in full as far as a zero '
        'goes, and is never refused for it', () {
      const tooManyMillimetres = Volume(353146667, unit: Unit.millimetre);
      expect(() => formatter.format(tooManyMillimetres), throwsRangeError);
      expect(formatter.isWrittenInFull(tooManyMillimetres), isTrue);
    });
  });
}
