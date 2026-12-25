import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Token', () {
    group('isComplete', () {
      test('is true once digits have a unit and no open fraction', () {
        const token = Token(digits: '22', unit: Unit.foot);
        expect(token.isComplete, isTrue);
        expect(token.power, 1);
      });

      test('is false while the number is still open', () {
        expect(const Token(digits: '22').isComplete, isFalse);
      });

      test('is false with a unit but no digits', () {
        expect(const Token(digits: '', unit: Unit.foot).isComplete, isFalse);
      });

      test('is false while [/] waits for its denominator', () {
        const token = Token(digits: '7', denominator: '', unit: Unit.inch);
        expect(token.isComplete, isFalse);
      });

      test('is true for a finished fraction', () {
        const token = Token(digits: '7', denominator: '16', unit: Unit.inch);
        expect(token.isComplete, isTrue);
      });
    });

    group('value', () {
      test('reads the digits as a number', () {
        expect(const Token(digits: '0.1184', unit: Unit.metre).value, 0.1184);
      });

      test('divides by the denominator of a fraction', () {
        const token = Token(digits: '7', denominator: '16', unit: Unit.inch);
        expect(token.value, 7 / 16);
      });

      test('is zero while nothing has been typed', () {
        expect(const Token(digits: '').value, 0);
      });

      test('ignores a denominator that is still empty', () {
        expect(const Token(digits: '7', denominator: '').value, 7);
      });

      test('has no finite value for a zero denominator', () {
        const token = Token(digits: '7', denominator: '0', unit: Unit.inch);
        expect(token.isComplete, isTrue);
        expect(token.value, double.infinity);
        expect(token.value.isFinite, isFalse);
      });

      test('reads degrees, minutes and seconds as decimal degrees', () {
        const angle = Token(digits: '38', minutes: '30', seconds: '45');
        expect(angle.isDegreesMinutesSeconds, isTrue);
        expect(angle.value, 38.5125);
        expect(const Token(digits: '38', minutes: '').value, 38);
        expect(
          const Token(digits: '38', minutes: '30', seconds: '').value,
          38.5,
        );
        expect(const Token(digits: '38').isDegreesMinutesSeconds, isFalse);
      });
    });

    group('copyWith', () {
      const token = Token(
        digits: '4',
        denominator: '16',
        unit: Unit.inch,
        power: 2,
      );

      test('replaces the given fields and keeps the rest', () {
        final raised = token.copyWith(digits: '5', power: 3);
        expect(
          raised,
          const Token(
            digits: '5',
            denominator: '16',
            unit: Unit.inch,
            power: 3,
          ),
        );
      });

      test('can clear the unit and the denominator to null', () {
        final reopened = token.copyWith(
          unit: () => null,
          denominator: () => null,
        );
        expect(reopened, const Token(digits: '4', power: 2));
        expect(reopened.isComplete, isFalse);
      });

      test('can set a new unit', () {
        expect(token.copyWith(unit: () => Unit.foot).unit, Unit.foot);
      });

      test('a unit set or cleared is written the typed way again, and any '
          'other copy keeps the space of an accepted ton', () {
        const accepted = Token(
          digits: '2.5',
          unit: Unit.ton,
          unitAfterSpace: true,
        );
        expect(accepted.copyWith(digits: '2.50').unitAfterSpace, isTrue);
        expect(
          accepted.copyWith(unit: () => Unit.ton),
          const Token(digits: '2.5', unit: Unit.ton),
        );
        expect(accepted.copyWith(unit: () => null), const Token(digits: '2.5'));
        expect(accepted, isNot(const Token(digits: '2.5', unit: Unit.ton)));
      });

      test('a number a conversion wrote keeps plain digits and is written '
          'with the separator until its unit goes', () {
        final converted = Token.converted(digits: '5000', unit: Unit.yard);
        expect(converted.digits, '5000');
        expect(converted.value, 5000);
        expect(converted.writtenDigits, '5,000');
        expect(converted.copyWith(power: 2).writtenDigits, '5,000');
        expect(converted.copyWith(digits: '5001').writtenDigits, '5,001');
        expect(
          converted.copyWith(unit: () => Unit.yard),
          const Token(digits: '5000', unit: Unit.yard),
        );
        expect(
          converted.copyWith(unit: () => null),
          const Token(digits: '5000'),
        );
        expect(converted, isNot(const Token(digits: '5000', unit: Unit.yard)));
        expect(
          Token.converted(digits: '999', unit: Unit.yard),
          const Token(digits: '999', unit: Unit.yard),
        );
      });

      test('can open, fill and clear the angle segments', () {
        const angle = Token(digits: '38', minutes: '30', seconds: '');
        expect(
          angle.copyWith(seconds: () => '45'),
          const Token(digits: '38', minutes: '30', seconds: '45'),
        );
        expect(
          angle.copyWith(seconds: () => null),
          const Token(digits: '38', minutes: '30'),
        );
        expect(angle.copyWith(), angle);
        expect(angle, isNot(const Token(digits: '38', minutes: '30')));
      });
    });

    test('refuses a power above cubic', () {
      expect(
        () => Token(digits: '1', unit: Unit.foot, power: 4),
        throwsA(isA<AssertionError>()),
      );
    });
  });
}
