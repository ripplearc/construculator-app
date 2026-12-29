import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:equatable/equatable.dart';

/// The cost and the charged amount of one line, in whole cents.
class MarkupLineAmount extends Equatable {
  /// The id of the `MarkupLine` this amount belongs to.
  final String lineId;

  /// The line cost: quantity times unit price, rounded to the cent.
  final int costCents;

  /// The line cost plus its markup.
  final int amountCents;

  /// The price of one unit once the markup is in it, rounded to the cent, or
  /// null when a flat amount on the whole estimate was spread over the line
  /// amounts, so no unit price adds up to the amount.
  ///
  /// It equals the line's own unit price when the line has no markup.
  final int? unitPriceCents;

  /// Creates a line amount.
  const MarkupLineAmount({
    required this.lineId,
    required this.costCents,
    required this.amountCents,
    required this.unitPriceCents,
  });

  @override
  List<Object?> get props => [lineId, costCents, amountCents, unitPriceCents];
}

/// The lines of one category with the category's cost and charge.
class MarkupCategoryCharge extends Equatable {
  /// The category these lines belong to.
  final MarkupCategory category;

  /// The line amounts, in the order the lines were entered.
  final List<MarkupLineAmount> lines;

  /// Creates a category charge.
  const MarkupCategoryCharge({required this.category, required this.lines});

  /// The sum of the line costs.
  int get costCents => lines.fold(0, (sum, line) => sum + line.costCents);

  /// The sum of the line amounts.
  int get chargeCents => lines.fold(0, (sum, line) => sum + line.amountCents);

  /// The charge minus the cost.
  int get markupCents => chargeCents - costCents;

  @override
  List<Object?> get props => [category, lines];
}

/// The result of applying a markup to an estimate, in whole cents.
class MarkupCharge extends Equatable {
  /// One entry per category, in [MarkupCategory] order, empty ones included.
  final List<MarkupCategoryCharge> categories;

  /// Creates a charge from its categories.
  const MarkupCharge({required this.categories});

  /// The sum of the category costs.
  int get costCents =>
      categories.fold(0, (sum, category) => sum + category.costCents);

  /// The sum of the category charges.
  int get chargeCents =>
      categories.fold(0, (sum, category) => sum + category.chargeCents);

  /// The charge minus the cost.
  int get markupCents => chargeCents - costCents;

  @override
  List<Object?> get props => [categories];
}
