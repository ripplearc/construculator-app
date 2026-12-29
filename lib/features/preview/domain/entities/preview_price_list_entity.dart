import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:equatable/equatable.dart';

/// One line of the Detailed level, in whole cents.
///
/// A line prints its name and its amount, and under them its quantity, with
/// its unit price when it has one.
class PreviewPriceLine extends Equatable {
  /// Identifies the line.
  final String id;

  /// The name the line prints.
  final String name;

  /// The quantity the line prints, without waste.
  final double quantity;

  /// The unit printed after [quantity], for example `ft²` or `days`.
  final String quantityUnit;

  /// What the line shows: its cost plus its markup, or its cost alone when
  /// the markup is its own line. A delivery fee is part of it.
  final int amountCents;

  /// The price of one unit to print next to [quantity], or null to print the
  /// quantity alone: on a Materials line, and where the markup is spread over
  /// the line amounts.
  final int? unitPriceCents;

  /// The unit printed after [unitPriceCents], for example `h` or `day`.
  final String rateUnit;

  /// The delivery fee to print after the unit price, or null when there is
  /// none or the unit price is not printed.
  final int? deliveryFeeCents;

  /// Creates a price line.
  const PreviewPriceLine({
    required this.id,
    required this.name,
    required this.quantity,
    required this.quantityUnit,
    required this.amountCents,
    required this.unitPriceCents,
    required this.rateUnit,
    required this.deliveryFeeCents,
  });

  @override
  List<Object?> get props => [
    id,
    name,
    quantity,
    quantityUnit,
    amountCents,
    unitPriceCents,
    rateUnit,
    deliveryFeeCents,
  ];
}

/// One category row of the price list, in whole cents.
class PreviewPriceRow extends Equatable {
  /// The category this row totals.
  final MarkupCategory category;

  /// What the row shows: the category charge, or its cost when the markup is
  /// its own line.
  final int amountCents;

  /// The lines under the category, in the order they were created. Empty at
  /// the Summary level, which is how a screen tells the two levels apart.
  final List<PreviewPriceLine> lines;

  /// Creates a price row.
  const PreviewPriceRow({
    required this.category,
    required this.amountCents,
    this.lines = const [],
  });

  @override
  List<Object?> get props => [category, amountCents, lines];
}

/// How the markup of the whole estimate was set.
enum PreviewMarkupBasis {
  /// One percentage for the whole job.
  rate,

  /// One dollar amount for the whole job.
  amount,

  /// A rate or a dollar amount for each category.
  perCategory,
}

/// What one category adds to the price when the markup is set per category.
class PreviewCategoryRate extends Equatable {
  /// The category this rate belongs to.
  final MarkupCategory category;

  /// The percentage of the category, or null when the category has a dollar
  /// rate.
  final double? percent;

  /// What the category adds in cents, or null when the category has a
  /// percentage rate. A dollar rate prints this amount, never the one typed.
  final int? amountCents;

  /// A category with a percentage rate.
  const PreviewCategoryRate.percent({
    required this.category,
    required double this.percent,
  }) : amountCents = null;

  /// A category with a dollar rate, which adds [amountCents].
  const PreviewCategoryRate.amount({
    required this.category,
    required int this.amountCents,
  }) : percent = null;

  @override
  List<Object?> get props => [category, percent, amountCents];
}

/// The markup line that sits between the Subtotal and the Total.
class PreviewMarkupRow extends Equatable {
  /// The rate to print next to "Markup", or null to print "Markup" alone.
  ///
  /// Only one rate for the whole job can be printed, so a dollar amount or a
  /// rate per category has none. A rate per category is in [categoryRates].
  final double? ratePercent;

  /// The markup on the whole estimate.
  final int amountCents;

  /// How the markup was set.
  final PreviewMarkupBasis basis;

  /// The rate of each category that has lines, in category order, or empty
  /// unless [basis] is [PreviewMarkupBasis.perCategory].
  final List<PreviewCategoryRate> categoryRates;

  /// Creates a markup row.
  const PreviewMarkupRow({
    required this.ratePercent,
    required this.amountCents,
    required this.basis,
    this.categoryRates = const [],
  });

  @override
  List<Object?> get props => [ratePercent, amountCents, basis, categoryRates];
}

/// The price list of the Summary and Detailed levels: one row per category
/// that has lines, then, when the markup is its own line, a Subtotal and the
/// markup, and always the Total.
class PreviewPriceList extends Equatable {
  /// The category rows in [MarkupCategory] order, empty categories left out.
  final List<PreviewPriceRow> rows;

  /// The sum of the rows, or null when the markup is in the prices.
  final int? subtotalCents;

  /// The markup line, or null when the markup is in the prices.
  final PreviewMarkupRow? markup;

  /// What the client pays: the cost plus the markup.
  final int totalCents;

  /// Creates a price list.
  const PreviewPriceList({
    required this.rows,
    required this.subtotalCents,
    required this.markup,
    required this.totalCents,
  });

  @override
  List<Object?> get props => [rows, subtotalCents, markup, totalCents];
}
