import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

const parser = SizeEntryParser();
const imperial = MeasurementSystem.imperial;
const metric = MeasurementSystem.metric;

Rational? inchesOf(String text, [MeasurementSystem system = imperial]) =>
    parser.lengthOf(text, system)?.inches;

Unit? unitOf(String text, [MeasurementSystem system = imperial]) =>
    parser.lengthOf(text, system)?.unit;

SizeEntry refused(SizeEntryRefusal reason, {Unit? unit}) =>
    SizeEntryRefused(reason, unit: unit);

void main() {
  group('SizeEntryParser', () {
    test('4 [Feet] reads 48in and 12 [Feet] reads 144in (walkthrough '
        '11.4)', () {
      expect(inchesOf('4Feet'), const Rational(48));
      expect(inchesOf('12Feet'), const Rational(144));
      expect(unitOf('4Feet'), Unit.foot);
    });

    test('every unit face of the editor\'s keyboard reads as its unit', () {
      expect(inchesOf('2Yards'), const Rational(72));
      expect(inchesOf('48Inch'), const Rational(48));
      expect(inchesOf('1M'), const Rational(5000, 127));
      expect(inchesOf('254CM'), const Rational(100));
      expect(inchesOf('254MM'), const Rational(10));
    });

    test('a compound steps down within one system, as on the tape: 4ft 6in, '
        '1m 20cm (rule 4.5)', () {
      expect(inchesOf('4Feet6Inch'), const Rational(54));
      expect(inchesOf('4Feet 6Inch'), const Rational(54));
      expect(inchesOf('1M20CM', metric), const Rational(6000, 127));
    });

    test('Add is the equals key: a number typed after feet closes as inches, '
        'so 4 [Feet] 6 is 4ft 6in (B1; rule 4.5)', () {
      expect(inchesOf('4Feet6'), const Rational(54));
      expect(inchesOf('8Feet0'), const Rational(96));
    });

    test('a fraction is kept exactly: 48in 1/2 is 48-1/2in, 1ft 1/16in, and '
        '1/2in alone (B1; Section 6, "Compound values and fractions")', () {
      expect(inchesOf('48Inch1/2'), const Rational(97, 2));
      expect(inchesOf('1Feet1/16Inch'), const Rational(193, 16));
      expect(inchesOf('1/2Inch'), const Rational(1, 2));
      expect(inchesOf('7/16Inch'), const Rational(7, 16));
    });

    test('a unit that cannot continue the value is refused by its own '
        'mistake, never added up: the same unit again, a unit of the other '
        'system, a larger unit after a smaller one (B1, B4; term 2.16)', () {
      expect(
        parser.read('4FeetFeet', imperial),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.foot,
          unitFace: 'Feet',
          timesPressed: 2,
        ),
      );
      expect(
        parser.read('1M1M', metric),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.metre,
          unitFace: 'M',
          timesPressed: 2,
          nextFace: 'CM',
          finishedAs: '1m 1cm',
        ),
      );
      for (final text in ['4Feet20CM', '1M4Inch']) {
        expect(
          parser.read(text, imperial),
          refused(SizeEntryRefusal.otherSystem),
          reason: text,
        );
      }
      expect(
        parser.read('6Inch4Feet', imperial),
        const SizeEntryRefused(
          SizeEntryRefusal.largerUnitAfterSmaller,
          unit: Unit.foot,
          unitFace: 'Feet',
          after: Unit.inch,
        ),
      );
      expect(
        parser.read('20CM1M', metric),
        const SizeEntryRefused(
          SizeEntryRefusal.largerUnitAfterSmaller,
          unit: Unit.metre,
          unitFace: 'M',
          after: Unit.centimetre,
        ),
      );
      for (final text in ['4Feet4Feet', '4Feet20CM', '6Inch4Feet']) {
        expect(parser.lengthOf(text, imperial), isNull, reason: text);
      }
    });

    test('a unit key on a finished value converts it in place, as on the '
        'tape: 4 [Feet] [Inch] is 48in and 1 [M] [CM] is 100cm (B5; rule '
        '4.3; Section 6, "22ft then Inch reads 264in")', () {
      expect(
        parser.read('4FeetInch', imperial),
        parser.read('48Inch', imperial),
      );
      expect(inchesOf('4FeetInch'), const Rational(48));
      expect(unitOf('4FeetInch'), Unit.inch);
      expect(parser.read('1MCM', metric), parser.read('100CM', metric));
      expect(unitOf('1MCM', metric), Unit.centimetre);
    });

    test('a converted size is stored exact, never as its rounded spelling, '
        'while no key follows the conversion: 4 [Feet] [Yards] and 4 [Feet] '
        '[M] are 48in, 1/2 [Inch] [Feet] is 1/2in and 1 [M] [Feet] is 1m '
        '(rule 4.14: nothing is rounded until it is displayed)', () {
      expect(inchesOf('4FeetYards'), const Rational(48));
      expect(unitOf('4FeetYards'), Unit.yard);
      expect(inchesOf('4FeetM'), const Rational(48));
      expect(unitOf('4FeetM'), Unit.metre);
      expect(inchesOf('1/2InchFeet'), const Rational(1, 2));
      expect(unitOf('1/2InchFeet'), Unit.foot);
      expect(inchesOf('1MFeet', metric), const Rational(5000, 127));
      expect(unitOf('1MFeet', metric), Unit.footInch);
    });

    test('a second conversion starts from the exact value of the first, as on '
        'the tape: 4 [Feet] [Yards] [Inch] is 48in; a key typed after a '
        'conversion is read with what the field shows: 4 [Feet] [Inch] 1/2 '
        'is 48-1/2in', () {
      expect(inchesOf('4FeetYardsInch'), const Rational(48));
      expect(unitOf('4FeetYardsInch'), Unit.inch);
      expect(inchesOf('4FeetInch1/2'), const Rational(97, 2));
    });

    test('a number typed after a rounded conversion is refused, never added to '
        'the number shown: 1219 [MM] [Inch] shows 48in and is 47.99in', () {
      for (final text in [
        '1219 MM Inch 1/2 Inch',
        '304 MM Feet 6 Inch',
        '3 M Feet 3 M',
        '18 Feet 8 Inch Yards 1',
      ]) {
        expect(
          parser.read(text, imperial),
          const SizeEntryRefused(SizeEntryRefusal.otherSystem),
          reason: text,
        );
      }
      expect(inchesOf('1219 MM Inch'), const Rational(6095, 127));
    });

    test('inches typed after whole feet of a conversion are its inches, and '
        'Feet pressed again is refused (rows 501 and 596)', () {
      expect(inchesOf('48 Inch Feet 3 Inch'), const Rational(51));
      expect(inchesOf('3 Yards Feet 3 Inch'), const Rational(111));
      expect(inchesOf('48 Inch Feet 3'), const Rational(51));
      expect(inchesOf('48 Inch Feet 1/2 Inch'), const Rational(97, 2));
      expect(inchesOf('48 Inch Feet'), const Rational(48));
      for (final text in ['48 Inch Feet 3 Feet', '48 Inch Feet Feet']) {
        expect(
          parser.read(text, imperial),
          isA<SizeEntryRefused>()
              .having(
                (refused) => refused.reason,
                'reason',
                SizeEntryRefusal.unitUsedTwice,
              )
              .having((refused) => refused.unit, 'unit', Unit.foot)
              .having((refused) => refused.timesPressed, 'timesPressed', 2),
          reason: text,
        );
      }
    });

    test('a length converted to inches still takes another unit key', () {
      expect(inchesOf('1/2 CM Inch Feet'), const Rational(25, 127));
    });

    test('a second Inch on a length in inches is refused, also when the first '
        'one converted it (row 596)', () {
      for (final text in ['1200 MM Inch Inch', '1 M Inch Inch']) {
        expect(
          parser.read(text, imperial),
          isA<SizeEntryRefused>().having(
            (refused) => refused.reason,
            'reason',
            SizeEntryRefusal.unitUsedTwice,
          ),
          reason: text,
        );
      }
    });

    test('a space ends a key, so 1 [M] [M] written "1 M M" is M pressed '
        'twice and is refused, while "1MM" with no space is one millimetre '
        '(B6; term 2.16)', () {
      expect(
        parser.read('1 M M ', metric),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.metre,
          unitFace: 'M',
          timesPressed: 2,
        ),
      );
      expect(parser.lengthOf('1 M M ', metric), isNull);
      expect(inchesOf('1MM', metric), const Rational(5, 127));
      expect(unitOf('1MM', metric), Unit.millimetre);
    });

    test('unit letters that can be split more than one way are read as the '
        'shortest faces and refused, never stored: "1MMM" may be 1 [MM] [M] '
        'or 1 [M] [M] [M] (B6)', () {
      for (final (text, times) in [('1MMM', 3), ('1MMMM', 4)]) {
        expect(
          parser.read(text, metric),
          SizeEntryRefused(
            SizeEntryRefusal.unitUsedTwice,
            unit: Unit.metre,
            unitFace: 'M',
            timesPressed: times,
          ),
          reason: text,
        );
        expect(parser.lengthOf(text, metric), isNull, reason: text);
      }
      expect(
        parser.read('1MMCM', metric),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.metre,
          unitFace: 'M',
          timesPressed: 2,
        ),
      );
      expect(unitOf('1MM', metric), Unit.millimetre);
      expect(unitOf('1MCM', metric), Unit.centimetre);
      expect(inchesOf('4FeetInch'), const Rational(48));
    });

    test('a unit pressed 3 times is counted, and a unit pressed again after '
        'a number names the key that finishes that number (B6; term 2.16)', () {
      expect(
        parser.read('1 M M M ', metric),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.metre,
          unitFace: 'M',
          timesPressed: 3,
        ),
      );
      for (final text in ['4Feet4Feet', '4 Feet 4 Feet ']) {
        expect(
          parser.read(text, imperial),
          const SizeEntryRefused(
            SizeEntryRefusal.unitUsedTwice,
            unit: Unit.foot,
            unitFace: 'Feet',
            timesPressed: 2,
            nextFace: 'Inch',
            finishedAs: '4ft 4in',
          ),
          reason: text,
        );
      }
      expect(
        parser.read('4Feet4Feet4Feet', imperial),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.foot,
          unitFace: 'Feet',
          timesPressed: 3,
        ),
        reason: 'three presses name no number to finish',
      );
      expect(
        parser.read('4Inch4Inch', imperial),
        const SizeEntryRefused(
          SizeEntryRefusal.unitUsedTwice,
          unit: Unit.inch,
          unitFace: 'Inch',
          timesPressed: 2,
        ),
        reason: 'no smaller unit follows inches',
      );
    });

    test('a fraction after feet is not closed as inches: Add refuses it as = '
        'does on the tape, while a whole number after feet and a fraction '
        'after whole inches still close (B7; Section 6, "Still refused: 5 '
        '[Feet] 3/4 then +")', () {
      for (final text in ['4Feet1/2', '5Feet3/4']) {
        expect(
          parser.read(text, imperial),
          refused(SizeEntryRefusal.unitlessFraction),
          reason: text,
        );
        expect(parser.lengthOf(text, imperial), isNull, reason: text);
      }
      expect(inchesOf('4Feet6'), const Rational(54));
      expect(inchesOf('4Feet6Inch1/2'), const Rational(109, 2));
    });

    test('a stored size is spelled in key faces as the pill writes it, and '
        'reads back as that: 48in is 48Inch, 47.24in is 47.24Inch, and under '
        'Metric 1200mm is 1200MM (T2b, CA-1096; term 2.18)', () {
      const sheetWidth = Length(48 * Length.ticksPerInch, unit: Unit.inch);
      final metricSheet = parser.lengthOf('1200MM', metric)!;
      final prototypeSheet = parser.lengthOf('47.24Inch', imperial)!;

      expect(parser.facesOf(sheetWidth, imperial), '48Inch');
      expect(parser.facesOf(prototypeSheet, imperial), '47.24Inch');
      expect(parser.facesOf(metricSheet, metric), '1200MM');
      expect(
        parser.lengthOf(parser.facesOf(sheetWidth, imperial), imperial)!.inches,
        const Rational(48),
      );
      expect(
        parser.lengthOf(parser.facesOf(metricSheet, metric), metric)!.inches,
        metricSheet.inches,
      );
    });

    test('a decimal reads exactly', () {
      expect(inchesOf('47.25Inch'), const Rational(189, 4));
      expect(inchesOf('.5Feet'), const Rational(6));
      expect(inchesOf('4.Feet'), const Rational(48));
    });

    test('a number with no unit is refused and named under either system, '
        'a fraction too, while a number after feet still closes as inches '
        '(B3; term 2.16: "48 has no unit yet. Press a unit key."; rule '
        '4.5)', () {
      for (final system in [imperial, metric]) {
        expect(
          parser.read('48', system),
          const SizeEntryRefused(SizeEntryRefusal.noUnit, typed: '48'),
        );
        expect(parser.lengthOf('8', system), isNull);
      }
      expect(
        parser.read('1/2', imperial),
        const SizeEntryRefused(SizeEntryRefusal.noUnit, typed: '1/2'),
      );
      expect(inchesOf('4Feet6'), const Rational(54));
      expect(
        parser.read('1/', imperial),
        refused(SizeEntryRefusal.unfinished),
        reason: 'a fraction with nothing under its line is not a number yet',
      );
    });

    test('a size of exactly zero and an empty field are no size ("Size must '
        'be more than zero."; B2; term 2.16)', () {
      for (final (text, system) in [
        ('0Feet', imperial),
        ('0', imperial),
        ('0Feet0Inch', imperial),
        ('', imperial),
        ('   ', imperial),
        ('0.0MM', metric),
      ]) {
        expect(
          parser.read(text, system),
          refused(SizeEntryRefusal.zero),
          reason: '"$text"',
        );
      }
    });

    test('a size above zero that shows as zero is refused with what was '
        'typed and how it shows, under the system in force (B2, B4; term '
        '2.16: "0.0001in rounds to 0in. Type a bigger size.")', () {
      for (final (text, system, typed, shownAs) in [
        ('0.0001Inch', imperial, '0.0001in', '0in'),
        ('0.004Inch', imperial, '0.004in', '0in'),
        ('0.4MM', metric, '0.4mm', '0mm'),
      ]) {
        expect(
          parser.read(text, system),
          SizeEntryRefused(
            SizeEntryRefusal.roundsToZero,
            typed: typed,
            shownAs: shownAs,
          ),
          reason: '"$text"',
        );
      }
      expect(inchesOf('0.01Inch'), const Rational(1, 100));
      expect(inchesOf('1MM', metric), const Rational(5, 127));
      expect(
        parser.read('0.4MM', imperial),
        isA<SizeEntryLength>(),
        reason: '0.4mm shows as 0.02in under Imperial',
      );
    });

    test('a number above 19,999,999.99 is Too large, typed in any unit, and '
        '19,999,999.99 itself is a size (B2; Section 5.3)', () {
      for (final text in [
        '99999999999999Inch',
        '20000000Inch',
        '19999999.999Inch',
        '2000000Feet',
      ]) {
        expect(
          parser.read(text, imperial),
          refused(SizeEntryRefusal.tooLarge),
          reason: text,
        );
      }
      expect(inchesOf('19999999.99Inch'), const Rational(1999999999, 100));
      expect(
        parser.read('20000000MM', metric),
        refused(SizeEntryRefusal.tooLarge),
      );
      expect(
        parser.read('20000000MM', imperial),
        refused(SizeEntryRefusal.tooLarge),
        reason: 'the number typed is above the limit, whatever it shows as',
      );
      expect(
        parser.read('1000000 Inch MM', imperial),
        refused(SizeEntryRefusal.tooLarge),
        reason: 'the second unit key turns it into 25,400,000mm',
      );
      expect(
        parser.read('20000M', metric),
        refused(SizeEntryRefusal.tooLarge),
        reason: 'the row would show 20,000,000mm',
      );
      expect(inchesOf('19999M', metric), isNotNull);
    });

    test('a bottom number above the limit leaves the size unfinished: such a '
        'size is a small one, so the field never asks for a smaller size', () {
      for (final text in [
        '1/199999999Inch',
        '4Feet1/20000000Inch',
        '48Inch1/20000000Inch',
      ]) {
        expect(
          parser.read(text, imperial),
          refused(SizeEntryRefusal.unfinished),
          reason: text,
        );
      }
    });

    test('a sixteenth digit changes nothing, as on the tape: a size typed '
        'with sixteen digits is the size its first fifteen spell', () {
      expect(
        inchesOf('1.123456789012349Inch'),
        inchesOf('1.12345678901234Inch'),
      );
      expect(
        inchesOf('4Feet1.123456789012349Inch'),
        inchesOf('4Feet1.12345678901234Inch'),
      );
    });

    test('zeros in front of a number are no digits of it, so no digit is '
        'lost to them', () {
      expect(inchesOf('0000000000000012Inch'), const Rational(12));
      expect(inchesOf('0000000000000001Inch'), const Rational(1));
      expect(inchesOf('4Feet00000000000000012Inch'), const Rational(60));
      expect(
        inchesOf('01.23456789012345Inch'),
        inchesOf('1.23456789012345Inch'),
      );
      expect(
        inchesOf('4Feet01.23456789012345Inch'),
        inchesOf('4Feet1.23456789012345Inch'),
      );
      expect(inchesOf('100Inch'), const Rational(100));
      expect(inchesOf('0.05Feet'), const Rational(6, 10));
      expect(inchesOf('00.05Feet'), const Rational(6, 10));
      expect(inchesOf('1/10Inch'), const Rational(1, 10));
      expect(inchesOf('4Feet0Inch'), const Rational(48));
      expect(
        parser.read('00Inch', imperial),
        const SizeEntryRefused(SizeEntryRefusal.zero),
      );
    });

    test('a field the calculator would not take as a finished value is '
        'unfinished: a fraction with nothing under its line, a number after '
        'metres with no unit, an unknown face', () {
      for (final text in [
        'Feet',
        '.',
        '1/',
        '4Feet1/',
        '1M20',
        '4+2Feet',
        '4×12',
        '4Feet!',
        'x4Feet',
      ]) {
        expect(
          parser.read(text, imperial),
          isA<SizeEntryRefused>(),
          reason: text,
        );
        expect(parser.lengthOf(text, imperial), isNull, reason: text);
      }
      expect(parser.read('1M20', metric), refused(SizeEntryRefusal.unfinished));
      expect(
        parser.read('Feet', imperial),
        refused(SizeEntryRefusal.unfinished),
        reason: 'a unit key on an empty field names no mistake of a unit',
      );
      expect(
        parser.read('4+2Feet', imperial),
        refused(SizeEntryRefusal.unfinished),
      );
    });
  });
}
