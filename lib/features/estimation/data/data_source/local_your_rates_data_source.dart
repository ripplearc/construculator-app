import 'dart:async';

import 'package:construculator/features/estimation/data/data_source/interfaces/your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/models/your_rate_entry_dto.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/models/your_rate_id.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';

/// Reads and writes "Your rates" in the phone's own PowerSync database.
///
/// Reads need no signal. A write lands in local SQLite at once and PowerSync
/// uploads it when a signal returns. The `user_rates` stream is on-demand, so
/// the first read or write of a session activates it; the rows it has already
/// delivered stay readable whether or not the phone is connected.
///
/// A read or write waits up to 3 seconds for the first sync. When
/// [waitForFirstSync] gives up on it sooner, every read and write skips that
/// wait until the first sync has finished or failed.
///
/// Rows are ordered and capped in Dart, not in SQL: a `saved_at` delivered by
/// sync and one written here need not share a text format, so ordering them
/// lexicographically would sort by which side wrote the row.
///
/// Failures are logged here, at the storage boundary, and rethrown for the
/// repository to translate.
class LocalYourRatesDataSource implements YourRatesDataSource {
  final PowerSyncDatabaseWrapper _database;
  final Clock _clock;
  static final _logger = AppLogger().tag('LocalYourRatesDataSource');

  static const _streamName = 'user_rates';
  static const _firstSyncWait = Duration(seconds: 3);

  static const _selectSql =
      'SELECT * FROM ${DatabaseConstants.yourRatesTable} '
      'WHERE (? IS NULL OR ${DatabaseConstants.companyIdColumn} = ?) '
      'AND (? IS NULL OR ${DatabaseConstants.categoryColumn} = ?)';

  static const _selectByIdSql =
      'SELECT * FROM ${DatabaseConstants.yourRatesTable} '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  static const _insertSql =
      'INSERT INTO ${DatabaseConstants.yourRatesTable} '
      '(${DatabaseConstants.idColumn}, ${DatabaseConstants.companyIdColumn}, '
      '${DatabaseConstants.categoryColumn}, ${DatabaseConstants.itemNameColumn}, '
      '${DatabaseConstants.rateAmountColumn}, ${DatabaseConstants.rateCurrencyColumn}, '
      '${DatabaseConstants.unitColumn}, ${DatabaseConstants.equipmentMethodColumn}, '
      '${DatabaseConstants.entryLabelColumn}, ${DatabaseConstants.savedAtColumn}, '
      '${DatabaseConstants.createdAtColumn}, ${DatabaseConstants.updatedAtColumn}) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)';

  static final _putSql = _insertSql.replaceFirst(
    'INSERT INTO',
    'INSERT OR REPLACE INTO',
  );

  static const _updateSql =
      'UPDATE ${DatabaseConstants.yourRatesTable} SET '
      '${DatabaseConstants.companyIdColumn} = ?, '
      '${DatabaseConstants.categoryColumn} = ?, '
      '${DatabaseConstants.itemNameColumn} = ?, '
      '${DatabaseConstants.rateAmountColumn} = ?, '
      '${DatabaseConstants.rateCurrencyColumn} = ?, '
      '${DatabaseConstants.unitColumn} = ?, '
      '${DatabaseConstants.equipmentMethodColumn} = ?, '
      '${DatabaseConstants.entryLabelColumn} = ?, '
      '${DatabaseConstants.savedAtColumn} = ?, '
      '${DatabaseConstants.updatedAtColumn} = ? '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  static const _stampLastUsedAtSql =
      'UPDATE ${DatabaseConstants.yourRatesTable} SET '
      '${DatabaseConstants.lastUsedAtColumn} = ?, '
      '${DatabaseConstants.updatedAtColumn} = ? '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  static const _deleteSql =
      'DELETE FROM ${DatabaseConstants.yourRatesTable} '
      'WHERE ${DatabaseConstants.idColumn} = ?';

  SyncStreamHandle? _streamHandle;
  Future<void>? _ready;
  bool _stoppedWaitingForFirstSync = false;

  /// Creates a data source over [_database], stamping writes from [_clock].
  LocalYourRatesDataSource({required this._database, required this._clock});

  @override
  Future<List<YourRateEntryDto>> loadRates({
    String? category,
    String? companyId,
    int? limit,
  }) async {
    try {
      await _ensureSyncing();
      final rows = await _database.getAll(_selectSql, [
        companyId,
        companyId,
        category,
        category,
      ]);
      final dtos = rows.map(YourRateEntryDto.fromJson).toList()
        ..sort((a, b) => _savedAt(b).compareTo(_savedAt(a)));
      return limit == null ? dtos : dtos.take(limit).toList();
    } catch (e, stack) {
      _logger.error('Failed to read your rates from the phone', e, stack);
      rethrow;
    }
  }

