import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/quantity_unit.dart';
import 'package:equatable/equatable.dart';

/// A line of the Quantities document.
class PreviewQuantityRow extends Equatable {
  /// The name printed on the line.
  final String name;

  /// The exact quantity, with no waste.
  final double quantity;

  /// The unit of [quantity] and of [orderQuantity].
  final QuantityUnit unit;

  /// The whole number to order, or null when the line prints no order line.
  final int? orderQuantity;

  /// Creates a row.
  const PreviewQuantityRow({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.orderQuantity,
  });

  @override
  List<Object?> get props => [name, quantity, unit, orderQuantity];
}

/// A category heading and its rows.
class PreviewQuantitySection extends Equatable {
  /// The category the rows belong to.
  final MarkupCategory category;

  /// The rows, in the order they were entered.
  final List<PreviewQuantityRow> rows;

  /// Creates a section.
  const PreviewQuantitySection({required this.category, required this.rows});

  @override
  List<Object?> get props => [category, rows];
}

/// The body of the Quantities level: the categories that have lines, in the
/// fixed order Materials, Labor, Equipment.
class PreviewQuantityList extends Equatable {
  /// The sections, empty categories left out.
  final List<PreviewQuantitySection> sections;

  /// Creates a quantity list.
  const PreviewQuantityList({required this.sections});

  @override
  List<Object?> get props => [sections];
}
