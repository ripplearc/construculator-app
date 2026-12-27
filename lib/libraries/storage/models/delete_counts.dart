/// What one finished delete of local-only data adds to the three counts.
class DeleteCounts {
  /// A different user signed in, so the delete was an owner change.
  final bool isOwnerChange;

  /// The delete followed the sign-out of a session with no owner record.
  final bool isNoOwnerRecordSignOut;

  /// How many unsent edits the delete removed, including those of an earlier
  /// run it finished.
  final int unsentEditsDeleted;

  /// The counts of one delete.
  const DeleteCounts({
    required this.isOwnerChange,
    required this.isNoOwnerRecordSignOut,
    required this.unsentEditsDeleted,
  });
}
