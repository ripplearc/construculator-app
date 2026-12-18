import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:equatable/equatable.dart';

/// One category row of the price list, in whole cents.
class PreviewPriceRow extends Equatable {
  /// The category this row totals.
  final MarkupCategory category;

  /// What the row shows: the category charge, or its cost when the markup is
  /// its own line.
  final int amountCents;

  /// Creates a price row.
  const PreviewPriceRow({required this.category, required this.amountCents});

  @override
  List<Object?> get props => [category, amountCents];
}

/// The markup line that sits between the Subtotal and the Total.
class PreviewMarkupRow extends Equatable {
  /// The rate to print next to "Markup", or null to print "Markup" alone.
  ///
  /// Only one rate for the whole job can be printed, so a dollar amount or a
  /// rate per category has none.
  final double? ratePercent;

  /// The markup on the whole estimate.
  final int amountCents;

  /// Creates a markup row.
  const PreviewMarkupRow({
    required this.ratePercent,
    required this.amountCents,
  });

  @override
  List<Object?> get props => [ratePercent, amountCents];
}

/// The price list at the Summary level: one row per category that has lines,
/// then, when the markup is its own line, a Subtotal and the markup, and
/// always the Total.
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
