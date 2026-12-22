import 'dart:async';
import 'dart:convert';

import 'package:construculator/libraries/config/interfaces/env_loader.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/models/schema.dart';
import 'package:construculator/libraries/powersync/models/your_rate_refusal_key.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Connector that integrates PowerSync with Supabase backend.
///
/// Responsibilities:
/// - Provides JWT credentials to PowerSync for authentication
/// - Uploads local mutations to Supabase with proper error handling
/// - Distinguishes permanent failures (RLS denial) from transient failures
///
/// A refused `your_rates` change is skipped so it cannot block the queue:
/// a value the server rejects (23514), a unique clash on another id (23505,
/// which a server with the id check no longer produces), and a PATCH whose row
/// the server does not have (PGRST116).
///
/// A `project_contacts` change the server refuses as a duplicate (23505) or
/// for its values (23514) is skipped too, so the next checkpoint removes the
/// phone's row.
///
/// A `user_calculator_stores` row is sent with its `values` decoded: the
/// column is jsonb on the server and JSON text on the phone, and sent as text
/// it would be stored as a JSON string, which the table's object CHECK
/// refuses. A change of a default the server refuses as a duplicate (23505,
/// a second live row of one user, store and seed) overwrites the live row of
/// that default, so the last change received wins, or is skipped when that
/// row cannot be found; it never blocks the queue. The data source derives
/// one id per default on every phone, so this is a safety net, not the path
/// a change normally takes.
///
/// A `cost_items` row is sent with its `calculation` decoded for the same
/// reason: sent as text, the jsonb column would hold a JSON string instead of
/// an object. PowerSync leaves a null column out of a queued PUT, so a PUT of
/// a `cost_items` row sends every column of the table, null where the row has
/// no value. A `project_contacts` PUT does the same. A resend can clear a field the server still holds, and also
/// reverts any edit another phone made to those columns in the meantime.
///
/// Two phones that save the same Your rates entry send the same id
/// (`YourRateId`), so the second upload is an upsert on that id and the later
/// change wins. A server with the id check refuses a row whose id is not that id
/// (23514), so the overwrite below cannot run there. It is kept for a server
/// without that check. It matches the saved row on name, pricing method and
/// label, where a name or label matches ignoring capital letters and extra
/// spaces. That copies the server rule behind the `item_name_key` column: trim,
/// collapse runs of spaces to one, lower-case. If the server rule changes,
/// change `YourRateRefusalKey.normalizeName` with it.
///
/// A `cost_items` change the server refuses with 42501, and a `cost_items`
/// change whose `calculation` text is not JSON, are skipped the same way. The
/// phone's row is saved as JSON in the local-only `cost_item_refusals` table
/// first, because the next checkpoint removes the row from the phone while no
/// sync stream holds `cost_items`.
///
/// A permanent RLS denial (Postgres code 42501) completes a batch only while
/// the user of the batch is still the active user and Supabase holds a session
/// for that user. Without one the denial may only mean the session ended, so
/// the edits stay and the upload is retried later. Any other upload error is
/// rethrown so PowerSync retries the batch, except the ones the connector
/// reconciles, records as a refusal, or skips as a duplicate default whose live
/// row is gone.
///
/// A `cost_estimates` update (a rename or a lock change) the server answers
/// with no row (PGRST116) is skipped too: the estimate was deleted, or this
/// user may no longer edit it. Nothing is recorded for the user. A delete of a
/// missing row is not an error on the server, so it needs no skip.
///
/// Each of the connector's own requests fails after 15 seconds without an
/// answer, so a disconnect that waits for the running upload is not held up by
/// a hung request. A timeout is retried like any other transient error, except
/// that `fetchCredentials` returns null and the lookup of the last accepted
/// price for a refused line gives up and records the refusal without a price.
class SupabasePowerSyncConnector extends PowerSyncBackendConnector {
  final SupabaseWrapper _supabaseWrapper;
  final EnvLoader _envLoader;
  final Clock _clock;
  final String? Function() _activeUserId;
  String? _batchUserId;
  static final _logger = AppLogger().tag('SupabasePowerSyncConnector');

  static const _requestTimeout = Duration(seconds: 15);

  static const _calculationNotJsonReason = 'calculation is not JSON';

