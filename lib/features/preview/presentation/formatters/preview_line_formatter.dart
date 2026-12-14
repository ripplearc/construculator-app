import 'package:construculator/features/preview/domain/entities/preview_price_list_entity.dart';
import 'package:construculator/features/preview/presentation/formatters/preview_money_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations.dart';
import 'package:intl/intl.dart';

/// Writes the second line of a Detailed line, under its name.
class PreviewLineFormatter {
  PreviewLineFormatter._();

  /// The quantity of [line], with its price when it has one: `410.67 ft²`,
  /// `16 h at $52.00/h` or `4 days at $145.00/day + $85.00 delivery`.
  static String format(PreviewPriceLine line, AppLocalizations l10n) {
    final quantity = _quantity(line, l10n);
    final unitPrice = line.unitPriceCents;
    if (unitPrice == null) return quantity;
    final price = PreviewMoneyFormatter.format(unitPrice, l10n.localeName);
    final deliveryFee = line.deliveryFeeCents;
    if (deliveryFee == null) {
      return l10n.previewLineAtRate(quantity, price, line.rateUnit);
    }
    return l10n.previewLineAtRateWithDelivery(
      quantity,
      price,
      line.rateUnit,
      PreviewMoneyFormatter.format(deliveryFee, l10n.localeName),
    );
  }

  static String _quantity(PreviewPriceLine line, AppLocalizations l10n) {
    final number = NumberFormat(
      '#,##0.##',
      l10n.localeName,
    ).format(line.quantity);
    if (line.quantityUnit.isEmpty) return number;
    return l10n.previewLineQuantityWithUnit(number, line.quantityUnit);
  }
}
