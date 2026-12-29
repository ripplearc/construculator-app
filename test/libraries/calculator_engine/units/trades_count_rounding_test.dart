import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();

  Length feet(double value) =>
      Length.exact(Rational((value * 100).round() * 12, 100), unit: Unit.foot);
  Length inchesLong(double value) =>
      Length.exact(Rational((value * 100).round(), 100), unit: Unit.inch);

  group('CA-1638: a count is cleaned before it rounds up (rule B4)', () {
    Length typedLength(String digits, Unit unit) =>
        const QuantityParser().parse([Token(digits: digits, unit: unit)])!
            as Length;

    test('test row 111: 22ft 8.75in at 16in is 17.05 spacings, up to 18, '
        'and one more member closes the span: 19', () {
      final count = trades.spacingCountsFor(inchesLong(22 * 12 + 8.75), [
        inchesLong(16),
      ]).single;
      expect(count.members, 19);
    });

    test('16ft at 16in is exactly 12 spacings, never 13: 12 sections of '
        'fence, and 13 members with the one that closes the span', () {
      final fence = trades.fenceFor(
        feet(16),
        onCentre: inchesLong(16),
        railsPerSection: 1,
      )!;
      expect(fence.sections, 12);
      expect(
        trades.spacingCountsFor(feet(16), [inchesLong(16)]).single.members,
        13,
      );
    });

    test('a length and a spacing too long for an exact ratio: 123.45m at '
        '1.3500656167978yd is 100 spacings, not one more from the noise '
        'behind the twelfth digit', () {
      final length = typedLength('123.45', Unit.metre);
      final spacing = typedLength('1.3500656167978', Unit.yard);
      expect(
        () => length.inches / spacing.inches,
        throwsA(isA<RationalOverflow>()),
        reason: 'the exact ratio does not fit a Rational',
      );
      expect(
        length.preciseTicks / spacing.preciseTicks,
        greaterThan(100),
        reason: 'double math leaves the ratio just above the whole number',
      );
      final fence = trades.fenceFor(
        length,
        onCentre: spacing,
        railsPerSection: 1,
      )!;
      expect(fence.sections, 100);
      expect(trades.spacingCountsFor(length, [spacing]).single.members, 101);
    });

    test('a length and a spacing too long for an exact ratio round a part of '
        'a spacing up: 123.45m at 1.2345678901234yd is 109.36 spacings, up '
        'to 110', () {
      final length = typedLength('123.45', Unit.metre);
      final spacing = typedLength('1.2345678901234', Unit.yard);
      expect(
        () => length.inches / spacing.inches,
        throwsA(isA<RationalOverflow>()),
        reason: 'the exact ratio does not fit a Rational',
      );
      expect(trades.spacingCountsFor(length, [spacing]).single.members, 111);
    });

    test('the length a count is made over reads as the screen does at more '
        'digits than a double keeps: 80.0049999999999ft', () {
      const formatter = QuantityFormatter();
      final length = typedLength('80.0049999999999', Unit.foot);
      final written = formatter.lengthAsWritten(length);
      expect(written.unit, length.unit);
      expect(formatter.format(written), formatter.format(length));
    });
  });
}
