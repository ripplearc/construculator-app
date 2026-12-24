import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();

  Length feet(double value) =>
      Length.exact(Rational((value * 100).round() * 12, 100), unit: Unit.foot);
  Length inchesLong(double value) =>
      Length.exact(Rational((value * 100).round(), 100), unit: Unit.inch);

  group('CA-1638: a count is cleaned before it rounds up (rule B4)', () {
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

    test('two lengths too long for exact sums: 17,350,258.99cm at '
        '2.7109779671875cm is 6,400,000 spacings, not one more from '
        'float noise', () {
      final length = Length.exact(
        const Rational(1735025899, 254),
        unit: Unit.centimetre,
      );
      final spacing = Length.exact(
        const Rational(1735025899, 640000000 * 254).reduced *
            const Rational(100),
        unit: Unit.centimetre,
      );
      expect(
        () => length.inches / spacing.inches,
        throwsA(isA<RationalOverflow>()),
        reason: 'the exact ratio does not fit a Rational',
      );
      expect(
        length.preciseTicks / spacing.preciseTicks,
        greaterThan(6400000),
        reason: 'double math leaves the ratio just above the whole number',
      );
      final fence = trades.fenceFor(
        length,
        onCentre: spacing,
        railsPerSection: 1,
      )!;
      expect(fence.sections, 6400000);
      expect(
        trades.spacingCountsFor(length, [spacing]).single.members,
        6400001,
      );
    });

    test('two lengths too long for exact sums round a part of a spacing up: '
        '17,350,258.98cm at 2.7109779671875cm is 6,399,999.996 spacings, '
        'up to 6,400,000', () {
      final length = Length.exact(
        const Rational(1735025898, 254),
        unit: Unit.centimetre,
      );
      final spacing = Length.exact(
        const Rational(1735025899, 640000000 * 254).reduced *
            const Rational(100),
        unit: Unit.centimetre,
      );
      expect(
        () => length.inches / spacing.inches,
        throwsA(isA<RationalOverflow>()),
        reason: 'the exact ratio does not fit a Rational',
      );
      expect(
        trades.spacingCountsFor(length, [spacing]).single.members,
        6400001,
      );
    });
  });
}
