import 'package:construculator/libraries/calculator_engine/models/dimension.dart';
import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';

/// How a [Quantity] is laid flat in a table row: its dimension's name, its
/// canonical magnitude and the unit it was spelled in, and how it is read
/// back.
///
/// The one place that knows the row layout of a quantity, so a store that
/// keeps one (the calculator's history today) and the next change to
/// [Quantity] meet in one file. The column names are the caller's, and so
/// is the row's name in the [FormatException] a column that cannot be read
/// throws.
abstract final class QuantityRowFields {
  /// The canonical magnitude of [value]: a length's precise ticks, an
  /// area's square ticks, a volume's cubic feet, a weight's hundredths of a
  /// pound, an angle's degrees, a bare number itself, an amount of money's
  /// cents.
  static double magnitude(Quantity value) => switch (value) {
    Length() => value.preciseTicks,
    Area() => value.squareTicks,
    Volume() => value.cubicFeet,
    Weight() => value.hundredthsOfPound,
    Angle() => value.degrees,
    Scalar() => value.value,
    Money() => value.cents,
  };

  /// The name of the unit [value] is spelled in, or `null` for an angle, a
  /// bare number, an amount of money or no value.
  static String? unitName(Quantity? value) => switch (value) {
    Length(:final unit) ||
    Area(:final unit) ||
    Volume(:final unit) ||
    Weight(:final unit) => unit.name,
    Angle() || Scalar() || Money() || null => null,
  };

  /// The quantity laid flat in [row] under [valueColumn], [dimensionColumn]
  /// and [unitColumn], or `null` when the dimension column is empty. A
  /// column that cannot be read is a [FormatException] naming [rowName]
  /// and the column.
  static Quantity? quantity(
    Map<String, Object?> row, {
    required String valueColumn,
    required String dimensionColumn,
    required String unitColumn,
    required String rowName,
  }) {
    final dimension = _optionalText(row, dimensionColumn, rowName);
    if (dimension == null) return null;
    final magnitude = row[valueColumn];
    if (magnitude is! num) {
      throw FormatException('Unreadable $rowName row: $valueColumn');
    }
    final value = magnitude.toDouble();
    Unit readUnit() => unit(row, unitColumn, rowName: rowName);
    return switch (Dimension.values.asNameMap()[dimension]) {
      Dimension.length => Length.computed(value, unit: readUnit()),
      Dimension.area => Area(value, unit: readUnit()),
      Dimension.volume => Volume(value, unit: readUnit()),
      Dimension.weight => Weight(value, unit: readUnit()),
      Dimension.angle => Angle(value),
      Dimension.scalar => Scalar(value),
      Dimension.money => Money(value),
      null => throw FormatException(
        'Unreadable $rowName row: $dimensionColumn',
      ),
    };
  }

  /// The unit named in [column] of [row]. A name this build does not know,
  /// or no name, is a [FormatException] naming [rowName] and the column.
  static Unit unit(
    Map<String, Object?> row,
    String column, {
    required String rowName,
  }) =>
      Unit.values.asNameMap()[_optionalText(row, column, rowName)] ??
      (throw FormatException('Unreadable $rowName row: $column'));

  static String? _optionalText(
    Map<String, Object?> row,
    String column,
    String rowName,
  ) => switch (row[column]) {
    final String text => text,
    null => null,
    _ => throw FormatException('Unreadable $rowName row: $column'),
  };
}
