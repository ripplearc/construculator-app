import 'dart:math' as math;

import 'package:construculator/libraries/calculator_engine/models/quantity.dart';
import 'package:construculator/libraries/calculator_engine/models/unit.dart';
import 'package:equatable/equatable.dart';

/// The decimals typed on the way to a value, which its text keeps (number
/// display rules of 17 December 2026, part N3: "a result never shows fewer
/// decimals than the user typed"): 1.5yd³ + 0.734yd³ reads 2.234yd³ and
/// 3.375yd³ × 1 reads 3.375yd³, where two decimals would read 3.38yd³.
///
/// They count only while the value is read in its home unit, the one it
/// first appeared in: that 3.375yd³ reads 91.13ft³ after the Feet key and
/// 3.375yd³ again after Yards. So the text depends on the value, its unit
/// and its calculation, never on the keys tapped on the way.
final class TypedDecimals extends Equatable {
  /// No typed decimals: a whole number, a fraction, a feet-inch entry, an
  /// angle typed as degrees, minutes and seconds, and every setting.
  static const TypedDecimals none = TypedDecimals._(0, null, null);

  /// The largest count of digits after the point among the numbers typed on
  /// the way, without the zeros at the end: 3 for 0.074, 1 for 1.50.
  final int count;

  /// The unit the value first appeared in, or `null` for a value with no
  /// unit, a plain number or an angle, whose decimals always count. Decimal
  /// feet and feet with inches are one unit, feet.
  final Unit? homeUnit;

  /// The spelling an angle was typed in, which is to an angle what the home
  /// unit is to a length: a typed 30.125° keeps its decimals in degrees and
  /// not as a grade. `null` where the decimals count in every spelling, as
  /// those of a pitch worked out from a rise and a run do.
  final AngleSpelling? homeSpelling;

  const TypedDecimals._(this.count, this.homeUnit, this.homeSpelling);

  /// [count] decimals typed for a value that first appeared in [unit], or
  /// for an angle typed in [spelling]; a count of zero is [none], whatever
  /// the unit.
  factory TypedDecimals(int count, {Unit? unit, AngleSpelling? spelling}) =>
      count == 0 ? none : TypedDecimals._(count, _home(unit), spelling);

  /// The decimals that count while the value is read in [unit]: all of them
  /// in the home unit, none in any other.
  int countIn(Unit? unit) => _home(unit) == homeUnit ? count : 0;

  /// The decimals that count in the text of [value], in the unit or the
  /// spelling it is read in.
  int countFor(Quantity value) => switch (value) {
    Angle(:final spelling) when homeSpelling != null =>
      spelling == homeSpelling ? count : 0,
    _ => countIn(value.unit),
  };

  /// The decimals of a value the chain works out in [before], once it lands
  /// in [after]: a value still in its home unit first appears there, so
  /// [after] is its home, and one a unit key had moved away keeps the home
  /// it had.
  TypedDecimals withUnitChanged(Unit? before, Unit? after) =>
      _home(before) == homeUnit
      ? TypedDecimals(count, unit: after, spelling: homeSpelling)
      : this;

  /// The decimals typed in [digits], the digits of one typed number: 3 in
  /// 0.074, 1 in 1.50 and 0 in 12.
  static int countOf(String digits) {
    final point = digits.indexOf('.');
    if (point < 0) return 0;
    final lastDigit = digits.lastIndexOf(_nonZeroDigit);
    return math.max(0, lastDigit - point);
  }

  static final RegExp _nonZeroDigit = RegExp('[1-9]');

  static Unit? _home(Unit? unit) => unit == Unit.footInch ? Unit.foot : unit;

  @override
  List<Object?> get props => [count, homeUnit, homeSpelling];
}
