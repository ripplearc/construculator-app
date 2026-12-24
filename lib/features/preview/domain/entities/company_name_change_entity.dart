import 'package:equatable/equatable.dart';

/// One save of the company name, with what it replaced, so it can be undone.
class CompanyNameChange extends Equatable {
  /// Creates a change.
  const CompanyNameChange({
    required this.estimateId,
    required this.name,
    required this.previousAccountName,
    required this.previousName,
    required this.otherPreviousNames,
  });

  /// The estimate the name was saved from.
  final String estimateId;

  /// The name that was saved.
  final String name;

  /// The account's name before the save, or null when it had none.
  final String? previousAccountName;

  /// The name of [estimateId] before the save, or null when it had none.
  final String? previousName;

  /// The name each other draft estimate had before the save, by estimate id.
  final Map<String, String?> otherPreviousNames;

  /// How many other draft estimates the name was saved on.
  int get otherCount => otherPreviousNames.length;

  /// How many of those had a different name before.
  int get changedOtherCount =>
      otherPreviousNames.values.where((previous) => previous != name).length;

  @override
  List<Object?> get props => [
    estimateId,
    name,
    previousAccountName,
    previousName,
    otherPreviousNames,
  ];
}
