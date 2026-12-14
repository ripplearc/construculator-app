import 'package:construculator/features/preview/domain/converters/printed_quantity_converter.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/preview_quantity_list_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';

/// Builds the Quantities list from the cost lines.
///
/// A quantity prints exact. A line sold by count also gets an order line: its
/// quantity plus its waste, rounded up to a whole unit. The order line shows
/// only when the order is more than the quantity as it prints.
class QuantityListMapper {
  static const int _basisPointsPerPercent = 100;
  static const int _wholeBasisPoints = 10000;

  /// Creates a mapper.
  const QuantityListMapper();

  /// Maps [lines] to sections in [MarkupCategory] order, leaving out the
  /// categories with no line.
  PreviewQuantityList map(List<QuantityLine> lines) {
    return PreviewQuantityList(
      sections: [
        for (final category in MarkupCategory.values)
          if (lines.any((line) => line.category == category))
            PreviewQuantitySection(
              category: category,
              rows: [
                for (final line in lines)
                  if (line.category == category) _rowOf(line),
              ],
            ),
      ],
    );
  }

  PreviewQuantityRow _rowOf(QuantityLine line) => PreviewQuantityRow(
    name: line.name,
    quantity: line.quantity,
    unit: line.unit,
    orderQuantity: line.unit.soldByCount ? _orderLine(line) : null,
  );

  int? _orderLine(QuantityLine line) {
    final stored = (line.quantity * PrintedQuantityConverter.storedPerUnit)
        .round();
    final basisPoints = (line.wastePercent * _basisPointsPerPercent).round();
    final numerator = stored * (_wholeBasisPoints + basisPoints);
    final denominator =
        _wholeBasisPoints * PrintedQuantityConverter.storedPerUnit;
    final order = (numerator + denominator - 1) ~/ denominator;
    final printed = PrintedQuantityConverter.toHundredths(line.quantity);
    return order * PrintedQuantityConverter.hundredthsPerUnit > printed
        ? order
        : null;
  }
}
