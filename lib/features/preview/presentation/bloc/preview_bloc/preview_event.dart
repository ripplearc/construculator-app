part of 'preview_bloc.dart';

/// Base class for [PreviewBloc] events.
sealed class PreviewEvent extends Equatable {
  const PreviewEvent();
}

/// Fired when the page opens, to load the document of an estimate and keep it
/// current.
class PreviewStarted extends PreviewEvent {
  /// Creates the event for [estimateId].
  const PreviewStarted(this.estimateId);

  /// The estimate to preview.
  final String estimateId;

  @override
  List<Object?> get props => [estimateId];
}

/// Fired when the user taps a level on the level switch.
class PreviewDetailLevelSelected extends PreviewEvent {
  /// Creates the event for [level].
  const PreviewDetailLevelSelected(this.level);

  /// The level the user chose.
  final EstimateDetailLevel level;

  @override
  List<Object?> get props => [level];
}
