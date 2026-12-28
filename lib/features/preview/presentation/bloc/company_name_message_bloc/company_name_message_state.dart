part of 'company_name_message_bloc.dart';

/// The message about the company name. It is hidden while [change] is null.
class CompanyNameMessageState extends Equatable {
  /// Creates the state.
  const CompanyNameMessageState({
    this.change,
    this.otherCount = 0,
    this.estimateWasSent = false,
    this.isUndone = false,
    this.hasFailed = false,
    this.isBusy = false,
    this.revision = 0,
  });

  /// The save the message is about.
  final CompanyNameChange? change;

  /// How many other draft estimates the last step changed.
  final int otherCount;

  /// Whether the estimate was sent before.
  final bool estimateWasSent;

  /// Whether the save was undone, so the message offers Redo.
  final bool isUndone;

  /// Whether the last Undo or Redo failed.
  final bool hasFailed;

  /// Whether an Undo or Redo is running.
  final bool isBusy;

  /// Goes up each time the message is shown again, so it takes a new tap.
  final int revision;

  /// A copy with the given values replaced.
  CompanyNameMessageState copyWith({
    int? otherCount,
    bool? isUndone,
    bool? hasFailed,
    bool? isBusy,
    int? revision,
  }) => CompanyNameMessageState(
    change: change,
    otherCount: otherCount ?? this.otherCount,
    estimateWasSent: estimateWasSent,
    isUndone: isUndone ?? this.isUndone,
    hasFailed: hasFailed ?? this.hasFailed,
    isBusy: isBusy ?? this.isBusy,
    revision: revision ?? this.revision,
  );

  @override
  List<Object?> get props => [
    change,
    otherCount,
    estimateWasSent,
    isUndone,
    hasFailed,
    isBusy,
    revision,
  ];
}
