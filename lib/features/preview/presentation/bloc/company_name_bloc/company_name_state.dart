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
    this.drafts = const [],
    this.change,
  });

  /// The name saved on the estimate, or empty.
  final String savedName;

  /// The text of the field.
  final String text;

  /// How far a save has got.
  final CompanyNameStatus status;

  /// The other draft estimates that get the name, most recently changed first.
  final List<NamedEstimate> drafts;

  /// The last save made from this sheet, or null before one.
  final CompanyNameChange? change;

  /// Whether Save can be tapped.
  bool get canSave {
    final name = text.trim();
    return name.isNotEmpty &&
        name != savedName &&
        status != CompanyNameStatus.saving &&
        status != CompanyNameStatus.saved;
  }

  /// Whether the text is as long as a name can be.
  bool get isAtLimit =>
      text.characters.length >= CompanyLetterheadRepository.maxNameLength;

  /// A copy with the given values replaced.
  CompanyNameState copyWith({
    String? savedName,
    String? text,
    CompanyNameStatus? status,
    List<NamedEstimate>? drafts,
    CompanyNameChange? change,
  }) => CompanyNameState(
    savedName: savedName ?? this.savedName,
    text: text ?? this.text,
    status: status ?? this.status,
    drafts: drafts ?? this.drafts,
    change: change ?? this.change,
  );

  @override
  List<Object?> get props => [savedName, text, status, drafts, change];
}
