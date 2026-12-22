part of 'estimate_summary_bloc.dart';

/// Base class for [EstimateSummaryBloc] states.
sealed class EstimateSummaryState extends Equatable {
  const EstimateSummaryState();
}

/// Before the first load.
class EstimateSummaryInitial extends EstimateSummaryState {
  const EstimateSummaryInitial();

  @override
  List<Object?> get props => [];
}

/// While the estimate is loading.
class EstimateSummaryLoading extends EstimateSummaryState {
  const EstimateSummaryLoading();

  @override
  List<Object?> get props => [];
}

/// The estimate loaded.
class EstimateSummaryLoaded extends EstimateSummaryState {
  const EstimateSummaryLoaded(this.estimate, this.charge);

  /// The loaded estimate. Its `totalCost` is the cost, with no markup.
  final CostEstimate estimate;

  /// The cost, markup and total of [estimate] from its saved markup.
  final EstimateCharge charge;

  @override
  List<Object?> get props => [estimate, charge];
}

/// The estimate could not be loaded.
class EstimateSummaryFailure extends EstimateSummaryState {
  const EstimateSummaryFailure(this.failure);

  /// Why the load failed.
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
