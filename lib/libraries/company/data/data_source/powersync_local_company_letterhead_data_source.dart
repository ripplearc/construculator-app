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

  static const _updateSql =
      'UPDATE ${DatabaseConstants.companiesTable} '
      'SET ${DatabaseConstants.letterheadNameColumn} = ? '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  @override
  Stream<String?> watchName() => _database
      .watch(_selectSql)
      .map(
        (rows) =>
            rows.firstOrNull?[DatabaseConstants.letterheadNameColumn]
                as String?,
      )
      .handleError((Object error, StackTrace stack) {
        _logger.error('Failed to watch the company name', error, stack);
        Error.throwWithStackTrace(error, stack);
      });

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

  @override
  Future<bool> saveName(String name) async {
    try {
      final rows = await _database.getAll(_selectSql);
      final company = rows.firstOrNull;
      if (company == null) {
        _logger.warning('No company on the phone, the name is not saved');
        return false;
      }
      await _database.execute(_updateSql, [
        name,
        company[DatabaseConstants.idColumn],
      ]);
      return true;
    } catch (e, stack) {
      _logger.error('Failed to save the company name', e, stack);
      rethrow;
    }
  }
}
