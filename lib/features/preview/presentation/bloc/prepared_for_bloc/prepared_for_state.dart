part of 'prepared_for_bloc.dart';

/// One contact as the sheet lists it.
class PreparedForRow extends Equatable {
  /// Creates the row.
  const PreparedForRow({
    required this.contactId,
    required this.name,
    required this.initials,
    required this.selected,
    this.role,
    this.otherRole,
    this.email = '',
  });

  /// The id of the contact.
  final String contactId;

  /// The name of the contact.
  final String name;

  /// Up to two initials, or empty when the name has no letter or digit.
  final String initials;

  /// The role of the contact, or null when not given.
  final ProjectContactRole? role;

  /// The person's own words for the role, or null.
  final String? otherRole;

  /// The email when another contact has the same name, so the two can be told
  /// apart. Empty otherwise.
  final String email;

  /// Whether this is the row marked for the name printed now.
  final bool selected;

  @override
  List<Object?> get props => [
    contactId,
    name,
    initials,
    role,
    otherRole,
    email,
    selected,
  ];
}

/// What the Prepared for sheet shows.
class PreparedForState extends Equatable {
  /// Creates the state.
  const PreparedForState({
    this.currentName,
    this.rows,
    this.loadFailed = false,
    this.saveFailed = false,
    this.failedName,
    this.done = false,
  });

  /// The name printed when the sheet opened, or null.
  final String? currentName;

  /// The contacts, or null until the first read.
  final List<PreparedForRow>? rows;

  /// Whether the contacts could not be read.
  final bool loadFailed;

  /// Whether the last pick or removal could not be saved.
  final bool saveFailed;

  /// The picked name that could not be saved, or null when the removal failed
  /// or nothing did.
  final String? failedName;

  /// Whether the sheet should close.
  final bool done;

  /// A copy with the given fields replaced. [failedName] belongs to
  /// [saveFailed], so it is replaced only together with it.
  PreparedForState copyWith({
    List<PreparedForRow>? rows,
    bool? loadFailed,
    bool? saveFailed,
    String? failedName,
    bool? done,
  }) => PreparedForState(
    currentName: currentName,
    rows: rows ?? this.rows,
    loadFailed: loadFailed ?? this.loadFailed,
    saveFailed: saveFailed ?? this.saveFailed,
    failedName: saveFailed == null ? this.failedName : failedName,
    done: done ?? this.done,
  );

  @override
  List<Object?> get props => [
    currentName,
    rows,
    loadFailed,
    saveFailed,
    failedName,
    done,
  ];
}
