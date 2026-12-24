part of 'prepared_for_bloc.dart';

/// Something that happened in the Prepared for sheet.
sealed class PreparedForEvent extends Equatable {
  const PreparedForEvent();

  @override
  List<Object?> get props => [];
}

/// The sheet opened.
class PreparedForStarted extends PreparedForEvent {
  /// Creates the event.
  const PreparedForStarted({
    required this.projectId,
    required this.estimateId,
    this.currentName,
  });

  /// The project whose contacts are listed.
  final String projectId;

  /// The estimate that keeps the name.
  final String estimateId;

  /// The name printed now, or null.
  final String? currentName;

  @override
  List<Object?> get props => [projectId, estimateId, currentName];
}

/// A contact row was tapped.
class PreparedForNamePicked extends PreparedForEvent {
  /// Creates the event.
  const PreparedForNamePicked(this.name);

  /// The name of the contact.
  final String name;

  @override
  List<Object?> get props => [name];
}

/// "Remove name from the estimate" was tapped.
class PreparedForNameRemoved extends PreparedForEvent {
  /// Creates the event.
  const PreparedForNameRemoved();
}
