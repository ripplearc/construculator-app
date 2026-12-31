import 'package:construculator/features/preview/domain/converters/printed_quantity_converter.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';

/// Prints a quantity and its unit as the Quantities document shows them.
///
/// A number has up to two decimals, no trailing zeros, rounded half up, and a
/// comma between thousands: 1240.5 prints as "1,240.5". A unit written as a
/// word is singular only when the printed number is exactly 1, so 0, 0.5 and
/// 1.5 take the plural. A short form or a symbol never changes.
class PreviewQuantityFormatter {
  PreviewQuantityFormatter._();

  /// Formats [quantity] with up to two decimals: 13.25 as "13.25", 3 as "3".
  static String number(double quantity, String locale) =>
      NumberFormat('#,##0.##', locale).format(_printed(quantity));

  /// Formats [quantity] and [unit] together, for example "13.25 sheets",
  /// "1 sheet" or "410.67 ft²".
  static String withUnit(
    double quantity,
    QuantityUnit unit,
    AppLocalizations l10n,
  ) {
    return '${number(quantity, l10n.localeName)} ${_unitText(unit, _printed(quantity), l10n)}';
  }

  /// Formats a whole [orderQuantity] of [unit], for example "15 sheets".
  static String orderWithUnit(
    int orderQuantity,
    QuantityUnit unit,
    AppLocalizations l10n,
  ) => withUnit(orderQuantity.toDouble(), unit, l10n);

  static double _printed(double quantity) =>
      PrintedQuantityConverter.toHundredths(quantity) /
      PrintedQuantityConverter.hundredthsPerUnit;

  static String _unitText(
    QuantityUnit unit,
    double printedCount,
    AppLocalizations l10n,
  ) => switch (unit) {
    QuantityUnit.meters => l10n.previewUnitSymbolMeters,
    QuantityUnit.squareMeters => l10n.previewUnitSymbolSquareMeters,
    QuantityUnit.cubicMeters => l10n.previewUnitSymbolCubicMeters,
    QuantityUnit.kilograms => l10n.previewUnitSymbolKilograms,
    QuantityUnit.tons => l10n.previewUnitSymbolTons,
    QuantityUnit.liters => l10n.previewUnitSymbolLiters,
    QuantityUnit.hours => l10n.previewUnitSymbolHours,
    QuantityUnit.feet => l10n.previewUnitSymbolFeet,
    QuantityUnit.inches => l10n.previewUnitSymbolInches,
    QuantityUnit.yards => l10n.previewUnitSymbolYards,
    QuantityUnit.linearFeet => l10n.previewUnitSymbolLinearFeet,
    QuantityUnit.squareFeet => l10n.previewUnitSymbolSquareFeet,
    QuantityUnit.squareYards => l10n.previewUnitSymbolSquareYards,
    QuantityUnit.cubicFeet => l10n.previewUnitSymbolCubicFeet,
    QuantityUnit.cubicYards => l10n.previewUnitSymbolCubicYards,
    QuantityUnit.gallons => l10n.previewUnitSymbolGallons,
    QuantityUnit.pounds => l10n.previewUnitSymbolPounds,
    QuantityUnit.shortTons => l10n.previewUnitSymbolShortTons,
    QuantityUnit.pieces => l10n.previewUnitWordPieces(printedCount),
    QuantityUnit.days => l10n.previewUnitWordDays(printedCount),
    QuantityUnit.weeks => l10n.previewUnitWordWeeks(printedCount),
    QuantityUnit.boxes => l10n.previewUnitWordBoxes(printedCount),
    QuantityUnit.bags => l10n.previewUnitWordBags(printedCount),
    QuantityUnit.rolls => l10n.previewUnitWordRolls(printedCount),
    QuantityUnit.sheets => l10n.previewUnitWordSheets(printedCount),
    QuantityUnit.pairs => l10n.previewUnitWordPairs(printedCount),
    QuantityUnit.dozens => l10n.previewUnitWordDozens(printedCount),
    QuantityUnit.bundles => l10n.previewUnitWordBundles(printedCount),
    QuantityUnit.pallets => l10n.previewUnitWordPallets(printedCount),
    QuantityUnit.tubes => l10n.previewUnitWordTubes(printedCount),
    QuantityUnit.squares => l10n.previewUnitWordSquares(printedCount),
  };
}
