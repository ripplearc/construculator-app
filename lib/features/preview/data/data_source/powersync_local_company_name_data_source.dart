import 'package:construculator/features/preview/data/data_source/interfaces/local_company_name_data_source.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';

/// [LocalCompanyNameDataSource] over the synced `companies` and
/// `cost_estimates` tables.
///
/// Failures are logged here, at the storage boundary, and passed on for the
/// caller to translate.
class PowerSyncLocalCompanyNameDataSource
    implements LocalCompanyNameDataSource {
  final PowerSyncDatabaseWrapper _database;
  static final _logger = AppLogger().tag('PowerSyncLocalCompanyNameDataSource');

  /// Creates a data source over [_database].
  PowerSyncLocalCompanyNameDataSource({required this._database});

  static const _selectEstimatesSql =
      'SELECT ${DatabaseConstants.idColumn}, '
      '${DatabaseConstants.estimateNameColumn}, '
      '${DatabaseConstants.preparedForNameColumn}, '
      '${DatabaseConstants.companyNameColumn}, '
      '${DatabaseConstants.updatedAtColumn} '
      'FROM ${DatabaseConstants.costEstimatesTable} '
      'WHERE ${DatabaseConstants.creatorUserIdColumn} = ? '
      'OR ${DatabaseConstants.idColumn} = ?';

  static const _selectCompanySql =
      'SELECT ${DatabaseConstants.idColumn} '
      'FROM ${DatabaseConstants.companiesTable} LIMIT 1';

  static const _updateCompanySql =
      'UPDATE ${DatabaseConstants.companiesTable} '
      'SET ${DatabaseConstants.letterheadNameColumn} = ? '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  static const _updateEstimateSql =
      'UPDATE ${DatabaseConstants.costEstimatesTable} '
      'SET ${DatabaseConstants.companyNameColumn} = ? '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  @override
  Future<List<Map<String, dynamic>>> readEstimates({
    required String estimateId,
    required String creatorUserId,
  }) async {
    try {
      return await _database.getAll(_selectEstimatesSql, [
        creatorUserId,
        estimateId,
      ]);
    } catch (e, stack) {
      _logger.error('Failed to read the estimate names', e, stack);
      rethrow;
    }
  }

  @override
  Future<bool> writeNames({
    required Map<String, String?> estimateNames,
    required bool writeAccountName,
    String? accountName,
  }) async {
    try {
      Object? companyId;
      if (writeAccountName) {
        final company = (await _database.getAll(_selectCompanySql)).firstOrNull;
        if (company == null) {
          _logger.warning('No company on the phone, the names are not saved');
          return false;
        }
        companyId = company[DatabaseConstants.idColumn];
      }
      await _database.writeTransaction((tx) async {
        if (writeAccountName) {
          await tx.execute(_updateCompanySql, [accountName, companyId]);
        }
        for (final MapEntry(key: id, value: name) in estimateNames.entries) {
          await tx.execute(_updateEstimateSql, [name, id]);
        }
      });
      return true;
    } catch (e, stack) {
      _logger.error('Failed to save the company name', e, stack);
      rethrow;
    }
  }
}
