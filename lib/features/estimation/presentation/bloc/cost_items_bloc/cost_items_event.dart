part of 'cost_items_bloc.dart';

/// Base class for [CostItemsBloc] events.
sealed class CostItemsEvent extends Equatable {
  const CostItemsEvent();
}

/// An event that loads the cost lines. A newer one cancels the one still
/// running.
sealed class CostItemsLinesEvent extends CostItemsEvent {
  const CostItemsLinesEvent();
}

/// Fired to load the cost lines of an estimate.
class CostItemsRequested extends CostItemsLinesEvent {
  const CostItemsRequested(this.estimateId);

  /// The estimate to load the cost lines of.
  final String estimateId;

  @override
  List<Object?> get props => [estimateId];
}

/// Fired to reload the estimate last requested, for example after a line is
/// added. Ignored until an estimate has been requested.
class CostItemsRefreshed extends CostItemsLinesEvent {
  const CostItemsRefreshed();

  @override
  List<Object?> get props => [];
}

/// Fired to read the unfinished line again, for example after a cost form
/// closes without a change to the saved lines. It keeps the loaded lines and
/// does not cancel a load of them. While no lines are loaded it changes
/// nothing, since the load that ends that reads the line too.
class CostItemsUnfinishedLineRefreshed extends CostItemsEvent {
  const CostItemsUnfinishedLineRefreshed();

  @override
  List<Object?> get props => [];
}

class _CostItemsSyncChanged extends CostItemsEvent {
  const _CostItemsSyncChanged();

  @override
  List<Object?> get props => [];
}