  static const _sentWithEveryColumn = {
    DatabaseConstants.costItemsTable,
    DatabaseConstants.projectContactsTable,
  };

  static const _jsonTextColumnByTable = {
    DatabaseConstants.userCalculatorStoresTable: DatabaseConstants.valuesColumn,
    DatabaseConstants.costItemsTable: DatabaseConstants.calculationColumn,
  };

  /// Creates a connector for syncing PowerSync with Supabase.
  ///
  /// [activeUserId] answers who the upload is for: the user whose sign-in check
  /// finished, or null while a check runs and when nobody is signed in.
  SupabasePowerSyncConnector({
    required this._supabaseWrapper,
    required this._envLoader,
    required this._clock,
    required this._activeUserId,
  });

  /// Fetches the current PowerSync credentials from Supabase.
  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    _logger.debug('Fetching PowerSync credentials');

    final powerSyncUrl = _envLoader.get('POWERSYNC_URL');
    if (powerSyncUrl == null || powerSyncUrl.isEmpty) {
      _logger.error('POWERSYNC_URL environment variable is not set');
      return null;
    }

    if (!_supabaseWrapper.isAuthenticated) {
      _logger.warning('User is not authenticated, cannot fetch credentials');
      return null;
    }

    try {
      await _withinTimeout(_supabaseWrapper.refreshSession());
      _logger.debug('Session refreshed successfully');
    } catch (error) {
      _logger.warning('Failed to refresh session: ${error.runtimeType}', error);
      return null;
    }

    final session = _supabaseWrapper.currentSession;
    if (session == null) {
      _logger.warning('No active session found after refresh');
      return null;
    }

