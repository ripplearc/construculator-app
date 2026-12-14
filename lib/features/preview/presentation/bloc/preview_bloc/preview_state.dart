part of 'preview_bloc.dart';

/// Base class for [PreviewBloc] states.
sealed class PreviewState extends Equatable {
  const PreviewState();

  @override
  List<Object?> get props => [];
}

/// The page is waiting for the first document.
class PreviewLoading extends PreviewState {
  /// Creates the state.
  const PreviewLoading();
}

/// The document could not be loaded.
class PreviewFailure extends PreviewState {
  /// Creates the state for [failure].
  const PreviewFailure(this.failure);

  /// What went wrong.
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// The document is ready to show.
class PreviewLoaded extends PreviewState {
  /// Creates the state.
  const PreviewLoaded({
    required this.level,
    required this.document,
    required this.sendStatus,
    this.quantitiesNote,
    this.levelSaveFailure,
  });

  /// The level the switch shows as chosen.
  final EstimateDetailLevel level;

  /// The document at [level].
  final PreviewDocument document;

  /// Whether the estimate was sent, and whether it changed since.
  final PreviewSendStatus sendStatus;

  /// What the blue note above "Continue to send" says, or null at the levels
  /// that show the Markup sheet instead.
  final QuantitiesNote? quantitiesNote;

  /// Set when the last tap on the switch could not be saved, so the page can
  /// say so. The next state clears it.
  final Failure? levelSaveFailure;

  @override
  List<Object?> get props => [
    level,
    document,
    sendStatus,
    quantitiesNote,
    levelSaveFailure,
  ];
}
