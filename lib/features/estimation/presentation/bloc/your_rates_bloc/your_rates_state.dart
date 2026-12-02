part of 'your_rates_bloc.dart';

/// Base sealed class for all "Your rates" states.
sealed class YourRatesState {
  const YourRatesState();
}

/// State while a recents load or search is in flight.
class YourRatesLoading extends YourRatesState {
  const YourRatesLoading();
}

/// State while a load or search runs again after a [YourRatesError], and while
/// a further load or search starts during that retry. Lets the recents and
/// look-up sheets leave their error message on screen, with the button
/// disabled, instead of flashing a spinner.
class YourRatesRetrying extends YourRatesState {
  const YourRatesRetrying();
}

/// State after [YourRatesRefreshRecents] succeeds: up to [_recentsLimit]
/// most-recently-saved entries for the requested category.
class YourRatesLoaded extends YourRatesState {
  const YourRatesLoaded(this.recents);
  final List<YourRateEntry> recents;
}

/// State after a search succeeds: every matching entry, with the trimmed text
/// they answer.
class YourRatesSearchResults extends YourRatesState {
  const YourRatesSearchResults(this.results, this.query);
  final List<YourRateEntry> results;
  final String query;
}

/// State when a recents load or search failed.
class YourRatesError extends YourRatesState {
  const YourRatesError(this.failure);
  final Failure failure;
}

/// State while a [YourRatesSaveRequested] runs, until it ends in one of the
/// save states below. A save that runs past [YourRatesBloc.saveTimeLimit], the
/// company look-up included, ends in [YourRatesSaveFailed].
class YourRatesSaving extends YourRatesState {
  const YourRatesSaving();
}

/// State after [YourRatesSaveRequested] succeeds outright (no collision).
///
/// Not const on purpose: every success must be a new object, because bloc
/// skips an emit that equals the current state, and a second save in one form
/// would otherwise show nothing.
class YourRatesSaveSucceeded extends YourRatesState {
  YourRatesSaveSucceeded(this.saved);

  /// The entry as it was saved, with its id.
  final YourRateEntry saved;
}

/// State after [YourRatesSaveRequested] is rejected because it collides
/// with an existing entry and needs a distinguishing [YourRateEntry.entryLabel]
/// — see [YourRatesRepository.save]'s collision rule. [entry] is the entry
/// that was attempted, with [YourRateEntry.companyId] already resolved, so a
/// retry only needs to add a label to it.
class YourRatesSaveCollision extends YourRatesState {
  const YourRatesSaveCollision(this.entry);
  final YourRateEntry entry;
}

/// State after a labeled [YourRatesSaveRequested] is rejected because the same
/// name and pricing method already have that label. Nothing was written, and
/// [entry] is the entry the caller submitted. The caller either asks to replace
/// the price of the row in [takenBy] with [entry]'s, or lets the user pick
/// another label for it.
class YourRatesSaveLabelTaken extends YourRatesState {
  const YourRatesSaveLabelTaken(this.entry, {this.takenBy});
  final YourRateEntry entry;

  /// The saved row that already has the label, so the caller can offer to
  /// replace its price. Null when the lookup found no such row or failed.
  final YourRateEntry? takenBy;
}

/// State after [YourRatesSaveRequested] fails for any other reason.
class YourRatesSaveFailed extends YourRatesState {
  const YourRatesSaveFailed(this.failure);
  final Failure failure;
}

/// State after [YourRatesSaveRequested] when the signed-in user has no company
/// to save under. Separate from [YourRatesSaveFailed] because the account has
/// no company yet. A retry works only after a company exists.
class YourRatesSaveNoCompany extends YourRatesState {
  const YourRatesSaveNoCompany();
}
