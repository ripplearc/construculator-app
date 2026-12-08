import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity_row_fields.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const valueColumn = 'value';
  const dimensionColumn = 'dim';
  const unitColumn = 'unit';

  Map<String, Object?> rowOf(Quantity value) => {
    valueColumn: QuantityRowFields.magnitude(value),
    dimensionColumn: value.dimension.name,
    unitColumn: QuantityRowFields.unitName(value),
  };

  Quantity? read(Map<String, Object?> row) => QuantityRowFields.quantity(
    row,
    valueColumn: valueColumn,
    dimensionColumn: dimensionColumn,
    unitColumn: unitColumn,
    rowName: 'session',
  );

  Matcher unreadable(String column) => throwsA(
    isA<FormatException>().having(
      (error) => error.message,
      'message',
      'Unreadable session row: $column',
    ),
  );

  group('QuantityRowFields', () {
    test('every dimension is laid flat and read back as the same quantity, '
        'in the unit it was spelled in', () {
      final values = <Quantity>[
        Length.computed(1536.5, unit: Unit.foot),
        const Area(2654208, unit: Unit.yard),
        const Volume(2, unit: Unit.yard),
        const Weight(603000, unit: Unit.ton),
        const Angle(38.5),
        const Scalar(12.25),
      ];
      for (final value in values) {
        expect(read(rowOf(value)), value, reason: '$value');
      }
    });

    test('the magnitude is the canonical one of each dimension', () {
      expect(
        QuantityRowFields.magnitude(Length.computed(768.25, unit: Unit.inch)),
        768.25,
      );
      expect(QuantityRowFields.magnitude(const Area(147456)), 147456);
      expect(QuantityRowFields.magnitude(const Volume(2.5)), 2.5);
      expect(QuantityRowFields.magnitude(const Weight(4050)), 4050);
      expect(QuantityRowFields.magnitude(const Angle(45)), 45);
      expect(QuantityRowFields.magnitude(const Scalar(-3)), -3);
    });

    test('an angle, a bare number and no value have no unit name', () {
      expect(QuantityRowFields.unitName(const Angle(45)), isNull);
      expect(QuantityRowFields.unitName(const Scalar(3)), isNull);
      expect(QuantityRowFields.unitName(null), isNull);
      expect(QuantityRowFields.unitName(const Volume(1)), 'foot');
    });

    test('a row with no dimension holds no quantity', () {
      expect(read({valueColumn: null, dimensionColumn: null}), isNull);
    });

    test('a column that cannot be read is a format error naming the row and '
        'the column', () {
      expect(
        () => read({dimensionColumn: 'length', valueColumn: 'x'}),
        unreadable(valueColumn),
      );
      expect(
        () => read({dimensionColumn: 'colour', valueColumn: 1}),
        unreadable(dimensionColumn),
      );
      expect(
        () => read({dimensionColumn: 7, valueColumn: 1}),
        unreadable(dimensionColumn),
      );
      expect(
        () => read({
          dimensionColumn: 'length',
          valueColumn: 1,
          unitColumn: 'furlong',
        }),
        unreadable(unitColumn),
      );
      expect(
        () => read({dimensionColumn: 'weight', valueColumn: 1}),
        unreadable(unitColumn),
      );
    });

    test('an angle and a bare number are read without a unit column', () {
      expect(
        read({dimensionColumn: 'angle', valueColumn: 30}),
        const Angle(30),
      );
      expect(
        read({dimensionColumn: 'scalar', valueColumn: 2}),
        const Scalar(2),
      );
    });
  });
}
