// coverage:ignore-file

/// The company names of the account and of the estimates, on the phone.
abstract class LocalCompanyNameDataSource {
  /// Reads the row of [estimateId] and of every estimate created by
  /// [creatorUserId], in no set order.
  Future<List<Map<String, dynamic>>> readEstimates({
    required String estimateId,
    required String creatorUserId,
  });

  /// Writes [estimateNames], by estimate id, and the account's name when
  /// [writeAccountName] is true, in one transaction.
  ///
  /// Returns false, writing nothing, when the account's name is to be written
  /// and the phone has no company.
  Future<bool> writeNames({
    required Map<String, String?> estimateNames,
    required bool writeAccountName,
    String? accountName,
  });
}
