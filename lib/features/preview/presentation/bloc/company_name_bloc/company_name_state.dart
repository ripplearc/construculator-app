part of 'company_name_bloc.dart';

/// How far a save of the company name has got.
enum CompanyNameStatus {
  /// The name is being typed and nothing was sent.
  editing,

  /// The save is running, so Save is off.
  saving,

  /// The phone wrote the name, so the sheet closes.
  saved,

  /// The phone could not write the name. The text stays and Save is on.
  failed,
}

/// What the company name sheet shows.
class CompanyNameState extends Equatable {
  /// Creates the state.
  const CompanyNameState({
    this.savedName = '',
    this.text = '',
    this.status = CompanyNameStatus.editing,
  });

  /// The name saved before the sheet opened, or empty.
  final String savedName;

  /// The text of the field.
  final String text;

  /// How far a save has got.
  final CompanyNameStatus status;

  /// Whether Save can be tapped.
  bool get canSave {
    final name = text.trim();
    return name.isNotEmpty &&
        name != savedName &&
        status != CompanyNameStatus.saving &&
        status != CompanyNameStatus.saved;
  }

  @override
  List<Object?> get props => [savedName, text, status];
}
