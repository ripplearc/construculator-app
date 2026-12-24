import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Chip', () {
    test('an input chip copies with fields cleared or kept', () {
      const chip = ValueChip(
        key: 'Length',
        operator: Operator.add,
        entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
        exact: (
          value: Length(16896, unit: Unit.foot),
          spelled: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
          typed: TypedDecimals.none,
          typedDegrees: null,
        ),
      );
      final cleared = chip.copyWith(
        key: () => null,
        operator: () => null,
        exact: () => null,
        isActive: false,
      );
      expect(
        cleared,
        const ValueChip(
          entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
          isActive: false,
        ),
      );
      expect(chip.copyWith(), chip);
    });

    test('two chips typed under different ton definitions are not equal', () {
      const entry = EntryBuffer([Token(digits: '78', unit: Unit.ton)]);
      const shortTon = ValueChip(entry: entry, poundsPerTon: 2000);
      const longTon = ValueChip(entry: entry, poundsPerTon: 2240);
      expect(shortTon, isNot(equals(longTon)));
      expect(shortTon, const ValueChip(entry: entry, poundsPerTon: 2000));
    });

    test('a result chip and an error chip compare by what they carry', () {
      final key = 'Calc${int.parse('0') == 0 ? '' : 'x'}';
      expect(
        ResultChip(key: key, value: const Scalar(14), operator: Operator.add),
        const ResultChip(
          key: 'Calc',
          value: Scalar(14),
          operator: Operator.add,
        ),
      );
      // ignore: prefer_const_constructors
      final error = ErrorChip(CalculationError.divisionByZero);
      expect(error, const ErrorChip(CalculationError.divisionByZero));
    });

    test('operators spell the four glyphs', () {
      expect(Operator.values.map((o) => o.symbol), ['×', '÷', '+', '−']);
    });
  });
}
