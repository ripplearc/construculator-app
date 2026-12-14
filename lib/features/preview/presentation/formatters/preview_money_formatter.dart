import 'package:construculator/libraries/formatting/display_formatter.dart';

/// Formats whole cents as the dollar amounts the document prints.
class PreviewMoneyFormatter {
  PreviewMoneyFormatter._();

  static const int _centsPerDollar = 100;

  /// Formats [cents] as dollars, for example 165423 as "$1,654.23".
  static String format(int cents, String locale) =>
      DisplayFormatter.formatCurrency(cents / _centsPerDollar, locale: locale);
}
