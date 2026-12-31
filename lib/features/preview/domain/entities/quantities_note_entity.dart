import 'package:equatable/equatable.dart';

/// What the blue note of the Quantities level says about the saved markup.
sealed class QuantitiesNote extends Equatable {
  /// Creates a note.
  const QuantitiesNote();

  @override
  List<Object?> get props => [];
}

/// The estimate has no markup, so the client simply gets no prices.
class QuantitiesNoteNoMarkup extends QuantitiesNote {
  /// Creates the note.
  const QuantitiesNoteNoMarkup();
}

/// One percentage covers the whole job.
class QuantitiesNotePercentMarkup extends QuantitiesNote {
  /// The saved percentage, for example 15.
  final double ratePercent;

  /// Creates the note for [ratePercent].
  const QuantitiesNotePercentMarkup(this.ratePercent);

  @override
  List<Object?> get props => [ratePercent];
}

/// One dollar amount covers the whole job.
class QuantitiesNoteAmountMarkup extends QuantitiesNote {
  /// The saved amount in whole cents.
  final int amountCents;

  /// Creates the note for [amountCents].
  const QuantitiesNoteAmountMarkup(this.amountCents);

  @override
  List<Object?> get props => [amountCents];
}

/// Each category has its own markup.
class QuantitiesNotePerCategoryMarkup extends QuantitiesNote {
  /// Creates the note.
  const QuantitiesNotePerCategoryMarkup();
}
