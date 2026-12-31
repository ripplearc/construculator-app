import 'package:construculator/features/preview/domain/entities/markup_line_entity.dart';
import 'package:construculator/features/preview/domain/entities/quantity_line_entity.dart';
import 'package:equatable/equatable.dart';

/// The lines of one estimate that the Preview document is made from, all from
/// the same read of its cost lines.
class PreviewLines extends Equatable {
  /// The lines the prices are worked out from.
  final List<MarkupLine> markupLines;

  /// The lines the Quantities level prints.
  final List<QuantityLine> quantityLines;

  /// Creates the lines of a document.
  const PreviewLines({required this.markupLines, required this.quantityLines});

  @override
  List<Object?> get props => [markupLines, quantityLines];
}
