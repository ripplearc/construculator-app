import 'package:equatable/equatable.dart';

/// The three counts kept in the device space, added up over every delete of
/// local-only data on this phone.
class SignOutCounts extends Equatable {
  /// How many times a different user signed in while the last owner's data was
  /// still on the phone. A sign-in after a Log out is not counted.
  final int ownerChanges;

  /// How many sign-outs happened with no owner record.
  final int noOwnerRecordSignOuts;

  /// How many unsent edits deletes removed.
  final int unsentEditsDeleted;

  /// The counts as read from the device space.
  const SignOutCounts({
    required this.ownerChanges,
    required this.noOwnerRecordSignOuts,
    required this.unsentEditsDeleted,
  });

  @override
  List<Object?> get props => [
    ownerChanges,
    noOwnerRecordSignOuts,
    unsentEditsDeleted,
  ];
}
