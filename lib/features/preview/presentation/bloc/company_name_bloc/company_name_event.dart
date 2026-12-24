part of 'company_name_bloc.dart';

/// Something that happened in the company name sheet.
sealed class CompanyNameEvent extends Equatable {
  const CompanyNameEvent();

  @override
  List<Object?> get props => [];
}

/// The sheet opened.
class CompanyNameStarted extends CompanyNameEvent {
  /// Creates the event.
  const CompanyNameStarted(this.savedName);

  /// The name saved so far, or null when none was chosen.
  final String? savedName;

  @override
  List<Object?> get props => [savedName];
}

/// The text of the field changed.
class CompanyNameChanged extends CompanyNameEvent {
  /// Creates the event.
  const CompanyNameChanged(this.text);

  /// The whole text of the field.
  final String text;

  @override
  List<Object?> get props => [text];
}

/// Save was tapped.
class CompanyNameSaveRequested extends CompanyNameEvent {
  /// Creates the event.
  const CompanyNameSaveRequested();
}