  @override
  Future<YourRateEntryDto> insertRate(YourRateEntryDto dto) async {
    try {
      await _ensureSyncing();
      final id = YourRateId.of(
        companyId: dto.companyId,
        category: dto.category,
        itemName: dto.itemName,
        equipmentMethod: dto.equipmentMethod,
        entryLabel: dto.entryLabel,
      );
      await _writeWholeRow(_insertSql, id, dto);
      return _readById(id);
    } catch (e, stack) {
      _logger.error('Failed to save your rate on the phone', e, stack);
      rethrow;
    }
  }

  @override
  Future<YourRateEntryDto> putRate(String id, YourRateEntryDto dto) async {
    try {
      await _ensureSyncing();
      await _writeWholeRow(_putSql, id, dto);
      return _readById(id);
    } catch (e, stack) {
      _logger.error('Failed to save your rate on the phone', e, stack);
      rethrow;
    }
  }

  @override
  Future<YourRateEntryDto> updateRate(String id, YourRateEntryDto dto) async {
    try {
      await _ensureSyncing();
      await _database.execute(_updateSql, [
        dto.companyId,
        dto.category,
        dto.itemName,
        dto.rateAmount,
        dto.rateCurrency,
        dto.unit,
        dto.equipmentMethod,
        dto.entryLabel,
        dto.savedAt,
        _clock.now().toUtc().toIso8601String(),
        id,
      ]);
      return _readById(id);
    } catch (e, stack) {
      _logger.error('Failed to update your rate on the phone', e, stack);
      rethrow;
    }
  }

  Future<void> _writeWholeRow(String sql, String id, YourRateEntryDto dto) {
    final now = _clock.now().toUtc().toIso8601String();
    return _database.execute(sql, [
      id,
      dto.companyId,
      dto.category,
      dto.itemName,
      dto.rateAmount,
      dto.rateCurrency,
      dto.unit,
      dto.equipmentMethod,
      dto.entryLabel,
      dto.savedAt,
      now,
      now,
    ]);
  }

  @override
  Future<void> stampLastUsedAtById(String id) async {
    try {
      await _ensureSyncing();
      final now = _clock.now().toUtc().toIso8601String();
      await _database.execute(_stampLastUsedAtSql, [now, now, id]);
    } catch (e, stack) {
      _logger.error(
        'Failed to record the use of your rate on the phone',
        e,
        stack,
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteRateById(String id) async {
    try {
      await _ensureSyncing();
      await _database.execute(_deleteSql, [id]);
    } catch (e, stack) {
      _logger.error('Failed to delete your rate on the phone', e, stack);
      rethrow;
    }
  }

  /// Releases the `user_rates` subscription. The database itself belongs to
  /// `PowerSyncModule` and stays open.
  Future<void> dispose() async {
    try {
      await _ready;
    } catch (_) {
      // Start-up failed, so there is no subscription to release.
    }
    final handle = _streamHandle;
    _streamHandle = null;
    _ready = null;
    handle?.unsubscribe();
  }

  @override
  Future<void> waitForFirstSync({required Duration atMost}) async {
    try {
      if (_streamHandle != null || _stoppedWaitingForFirstSync) return;
      final starting = _startOnce();
      await starting.timeout(
        atMost,
        onTimeout: () {
          if (!_stoppedWaitingForFirstSync) {
            starting.catchError(
              (Object e, StackTrace stack) => _logger.warning(
                'Syncing your rates failed after a save stopped waiting for it',
                e,
                stack,
              ),
            );
          }
          _stoppedWaitingForFirstSync = true;
          _logger.info(
            'Your rates have not synced yet; saving on what the phone holds',
          );
        },
      );
    } catch (e, stack) {
      _logger.error('Failed to start syncing your rates', e, stack);
      rethrow;
    }
  }

  Future<void> _ensureSyncing() async {
    if (_streamHandle != null || _stoppedWaitingForFirstSync) return;
    await _startOnce();
  }

  Future<void> _startOnce() => _ready ??= _startSyncing().whenComplete(() {
    _ready = null;
    _stoppedWaitingForFirstSync = false;
  });

  Future<void> _startSyncing() async {
    final handle = await _database.syncStream(_streamName);
    try {
      await _waitForFirstRows(handle);
    } catch (_) {
      handle.unsubscribe();
      rethrow;
    }
    _streamHandle = handle;
  }

  Future<void> _waitForFirstRows(SyncStreamHandle handle) async {
    try {
      await handle.waitForFirstSync().timeout(_firstSyncWait);
    } on TimeoutException {
      _logger.info(
        'Your rates have not synced yet; reading what the phone holds',
      );
    }
  }

  Future<YourRateEntryDto> _readById(String id) async {
    final rows = await _database.getAll(_selectByIdSql, [id]);
    if (rows.isEmpty) {
      throw StateError('No your_rates row with id $id on this phone');
    }
    return YourRateEntryDto.fromJson(rows.first);
  }

  DateTime _savedAt(YourRateEntryDto dto) => DateTime.parse(dto.savedAt);
}
