import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  group('CA-1643: the digits of an angle and a grade on the display', () {
    test('near 0° an angle shows two significant digits, up to six '
        'decimals, with the same digits below zero (rows 91, 92, 147 and '
        '148)', () {
      final texts = {
        0.999: '1.00°',
        0.5712: '0.57°',
        0.0456: '0.046°',
        0.0057296: '0.0057°',
        0.000573: '0.00057°',
        0.0000573: '0.000057°',
        0.00000573: '0.000006°',
        -0.0057296: '-0.0057°',
        -0.0456: '-0.046°',
      };
      for (final MapEntry(key: degrees, value: text) in texts.entries) {
        expect(formatter.format(Angle(degrees)), text, reason: '$degrees');
      }
    });

    test('near 90°, on both sides of it and of zero, an angle that would '
        'read 90.00° gets one decimal more at a time, up to six (rule 4.16; '
        'row 90)', () {
      final texts = {
        89.99: '89.99°',
        89.9949: '89.99°',
        89.996: '89.996°',
        89.99943: '89.999°',
        89.99993: '89.9999°',
        89.99996: '89.99996°',
        89.999996: '89.999996°',
        90.0001: '90.0001°',
        90.004: '90.004°',
        90.01: '90.01°',
        -89.99993: '-89.9999°',
      };
      for (final MapEntry(key: degrees, value: text) in texts.entries) {
        expect(formatter.format(Angle(degrees)), text, reason: '$degrees');
      }
    });

    test('the decimals of the typed numbers stay near 90° too', () {
      expect(
        formatter.format(const Angle(89.99993), typed: TypedDecimals(5)),
        '89.99993°',
      );
      expect(
        formatter.format(const Angle(89.99993), typed: TypedDecimals(3)),
        '89.9999°',
      );
    });

    test('rows 85 to 88: a grade shows two decimals with no zeros at the '
        'end, and two significant digits below 1%', () {
      String grade(double percent) => formatter.format(
        Angle(
          math.atan(percent / 100) * 180 / math.pi,
          spelling: AngleSpelling.grade,
        ),
      );
      expect(grade(6.25), '6.25%');
      expect(grade(100 / 12), '8.33%');
      expect(grade(100 / 96), '1.04%');
      expect(grade(0.04), '0.04%');
      expect(grade(0.0521), '0.052%');
      expect(grade(0.52), '0.52%');
      expect(grade(47.25), '47.25%');
      expect(grade(7), '7%');
      expect(grade(-100 / 12), '-8.33%');
    });
  });

  group('CA-1643: the digits of an angle in the drawer (rule 4.16)', () {
    Tape changed(TapeOutcome outcome) {
      if (outcome case TapeChanged(:final tape)) return tape;
      throw StateError('expected the tape to change, got $outcome');
    }

    ValueChip activeOf(Tape tape) {
      final chip = tape.active;
      if (chip == null) throw StateError('no active chip on ${tape.chips}');
      return chip;
    }

    RememberedAngle filed(Angle answer) => const AngleMemory()
        .filedAnswer(answer, formatter: formatter)
        .remembered
        .single;

    final pitch = changed(
      const Tape().pressFunctionKey(
        PlainNumberKeys.pitch,
        keyWantsUnit: false,
        readsDegrees: true,
      ),
    );

    test('Pitch refuses an angle that float math left just under 90°, and one '
        'that 12 significant digits make 90, and takes the next one below', () {
      const justUnderByFloatMath = 89.99999999999999;
      expect(justUnderByFloatMath, lessThan(90));
      expect(filed(const Angle(justUnderByFloatMath)).entry.text, '90.00');
      expect(
        pitch.recall(filed(const Angle(justUnderByFloatMath))),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleUnderARightAngle),
        reason: 'an angle that float math left just under 90° is 90°',
      );
      expect(
        pitch.recall(filed(const Angle(89.99999999996))),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleUnderARightAngle),
        reason: '12 significant digits make it 90 (rule B4)',
      );
      expect(
        activeOf(
          changed(pitch.recall(filed(const Angle(89.99999999994)))),
        ).exactValue,
        const Angle(89.99999999994),
      );
    });

    test('an angle that float math left just under 90° is filed as 90.00 and '
        'names no limit', () {
      final nearlyRight = filed(const Angle(89.999999999999));
      expect(nearlyRight.entry.text, '90.00');
      expect(nearlyRight.limit, isNull);
    });

    test('the seconds of a D:M:S angle get six decimals and no more', () {
      final tiny = filed(
        const Angle(1e-10, spelling: AngleSpelling.degreesMinutesSeconds),
      );
      expect(tiny.entry.text, '0°00\'00.000000"');
      expect(tiny.limit, AngleDrawerLimit.belowSmallest);
      final thirty = filed(
        const Angle(30, spelling: AngleSpelling.degreesMinutesSeconds),
      );
      expect(
        thirty.entry.text,
        '30°00\'00"',
        reason: 'an angle away from 0° and 90° shows whole seconds',
      );
    });

    test('a number typed as degrees is filed as typed: 30.5 stays 30.5', () {
      var typed = pitch;
      for (final digit in ['3', '0', '.', '5']) {
        typed = changed(typed.typeDigit(digit));
      }
      final memory = const AngleMemory().filed(
        activeOf(typed),
        parser: const QuantityParser(),
        formatter: formatter,
      );
      expect(memory.remembered.single.entry.text, '30.5');
    });
  });
}
