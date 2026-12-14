import 'package:intl/intl.dart';

/// Formats the markup rate printed next to "Markup".
class PreviewRateFormatter {
  PreviewRateFormatter._();

  /// Formats [ratePercent] with up to two decimals: 15 as "15", 12.5 as
  /// "12.5".
  static String format(double ratePercent, String locale) =>
      NumberFormat('#,##0.##', locale).format(ratePercent);
}
