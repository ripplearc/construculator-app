import 'package:construculator/libraries/company/data/data_source/interfaces/local_company_letterhead_data_source.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';

/// [LocalCompanyLetterheadDataSource] over the synced `companies` table.
///
/// The sync rule sends only the signed-in user's company, and a user has one,
/// so the table holds at most one row.
///
/// Failures are logged here, at the storage boundary, and passed on for the
/// caller to translate.
class PowerSyncLocalCompanyLetterheadDataSource
    implements LocalCompanyLetterheadDataSource {
  final PowerSyncDatabaseWrapper _database;
  static final _logger = AppLogger().tag(
    'PowerSyncLocalCompanyLetterheadDataSource',
  );

  /// Creates a data source over [_database].
  PowerSyncLocalCompanyLetterheadDataSource({required this._database});

  static const _selectSql =
      'SELECT ${DatabaseConstants.idColumn}, '
      '${DatabaseConstants.letterheadNameColumn} '
      'FROM ${DatabaseConstants.companiesTable} LIMIT 1';

  @override
  Future<String?> readName() async {
    try {
      final rows = await _database.getAll(_selectSql);
      return rows.firstOrNull?[DatabaseConstants.letterheadNameColumn]
          as String?;
    } catch (e, stack) {
      _logger.error('Failed to read the company name', e, stack);
      rethrow;
    }
  }
}
