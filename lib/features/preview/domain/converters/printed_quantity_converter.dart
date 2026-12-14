/// Turns a quantity into the hundredths it prints as.
///
/// A quantity prints with up to two decimals, rounded half up. It is kept to
/// six decimals first, so a value such as 1.005 does not lose its half to
/// binary rounding. A value with more than six decimals is rounded twice, so
/// 1.0049996 prints as 1.01. A stored hundredth is 10,000 stored units.
class PrintedQuantityConverter {
  PrintedQuantityConverter._();

  /// The decimals a quantity is kept to before it is rounded for printing.
  static const int storedDecimals = 6;

  static const int _printedDecimals = 2;
  static const int _ten = 10;

  static final int _storedPerHundredth = _pow10(
    storedDecimals - _printedDecimals,
  );

  /// The stored units in one whole unit.
  static final int storedPerUnit = _pow10(storedDecimals);

  /// The hundredths in one whole unit.
  static const int hundredthsPerUnit = 100;

  /// Converts [quantity], zero or more and within the limit of a quantity
  /// line, to hundredths: 13.25 is 1325 and 1.005 is 101.
  static int toHundredths(double quantity) {
    final stored = (quantity * storedPerUnit).round();
    return (stored + _storedPerHundredth ~/ 2) ~/ _storedPerHundredth;
  }

  static int _pow10(int exponent) {
    var result = 1;
    for (var i = 0; i < exponent; i++) {
      result *= _ten;
    }
    return result;
  }
}
