// coverage:ignore-file

/// The company name the user chose, on the phone.
abstract class LocalCompanyLetterheadDataSource {
  /// Reads the chosen name of the synced company, or null when the phone has
  /// no company or no name was chosen.
  Future<String?> readName();
}
