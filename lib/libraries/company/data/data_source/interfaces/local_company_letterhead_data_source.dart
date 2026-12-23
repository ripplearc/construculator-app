// coverage:ignore-file

/// The company name the user chose, on the phone.
abstract class LocalCompanyLetterheadDataSource {
  /// Emits the chosen name of the synced company, or null when the phone has
  /// no company or no name was chosen.
  Stream<String?> watchName();

  /// Reads the chosen name once, with the same null cases as [watchName].
  Future<String?> readName();

  /// Writes [name] on the synced company.
  ///
  /// Returns false, writing nothing, when the phone has no company.
  Future<bool> saveName(String name);
}
