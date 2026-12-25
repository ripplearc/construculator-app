// coverage:ignore-file

/// The company name the user chose, on the phone.
abstract class LocalCompanyLetterheadDataSource {
  /// Emits the chosen name of the synced company, or null when the phone has
  /// no company or no name was chosen.
  Stream<String?> watchName();

  /// Writes [name] on the synced company.
  ///
  /// Returns false, writing nothing, when the phone has no company.
  Future<bool> saveName(String name);
}
