import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:equatable/equatable.dart';

/// Everything the Preview document is made from.
///
/// A copy of it is kept when an estimate is sent. Two contents that are equal
/// print the same document, so an undone change leaves the estimate unchanged.
/// The quantity lines only count at the Quantities level, the only level that
/// prints them.
class PreviewContent extends Equatable {
  /// The estimate's name, printed under the company name.
  final String estimateName;

  /// The cost lines the prices are worked out from.
  final List<MarkupLine> lines;

  /// The cost lines the Quantities level prints.
  final List<QuantityLine> quantityLines;

  /// The markup applied to [lines].
  final MarkupConfiguration markupConfiguration;

  /// Whether the markup is printed as its own line.
  final bool showMarkup;

  /// The detail level the document is shown at.
  final EstimateDetailLevel detailLevel;

  /// The company name in the letterhead, or null while it is not set.
  final String? companyName;

  /// The name under "Prepared for", or null while it is not set.
  final String? preparedForName;

  /// The scope of work text, or null while it is empty.
  final String? scopeOfWork;

  /// The terms text, or null while it is empty.
  final String? terms;

  /// Creates the content of a document.
  const PreviewContent({
    required this.estimateName,
    required this.lines,
    required this.quantityLines,
    required this.markupConfiguration,
    required this.showMarkup,
    required this.detailLevel,
    this.companyName,
    this.preparedForName,
    this.scopeOfWork,
    this.terms,
  });

  @override
  List<Object?> get props => [
    estimateName,
    lines,
    if (detailLevel == EstimateDetailLevel.quantities) quantityLines,
    markupConfiguration,
    showMarkup,
    detailLevel,
    companyName,
    preparedForName,
    scopeOfWork,
    terms,
  ];
}