    _logger.debug('Successfully fetched PowerSync credentials');
    return PowerSyncCredentials(
      endpoint: powerSyncUrl,
      token: session.accessToken,
    );
  }

  /// Uploads queued local mutations to Supabase for the active user.
  ///
  /// The user is fixed when the batch is read. It is checked again before each
  /// request that changes a row and before the batch is completed. When it
  /// changed, or nobody is active, the upload stops and throws so PowerSync
  /// retries, and the batch is not completed, so the edits stay on the phone for
  /// their own user.
  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final transaction = await database.getNextCrudTransaction();
    if (transaction == null) {
      return;
    }
    final userId = _activeUserId();
    if (userId == null) {
      _logger.warning('No active user, keeping the queued edits');
      throw const _UploadMustWait();
    }
    _batchUserId = userId;

    _logger.debug(
      'Processing CRUD transaction with ${transaction.crud.length} operations',
    );

    try {
      for (final operation in transaction.crud) {
        await _processOperationUnlessRefused(database, operation);
      }

      _ensureBatchUserIsActive();
      await transaction.complete();
      _logger.debug('Transaction completed successfully');
    } on _UploadMustWait {
      _logger.warning(
        'The upload stopped for this batch, keeping the queued edits',
      );
      rethrow;
    } catch (error) {
      await _handleUploadError(error, transaction);
    } finally {
      _batchUserId = null;
    }
  }

  bool _hasValidSessionForBatchUser() {
    final userId = _batchUserId;
    return userId != null &&
        _activeUserId() == userId &&
        _supabaseWrapper.currentSession?.user.id == userId;
  }

  void _ensureValidSessionBehindDenial() {
    if (_hasValidSessionForBatchUser()) return;
    _logger.warning(
      'RLS denial detected (code 42501) without a valid session for the user '
      'of this batch. Keeping the queued edits.',
    );
    throw const _UploadMustWait();
  }

  void _ensureBatchUserIsActive() {
    if (_activeUserId() != _batchUserId) throw const _UploadMustWait();
  }

  Future<void> _processOperationUnlessRefused(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    try {
      await _processOperation(operation);
      await _forgetRefusalWithoutBlocking(database, operation);
    } on supabase.PostgrestException catch (error) {
      if (error.code == '42501') _ensureValidSessionBehindDenial();
      if (_isRefusedCostLine(error, operation)) {
        _logger.warning(
          'The server refused a cost_items change (code ${error.code}). '
          'Keeping the line on this phone and skipping the change so the '
          'queue is not blocked.',
          error,
        );
        await _recordCostLineRefusalWithoutBlocking(
          database,
          operation,
          '${error.code}',
        );
        return;
      }
      if (_isUpdateOfMissingEstimate(error, operation)) {
        // TODO: [CA-650] Tell the user when an estimate update is skipped.
        // https://ripplearc.youtrack.cloud/issue/CA-650
        _logger.warning(
          'The server returned no row for the ${operation.table} update of '
          '${operation.id} (code ${error.code}): the row is gone or this user '
          'may not edit it. Skipping the update so the queue is not blocked.',
        );
        return;
      }
      if (_isRefusedContactChange(error, operation)) {
        // TODO: [CA-660] Tell the user which contact the server refused.
        // https://ripplearc.youtrack.cloud/issue/CA-660
        _logger.warning(
          'The server refused a project_contacts change (code ${error.code}): '
          '${error.message}. Skipping it so the queue is not blocked.',
        );
        return;
      }
      if (_isDuplicateDefault(error, operation)) {
        if (await _overwroteDefaultWithSameSeed(operation)) return;
        _logger.warning(
          'The server refused a user_calculator_stores change as a duplicate '
          '(code ${error.code}) and the live row to overwrite was not found. '
          'Skipping it so the queue is not blocked.',
          error,
        );
        return;
      }
      if (!_isRefusedRateChange(error, operation)) rethrow;
      if (await _overwroteRateWithSameKey(error, operation)) {
        await _forgetRefusalWithoutBlocking(database, operation);
        return;
      }
      _logger.warning(
        'The server refused a your_rates change (code ${error.code}). '
        'Skipping it so the queue is not blocked.',
        error,
      );
      await _recordRefusalWithoutBlocking(database, operation);
    } on FormatException catch (error, stackTrace) {
      if (operation.table != DatabaseConstants.costItemsTable) rethrow;
      _logger.error(
        'The calculation of ${operation.table} row ${operation.id} is not '
        'JSON. Keeping the line on this phone and skipping the change so the '
        'queue is not blocked.',
        error,
        stackTrace,
      );
      await _recordCostLineRefusalWithoutBlocking(
        database,
        operation,
        _calculationNotJsonReason,
      );
    }
  }

  // TODO: [CA-1477] Also skip a cost_items update the server answers with no row (PGRST116).
  // https://ripplearc.youtrack.cloud/issue/CA-1477
  bool _isRefusedCostLine(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) =>
      operation.table == DatabaseConstants.costItemsTable &&
      error.code == '42501';

  bool _isUpdateOfMissingEstimate(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) =>
      operation.table == DatabaseConstants.costEstimatesTable &&
      operation.op == UpdateType.patch &&
      PostgresErrorCode.fromCode(error.code) == PostgresErrorCode.noDataFound;

  Future<void> _recordCostLineRefusalWithoutBlocking(
    PowerSyncDatabase database,
    CrudEntry operation,
    String reason,
  ) async {
    try {
      await _recordCostLineRefusal(database, operation, reason);
    } catch (error, stackTrace) {
      _logger.error(
        'Could not record the refused ${operation.table} row '
        '${operation.id}; the line may be lost from this phone',
        error,
        stackTrace,
      );
    }
  }

  // TODO: [CA-1291] Show this record as the red card and let the user move or discard the line.
  // https://ripplearc.youtrack.cloud/issue/CA-1291
  Future<void> _recordCostLineRefusal(
    PowerSyncDatabase database,
    CrudEntry operation,
    String reason,
  ) async {
    if (operation.op == UpdateType.delete) return;
    final line = await database.getOptional(
      'SELECT * FROM ${DatabaseConstants.costItemsTable} '
      'WHERE ${DatabaseConstants.idColumn} = ?',
      [operation.id],
    );
    if (line == null) return;
    await database.execute(
      'INSERT OR REPLACE INTO ${DatabaseConstants.costItemRefusalsTable} '
      '(${DatabaseConstants.idColumn}, ${DatabaseConstants.estimateIdColumn}, '
      '${DatabaseConstants.lineColumn}, ${DatabaseConstants.reasonColumn}, '
      '${DatabaseConstants.refusedAtColumn}) VALUES (?, ?, ?, ?, ?)',
      [
        operation.id,
        line[DatabaseConstants.estimateIdColumn],
        jsonEncode(line),
        reason,
        _clock.now().toUtc().toIso8601String(),
      ],
    );
  }

  Future<void> _recordRefusalWithoutBlocking(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    try {
      await _recordRefusal(database, operation);
    } catch (error, stackTrace) {
      _logger.error(
        'Could not record the refused your_rates change; '
        'the user will not be told it was not kept',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _forgetRefusalWithoutBlocking(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    try {
      await _forgetRefusal(database, operation);
    } catch (error, stackTrace) {
      _logger.error(
        'Could not forget the refusal of an accepted your_rates change; '
        'the form may still say the price was not kept',
        error,
        stackTrace,
      );
    }
  }

  Future<void> _forgetRefusal(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    if (operation.table == DatabaseConstants.costItemsTable) {
      await database.execute(
        'DELETE FROM ${DatabaseConstants.costItemRefusalsTable} '
        'WHERE ${DatabaseConstants.idColumn} = ?',
        [operation.id],
      );
      return;
    }
    if (operation.table != DatabaseConstants.yourRatesTable) return;
    if (_refusedRateAmount(operation) == null) return;
    final userId = _batchUserId;
    final item = await _phoneRateOf(database, operation);
    if (userId == null || item == null) return;
    await database.execute(
      'DELETE FROM ${DatabaseConstants.yourRateRefusalsTable} '
      'WHERE ${DatabaseConstants.idColumn} = ?',
      [_refusalKeyOf(userId, item)],
    );
  }

  Future<Map<String, dynamic>?> _phoneRateOf(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    final row = await database.getOptional(
      'SELECT * FROM ${DatabaseConstants.yourRatesTable} '
      'WHERE ${DatabaseConstants.idColumn} = ?',
      [operation.id],
    );
    return row == null ? null : Map<String, dynamic>.of(row);
  }

  String _refusalKeyOf(String userId, Map<String, dynamic> rate) =>
      YourRateRefusalKey.of(
        userId: userId,
        companyId: rate[DatabaseConstants.companyIdColumn] as String,
        category: rate[DatabaseConstants.categoryColumn] as String,
        itemName: rate[DatabaseConstants.itemNameColumn] as String,
        equipmentMethod:
            rate[DatabaseConstants.equipmentMethodColumn] as String?,
      );

  Future<void> _recordRefusal(
    PowerSyncDatabase database,
    CrudEntry operation,
  ) async {
    final refusedAmount = _refusedRateAmount(operation);
    if (refusedAmount == null) return;
    final userId = _batchUserId;
    final item = await _phoneRateOf(database, operation);
    if (userId == null || item == null) return;

    await database.execute(
      'INSERT OR REPLACE INTO ${DatabaseConstants.yourRateRefusalsTable} '
      '(${DatabaseConstants.idColumn}, ${DatabaseConstants.userIdColumn}, '
      '${DatabaseConstants.companyIdColumn}, '
      '${DatabaseConstants.categoryColumn}, '
      '${DatabaseConstants.refusedRowIdColumn}, '
      '${DatabaseConstants.itemNameColumn}, '
      '${DatabaseConstants.equipmentMethodColumn}, '
      '${DatabaseConstants.entryLabelColumn}, '
      '${DatabaseConstants.refusedAmountColumn}, '
      '${DatabaseConstants.acceptedAmountColumn}, '
      '${DatabaseConstants.shownAtColumn}) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL)',
      [
        _refusalKeyOf(userId, item),
        userId,
        item[DatabaseConstants.companyIdColumn],
        item[DatabaseConstants.categoryColumn],
        operation.id,
        item[DatabaseConstants.itemNameColumn],
        item[DatabaseConstants.equipmentMethodColumn],
        item[DatabaseConstants.entryLabelColumn],
        refusedAmount,
        await _lastAcceptedAmountOrNull(operation, item),
      ],
    );
  }

  double? _refusedRateAmount(CrudEntry operation) =>
      (operation.opData?[DatabaseConstants.rateAmountColumn] as num?)
          ?.toDouble();

  // The accepted row is found by what the item is, not by the refused row's
  // id: a refused insert has an id the server never saw.
  Future<double?> _lastAcceptedAmountOrNull(
    CrudEntry operation,
    Map<String, dynamic> item,
  ) async {
    try {
      final rows = await _withinTimeout(
        _supabaseWrapper.selectMatch(
          table: operation.table,
          filters: {
            DatabaseConstants.companyIdColumn:
                item[DatabaseConstants.companyIdColumn],
            DatabaseConstants.categoryColumn:
                item[DatabaseConstants.categoryColumn],
          },
        ),
      );
      final accepted = rows
          .where((row) => _hasSameRateKey(row, item))
          .firstOrNull;
      return (accepted?[DatabaseConstants.rateAmountColumn] as num?)
          ?.toDouble();
    } catch (error) {
      _logger.warning(
        'Could not read the last accepted price: ${error.runtimeType}',
        error,
      );
      return null;
    }
  }

  Future<bool> _overwroteRateWithSameKey(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) async {
    final rate = operation.opData;
    if (operation.op != UpdateType.put || rate == null) return false;
    if (PostgresErrorCode.fromCode(error.code) !=
        PostgresErrorCode.uniqueViolation) {
      return false;
    }

    _ensureBatchUserIsActive();
    final saved = await _withinTimeout(
      _supabaseWrapper.selectMatch(
        table: operation.table,
        filters: {
          DatabaseConstants.companyIdColumn:
              rate[DatabaseConstants.companyIdColumn],
          DatabaseConstants.categoryColumn:
              rate[DatabaseConstants.categoryColumn],
        },
      ),
    );
    final sameKey = saved
        .where((row) => _hasSameRateKey(row, rate))
        .firstOrNull;
    if (sameKey == null) return false;

    _logger.info(
      'Another phone saved this your_rates entry first; '
      'this change overwrites it, so the last change received wins',
    );
    _ensureBatchUserIsActive();
    await _withinTimeout(
      _supabaseWrapper.update(
        table: operation.table,
        data: rate,
        filterColumn: DatabaseConstants.idColumn,
        filterValue: sameKey[DatabaseConstants.idColumn],
      ),
    );
    return true;
  }

  bool _hasSameRateKey(Map<String, dynamic> saved, Map<String, dynamic> rate) {
    return _rateKey(saved[DatabaseConstants.itemNameColumn]) ==
            _rateKey(rate[DatabaseConstants.itemNameColumn]) &&
        saved[DatabaseConstants.equipmentMethodColumn] ==
            rate[DatabaseConstants.equipmentMethodColumn] &&
        _rateKey(saved[DatabaseConstants.entryLabelColumn]) ==
            _rateKey(rate[DatabaseConstants.entryLabelColumn]);
  }

  String? _rateKey(Object? text) {
    final key = text == null
        ? null
        : YourRateRefusalKey.normalizeName(text as String);
    return (key == null || key.isEmpty) ? null : key;
  }

  bool _isRefusedContactChange(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) {
    if (operation.table != DatabaseConstants.projectContactsTable) return false;
    return const {
      PostgresErrorCode.checkViolation,
      PostgresErrorCode.uniqueViolation,
    }.contains(PostgresErrorCode.fromCode(error.code));
  }

  bool _isDuplicateDefault(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) =>
      operation.table == DatabaseConstants.userCalculatorStoresTable &&
      operation.op != UpdateType.delete &&
      PostgresErrorCode.fromCode(error.code) ==
          PostgresErrorCode.uniqueViolation;

  Future<bool> _overwroteDefaultWithSameSeed(CrudEntry operation) async {
    final sent = operation.opData;
    if (sent == null) return false;
    final row = _withDecodedJsonColumn(operation.table, sent);
    final userId = row[DatabaseConstants.userIdColumn];
    final kind = row[DatabaseConstants.storeKindColumn];
    final seed = _seedOf(row);
    if (userId == null || kind == null || seed == null) return false;

    _ensureBatchUserIsActive();
    final saved = await _withinTimeout(
      _supabaseWrapper.selectMatch(
        table: operation.table,
        filters: {
          DatabaseConstants.userIdColumn: userId,
          DatabaseConstants.storeKindColumn: kind,
        },
      ),
    );
    final live = saved
        .where(
          (candidate) =>
              candidate[DatabaseConstants.deletedAtColumn] == null &&
              _seedOf(candidate) == seed,
        )
        .firstOrNull;
    if (live == null) return false;

    _logger.info(
      'Another phone changed this default first; '
      'this change overwrites it, so the last change received wins',
    );
    _ensureBatchUserIsActive();
    await _withinTimeout(
      _supabaseWrapper.update(
        table: operation.table,
        data: row,
        filterColumn: DatabaseConstants.idColumn,
        filterValue: live[DatabaseConstants.idColumn],
      ),
    );
    return true;
  }

  String? _seedOf(Map<String, dynamic> row) {
    final values = row[DatabaseConstants.valuesColumn];
    return values is Map ? values[DatabaseConstants.seedKey] as String? : null;
  }

  bool _isRefusedRateChange(
    supabase.PostgrestException error,
    CrudEntry operation,
  ) {
    if (operation.table != DatabaseConstants.yourRatesTable) return false;
    final code = PostgresErrorCode.fromCode(error.code);
    return code == PostgresErrorCode.checkViolation ||
        code == PostgresErrorCode.uniqueViolation ||
        code == PostgresErrorCode.rlsViolation ||
        (operation.op == UpdateType.patch &&
            code == PostgresErrorCode.noDataFound);
  }

  // Applies a single local CRUD operation to the corresponding Supabase table,
  // mapping the PowerSync UpdateType to an upsert, update, or delete. Throws a
  // StateError if opData is missing for a put or patch.
  Future<void> _processOperation(CrudEntry operation) async {
    _ensureBatchUserIsActive();
    _logger.debug(
      'Processing ${operation.op} operation on table ${operation.table}',
    );

    switch (operation.op) {
      case UpdateType.put:
        final putData = operation.opData;
        if (putData == null) {
          throw StateError(
            'opData is null for PUT operation on table ${operation.table}',
          );
        }
        await _withinTimeout(
          _supabaseWrapper.upsert(
            table: operation.table,
            data: {
              ..._withNullsForOmittedColumns(
                operation.table,
                _withDecodedJsonColumn(operation.table, putData),
              ),
              'id': operation.id,
            },
            onConflict: 'id',
          ),
        );
      case UpdateType.patch:
        final patchData = operation.opData;
        if (patchData == null) {
          throw StateError(
            'opData is null for PATCH operation on table ${operation.table}',
          );
        }
        await _withinTimeout(
          _supabaseWrapper.update(
            table: operation.table,
            data: _withDecodedJsonColumn(operation.table, patchData),
            filterColumn: 'id',
            filterValue: operation.id,
          ),
        );
      case UpdateType.delete:
        await _withinTimeout(
          _supabaseWrapper.delete(
            table: operation.table,
            filterColumn: 'id',
            filterValue: operation.id,
          ),
        );
    }
  }

  Future<T> _withinTimeout<T>(Future<T> request) =>
      request.timeout(_requestTimeout);

  Map<String, dynamic> _withNullsForOmittedColumns(
    String table,
    Map<String, dynamic> row,
  ) {
    if (!_sentWithEveryColumn.contains(table)) return row;
    final columns = schema.tables
        .singleWhere((candidate) => candidate.name == table)
        .columns;
    return {for (final column in columns) column.name: null, ...row};
  }

  Map<String, dynamic> _withDecodedJsonColumn(
    String table,
    Map<String, dynamic> row,
  ) {
    final column = _jsonTextColumnByTable[table];
    if (column == null) return row;
    final text = row[column];
    if (text is! String) return row;
    return {...row, column: jsonDecode(text)};
  }

  Future<void> _handleUploadError(
    Object error,
    CrudTransaction transaction,
  ) async {
    if (error is supabase.PostgrestException && error.code == '42501') {
      _ensureValidSessionBehindDenial();
      _logger.warning(
        'RLS denial detected (code 42501). '
        'Marking transaction as complete to unblock upload queue.',
      );

      await transaction.complete();

      // TODO: [CA-660] Emit conflict event to UI layer when RLS denial is detected.
      // https://ripplearc.youtrack.cloud/issue/CA-660
      // The local optimistic change persists in SQLite, but was rejected by the server.
      // Users should be notified via a conflict notification UI.
      return;
    }

    if (error is TimeoutException) {
      _logger.warning(
        'A request got no answer in time. PowerSync will retry automatically.',
      );
      throw error;
    }

    _logger.error(
      'Transient error during upload: ${error.runtimeType}. '
      'PowerSync will retry automatically.',
      error,
    );
    throw error;
  }
}

class _UploadMustWait implements Exception {
  const _UploadMustWait();
}
