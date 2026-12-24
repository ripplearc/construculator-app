part of 'prepared_for_bloc.dart';

/// One contact as the sheet lists it.
class PreparedForRow extends Equatable {
  /// Creates the row.
  const PreparedForRow({
    required this.contactId,
    required this.name,
    required this.initials,
    required this.detail,
    required this.selected,
  });

  /// The id of the contact.
  final String contactId;

  /// The name of the contact.
  final String name;

  /// Up to two initials, or empty when the name has no letter or digit.
  final String initials;

  /// The second line: the role, and the email when another contact has the
  /// same name. Empty when there is nothing to show.
  final String detail;

  /// Whether this name is the one printed now.
  final bool selected;

  @override
  List<Object?> get props => [contactId, name, initials, detail, selected];
}

/// What the Prepared for sheet shows.
class PreparedForState extends Equatable {
  /// Creates the state.
  const PreparedForState({
    this.currentName,
    this.rows,
    this.loadFailed = false,
    this.saveFailed = false,
    this.done = false,
  });

  /// The name printed when the sheet opened, or null.
  final String? currentName;

  /// The contacts, or null until the first read.
  final List<PreparedForRow>? rows;

  /// Whether the contacts could not be read.
  final bool loadFailed;

  /// Whether the last pick could not be saved.
  final bool saveFailed;

  /// Whether the sheet should close.
  final bool done;

  /// A copy with the given fields replaced.
  PreparedForState copyWith({
    List<PreparedForRow>? rows,
    bool? loadFailed,
    bool? saveFailed,
    bool? done,
  }) => PreparedForState(
    currentName: currentName,
    rows: rows ?? this.rows,
    loadFailed: loadFailed ?? this.loadFailed,
    saveFailed: saveFailed ?? this.saveFailed,
    done: done ?? this.done,
  );

  @override
  List<Object?> get props => [currentName, rows, loadFailed, saveFailed, done];
}
