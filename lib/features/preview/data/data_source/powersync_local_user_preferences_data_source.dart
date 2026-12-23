import 'package:construculator/features/preview/data/data_source/interfaces/local_user_preferences_data_source.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';

/// [LocalUserPreferencesDataSource] over the phone's synced database.
///
/// The sync streams send only the signed-in user's own `users` row, and a
/// change of user clears it, so the row is read with no filter.
class PowerSyncLocalUserPreferencesDataSource
    implements LocalUserPreferencesDataSource {
  static const _selectSql = 'SELECT user_preferences FROM users LIMIT 1';

  final PowerSyncDatabaseWrapper _database;

  /// Creates a data source over [database].
  PowerSyncLocalUserPreferencesDataSource(this._database);

  @override
  Future<String?> fetchUserPreferences() async {
    final rows = await _database.getAll(_selectSql);
    if (rows.isEmpty) return null;
    final text = rows.first['user_preferences'];
    return text is String ? text : null;
  }
}
