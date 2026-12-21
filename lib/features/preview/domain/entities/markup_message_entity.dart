import 'package:construculator/features/preview/domain/entities/applied_markup_entity.dart';
import 'package:construculator/features/preview/domain/entities/markup_category.dart';
import 'package:construculator/features/preview/domain/entities/markup_change_source.dart';
import 'package:construculator/features/preview/domain/entities/markup_rate_entity.dart';
import 'package:equatable/equatable.dart';

/// What the blue message under a markup change says.
enum MarkupMessageKind {
  /// A rate was added to the prices.
  rateAdded,

  /// A flat amount was added as its own line.
  rateAddedOwnLine,

  /// A flat amount was split across the line prices.
  rateSplitAcrossPrices,

  /// The markup was removed.
  removed,

  /// The prices now use the per-category rates.
  perCategoryOn,

  /// The prices now use the Overall rate again.
  overallOn,

  /// One category rate was applied.
  categoryApplied,

  /// A category rate was typed but the form closed without Apply.
  categoryNotApplied,

  /// A change could not be saved.
  saveFailed,
}

/// The blue message that follows a markup change, with the setting its link
/// returns to.
class MarkupMessage extends Equatable {
  /// What the message says.
  final MarkupMessageKind kind;

  /// The rate the message names, or null when it names none.
  final MarkupRate? rate;

  /// The category the message names, or null when it names none.
  final MarkupCategory? category;

  /// The setting the "Back to" link returns to, or null when the message has
  /// no such link.
  final AppliedMarkup? undoTo;

  /// The setting the "Apply" or "try again" link puts on the estimate.
  final AppliedMarkup? pending;

  /// Where the failed change came from, so a retry saves it the same way, or
  /// null when the message is not a failed change.
  final MarkupChangeSource? source;

  /// Creates a message.
  const MarkupMessage({
    required this.kind,
    this.rate,
    this.category,
    this.undoTo,
    this.pending,
    this.source,
  });

  @override
  List<Object?> get props => [kind, rate, category, undoTo, pending, source];
}
