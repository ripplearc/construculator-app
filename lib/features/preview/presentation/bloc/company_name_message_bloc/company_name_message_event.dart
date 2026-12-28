part of 'company_name_message_bloc.dart';

/// Something that happened to the message about the company name.
sealed class CompanyNameMessageEvent extends Equatable {
  const CompanyNameMessageEvent();

  @override
  List<Object?> get props => [];
}

/// The company name sheet saved a name.
class CompanyNameSaved extends CompanyNameMessageEvent {
  /// Creates the event.
  const CompanyNameSaved(this.change, {required this.estimateWasSent});

  /// What was saved and what it replaced.
  final CompanyNameChange change;

  /// Whether the estimate the name was saved from was sent before.
  final bool estimateWasSent;

  @override
  List<Object?> get props => [change, estimateWasSent];
}

/// Undo was tapped.
class CompanyNameUndoRequested extends CompanyNameMessageEvent {
  /// Creates the event.
  const CompanyNameUndoRequested();
}

/// Redo was tapped.
class CompanyNameRedoRequested extends CompanyNameMessageEvent {
  /// Creates the event.
  const CompanyNameRedoRequested();
}

/// The message was closed, or another change took its place.
class CompanyNameMessageClosed extends CompanyNameMessageEvent {
  /// Creates the event.
  const CompanyNameMessageClosed({this.revision});

  /// The showing that was closed, or null when another change ends the message.
  final int? revision;

  @override
  List<Object?> get props => [revision];
}
