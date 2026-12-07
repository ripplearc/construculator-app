import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:equatable/equatable.dart';

/// One cost line as the markup maths sees it.
///
/// [unitPriceCents] already carries burden, and [quantity] already carries
/// waste. A delivery fee is its own line with a quantity of 1.
class MarkupLine extends Equatable {
  /// Identifies the line in the result.
  final String id;

  /// The category whose markup applies to this line.
  final MarkupCategory category;

  /// How many units the line has, for example `410.67` ft².
  final double quantity;

  /// The price of one unit in whole cents.
  final int unitPriceCents;

  /// Creates a cost line.
  const MarkupLine({
    required this.id,
    required this.category,
    required this.quantity,
    required this.unitPriceCents,
  });

  @override
  List<Object?> get props => [id, category, quantity, unitPriceCents];
}
