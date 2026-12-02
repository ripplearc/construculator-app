import 'dart:async';

import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/models/schema.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';

import 'fake_cost_items_database.dart';

/// A [FakePowerSyncDatabaseWrapper] that remembers what is written to the
/// `your_rates` and `current_company` tables, so a write in one test step is
/// what a read in the next step finds, with no signal involved.
///
/// The base fake scripts each answer by SQL text. This one emulates only the
/// statements `LocalYourRatesDataSource` and
/// `PowerSyncLocalCurrentCompanyDataSource` issue: for `your_rates` the
/// filtered `SELECT`, the `SELECT` by id, an `INSERT`, an `UPDATE` by id and a
/// `DELETE` by id;
/// for `current_company` a `SELECT` by user id, an `INSERT` and a `DELETE`.
/// A read of `cost_estimates` finds no rows, as on a phone with no estimates.
/// Statements are still recorded in [executeCalls] and [getAllCalls].
class FakeYourRatesDatabase extends FakePowerSyncDatabaseWrapper {
  /// The `cost_items` table of the same database, which answers every
  /// statement that names that table.
  final FakeCostItemsDatabase costItems = FakeCostItemsDatabase();

  final List<Map<String, Object?>> _rows = [];

  /// Every row an `INSERT` has added since the last [reset], as stored.
  final List<Map<String, Object?>> insertedRows = [];

  /// The id of every row an `UPDATE` has changed since the last [reset].
  final List<Object?> updatedRowIds = [];

  /// The id of every row a `DELETE` has removed since the last [reset].
  final List<Object?> deletedRowIds = [];

  /// While true, deleting a saved rate throws, so a test can fail an undo
  /// without failing the save before it.
  bool failRowDeletes = false;

  /// While true, inserting a saved rate throws, so a test can fail the write
  /// after the clean-up in front of it has run.
  bool failRowInserts = false;

  /// While true, an `UPDATE` throws, so a test can fail marking a saved rate
  /// as used.
  bool failRowUpdates = false;

  var _rowDeleted = Completer<void>();

  /// Completes once the next `DELETE` of a saved rate runs. Read it before the
  /// action that causes the delete, then await it, so a test waits for the
  /// delete itself instead of for a number of event loop turns.
  Future<void> get nextRowDeleted => _rowDeleted.future;

  static final _statementTable = RegExp(
    r'(?:FROM|INTO|UPDATE)\s+(\w+)',
    caseSensitive: false,
  );
  static final _insertColumns = RegExp(r'\(([^)]*)\)\s*VALUES');
  static final _updateAssignments = RegExp(r'SET\s+(.+?)\s+WHERE');
  static final _assignedColumns = RegExp(r'(\w+)\s*=\s*\?');
  static final _nullableFilterColumns = RegExp(
    r'\?\s+IS\s+NULL\s+OR\s+(\w+)\s*=\s*\?',
  );
  static final _singleFilterColumn = RegExp(r'WHERE\s+(\w+)\s*=\s*\?\s*$');

  /// While set, every read waits for it to complete, so a test can hold a
  /// read open and look at the loading state.
  Completer<void>? getAllGate;

  /// While set, every `INSERT` into the saved rates waits for it to complete,
  /// so a test can hold a save open past its time limit.
  Completer<void>? insertGate;

  /// While set, an `UPDATE` of a saved rate waits for it to complete before it
  /// changes the row, so a test can hold a replace past its time limit.
  Completer<void>? updateGate;

  /// While set, a `DELETE` of a saved rate waits for it to complete before it
  /// removes the row, so a test can hold an undo that is still running.
  Completer<void>? deleteGate;

  /// Runs right after an `INSERT` of a saved rate adds its row, before the row
  /// is read back, so a test can make a sync bring another phone's version of
  /// that row at that moment.
  void Function()? afterInsert;

  /// Replaces the stored row that has the same id as [row], like a sync that
  /// brings another phone's version of it.
  void replaceRow(Map<String, Object?> row) {
    final index = _rows.indexWhere(
      (stored) =>
          stored[DatabaseConstants.idColumn] == row[DatabaseConstants.idColumn],
    );
    if (index == -1) throw StateError('No stored row with id ${row['id']}');
    _rows[index] = Map.of(row);
  }

  int _yourRatesReads = 0;
  int? _failingYourRatesRead;

  /// Makes the [readNumber]th `your_rates` read from now on throw, so a test
  /// can fail one read of a flow that reads more than once.
  void failYourRatesReadNumber(int readNumber) =>
      _failingYourRatesRead = _yourRatesReads + readNumber;

  final List<Map<String, Object?>> _companyRows = [];
  final Map<String, Map<String, Object?>> _refusalRows = {};

  /// While true, forgetting a refusal throws, so a test can fail that one
  /// write without failing the saves around it.
  bool failRefusalDeletes = false;

  var _refusalWatchOpened = Completer<void>();

  /// Completes once the next watch on the refused-defaults table opens. Read
  /// it before the action that opens the watch, then await it, so a test
  /// waits for the watch itself instead of for a number of event loop turns.
  Future<void> get nextRefusalWatchOpened => _refusalWatchOpened.future;

  /// How many watches on the refused-defaults table are open right now.
  int get openRefusalWatchCount => _openRefusalWatchCount;
  int _openRefusalWatchCount = 0;

  final StreamController<Object> _refusalFailures = StreamController.broadcast(
    sync: true,
  );

  /// Makes every open watch on the refused-defaults table report [error], as
  /// a failed read of the phone's database would.
  void failRefusalWatches(Object error) => _refusalFailures.add(error);

  final StreamController<void> _refusalChanges = StreamController.broadcast(
    sync: true,
  );

  /// Puts [row] in the refused-defaults table as the upload step would have.
  void seedRefusal(Map<String, Object?> row) {
    _refusalRows[row[DatabaseConstants.idColumn]! as String] = Map.of(row);
    _refusalChanges.add(null);
  }

  /// The refused-defaults row with [id], or null if there is none.
  Map<String, Object?>? refusalRow(String id) => _refusalRows[id];

  /// Keeps [companyId] on the phone for [userId], as a sign-in with signal
  /// would have.
  void keepCompanyOnPhone({required String userId, required String companyId}) {
    _companyRows.add({
      DatabaseConstants.userIdColumn: userId,
      DatabaseConstants.companyIdColumn: companyId,
    });
  }

  /// Puts [rows] on the phone as though sync had delivered them.
  void seedRows(List<Map<String, Object?>> rows) => rows.forEach(seedRow);

  /// Puts [row] on the phone as though sync had delivered it.
  void seedRow(Map<String, Object?> row) {
    _rows.add(Map.of(row));
    _refusalChanges.add(null);
  }

  // Mirrors the LEFT JOIN of the real watch: the refusal beside every saved
  // price of the same company, category and method, or beside null price
  // columns when there is none.
  List<Map<String, dynamic>> _refusalWithSavedPrices(
    Map<String, Object?> refusal,
  ) {
    final prices = _rows.where(
      (rate) =>
          rate[DatabaseConstants.companyIdColumn] ==
              refusal[DatabaseConstants.companyIdColumn] &&
          rate[DatabaseConstants.categoryColumn] ==
              refusal[DatabaseConstants.categoryColumn] &&
          rate[DatabaseConstants.equipmentMethodColumn] ==
              refusal[DatabaseConstants.equipmentMethodColumn],
    );
    if (prices.isEmpty) {
      return [
        {
          ...refusal,
          'rate_item_name': null,
          'rate_entry_label': null,
          'rate_amount': null,
        },
      ];
    }
    return [
      for (final rate in prices)
        {
          ...refusal,
          'rate_item_name': rate[DatabaseConstants.itemNameColumn],
          'rate_entry_label': rate[DatabaseConstants.entryLabelColumn],
          'rate_amount': rate[DatabaseConstants.rateAmountColumn],
        },
    ];
  }

  /// For the refused-defaults table, emits the row now and again after every
  /// change to that table, as the real database does. A watch of a cost
  /// estimate finds no row, as a phone that has not synced the estimate does.
  /// Any other query is answered by the base fake.
  @override
  Stream<List<Map<String, dynamic>>> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = kDefaultWatchThrottle,
  }) {
    if (sql.contains(DatabaseConstants.costItemsTable)) {
      return costItems.watch(sql, parameters: parameters, throttle: throttle);
    }
    if (sql.contains(DatabaseConstants.costEstimatesTable)) {
      return Stream.value(const []);
    }
    if (!sql.contains(DatabaseConstants.yourRateRefusalsTable)) {
      return super.watch(sql, parameters: parameters, throttle: throttle);
    }
    final id = parameters.single;
    List<Map<String, dynamic>> current() {
      final refusal = _refusalRows[id];
      return refusal == null ? [] : _refusalWithSavedPrices(refusal);
    }

    return Stream.multi((listener) {
      _openRefusalWatchCount++;
      final opened = _refusalWatchOpened;
      _refusalWatchOpened = Completer<void>();
      opened.complete();
      listener.add(current());
      final subscription = _refusalChanges.stream.listen(
        (_) => listener.add(current()),
      );
      final failures = _refusalFailures.stream.listen(listener.addError);
      listener.onCancel = () {
        _openRefusalWatchCount--;
        failures.cancel();
        return subscription.cancel();
      };
    });
  }

  @override
  Future<List<Map<String, dynamic>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    if (_isCostItemStatement(sql)) {
      return costItems.getAll(sql, parameters);
    }
    await super.getAll(sql, parameters);
    if (sql.contains(DatabaseConstants.yourRateRefusalsTable)) {
      if (parameters.isEmpty) {
        return [
          for (final row in _refusalRows.values) {...row},
        ];
      }
      final row = _refusalRows[parameters.single];
      return [
        if (row != null) {...row},
      ];
    }
    if (sql.contains(DatabaseConstants.currentCompanyTable)) {
      return [
        for (final row in _companyRows)
          if (row[DatabaseConstants.userIdColumn] == parameters.single)
            {
              DatabaseConstants.companyIdColumn:
                  row[DatabaseConstants.companyIdColumn],
            },
      ];
    }
    if (sql.contains(DatabaseConstants.costEstimatesTable)) return const [];
    _requireYourRatesTable(sql);
    await getAllGate?.future;
    if (++_yourRatesReads == _failingYourRatesRead) {
      throw StateError('the your_rates read was made to fail');
    }

    final filters = <String, Object?>{};
    final nullableFilters = _nullableFilterColumns.allMatches(sql).toList();
    if (nullableFilters.isNotEmpty) {
      for (var i = 0; i < nullableFilters.length; i++) {
        filters[nullableFilters[i].group(1)!] = parameters[i * 2 + 1];
      }
    } else {
      filters[_singleFilterColumn.firstMatch(sql)!.group(1)!] =
          parameters.single;
    }
    _requireKnownColumns(filters.keys, sql);
    return [
      for (final row in _rows)
        if (filters.entries.every(
          (filter) => filter.value == null || row[filter.key] == filter.value,
        ))
          {...row},
    ];
  }

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    if (_isCostItemStatement(sql)) {
      return costItems.execute(sql, parameters);
    }
    await super.execute(sql, parameters);
    if (sql.contains(DatabaseConstants.yourRateRefusalsTable)) {
      if (sql.startsWith('DELETE')) {
        if (failRefusalDeletes) throw StateError('disk full');
        _refusalRows.remove(parameters.single);
        _refusalChanges.add(null);
      } else if (sql.startsWith('INSERT')) {
        final columns = _insertColumns
            .firstMatch(sql)!
            .group(1)!
            .split(',')
            .map((column) => column.trim())
            .toList();
        seedRefusal({
          for (var i = 0; i < columns.length; i++)
            columns[i]: i < parameters.length ? parameters[i] : null,
        });
      } else {
        _refusalRows[parameters.last]?[DatabaseConstants.shownAtColumn] =
            parameters.first;
        _refusalChanges.add(null);
      }
      return;
    }
    if (sql.contains(DatabaseConstants.currentCompanyTable)) {
      if (sql.startsWith('DELETE')) {
        _companyRows.clear();
      } else {
        keepCompanyOnPhone(
          userId: parameters[1] as String,
          companyId: parameters[2] as String,
        );
      }
      return;
    }
    _requireYourRatesTable(sql);
    if (sql.startsWith('INSERT')) {
      await insertGate?.future;
      if (failRowInserts) throw StateError('disk full');
      final columns = _insertColumns
          .firstMatch(sql)!
          .group(1)!
          .split(',')
          .map((column) => column.trim())
          .toList();
      _requireKnownColumns(columns, sql);
      final inserted = <String, Object?>{
        for (var i = 0; i < columns.length; i++) columns[i]: parameters[i],
      };
      if (sql.startsWith('INSERT OR REPLACE')) {
        _rows.removeWhere(
          (row) =>
              row[DatabaseConstants.idColumn] ==
              inserted[DatabaseConstants.idColumn],
        );
      }
      _rows.add(inserted);
      insertedRows.add(inserted);
      afterInsert?.call();
      _refusalChanges.add(null);
    } else if (sql.startsWith('DELETE')) {
      if (failRowDeletes) throw StateError('disk full');
      _requireKnownColumns([
        _singleFilterColumn.firstMatch(sql)!.group(1)!,
      ], sql);
      await deleteGate?.future;
      _rows.removeWhere(
        (row) => row[DatabaseConstants.idColumn] == parameters.single,
      );
      deletedRowIds.add(parameters.single);
      _rowDeleted.complete();
      _rowDeleted = Completer<void>();
      _refusalChanges.add(null);
    } else if (sql.startsWith('UPDATE')) {
      await updateGate?.future;
      if (failRowUpdates) throw StateError('disk full');
      final assigned = _assignedColumns
          .allMatches(_updateAssignments.firstMatch(sql)!.group(1)!)
          .map((match) => match.group(1)!)
          .toList();
      final filterColumn = _singleFilterColumn.firstMatch(sql)!.group(1)!;
      _requireKnownColumns([...assigned, filterColumn], sql);
      final row = _rows.firstWhere(
        (candidate) => candidate[filterColumn] == parameters.last,
        orElse: () => const {},
      );
      if (row.isEmpty) return;
      updatedRowIds.add(row[DatabaseConstants.idColumn]);
      for (var i = 0; i < assigned.length; i++) {
        row[assigned[i]] = parameters[i];
      }
      _refusalChanges.add(null);
    }
  }

  void _requireYourRatesTable(String sql) {
    final table = _statementTable.firstMatch(sql)?.group(1);
    if (table != DatabaseConstants.yourRatesTable) {
      throw StateError('no such table $table in: $sql');
    }
  }

  void _requireKnownColumns(Iterable<String> columns, String sql) {
    final known = {
      DatabaseConstants.idColumn,
      ...schema.tables
          .firstWhere((table) => table.name == DatabaseConstants.yourRatesTable)
          .columns
          .map((column) => column.name),
    };
    final unknown = columns.where((column) => !known.contains(column));
    if (unknown.isNotEmpty) {
      throw StateError('no such column ${unknown.join(', ')} in: $sql');
    }
  }

  static bool _isCostItemStatement(String sql) =>
      sql.contains(DatabaseConstants.costItemsTable) ||
      sql.contains(DatabaseConstants.costItemRefusalsTable);

  @override
  void reset() {
    super.reset();
    costItems.reset();
    _rows.clear();
    _companyRows.clear();
    _refusalRows.clear();
    failRefusalDeletes = false;

    _openRefusalWatchCount = 0;
    getAllGate = null;
    insertGate = null;
    updateGate = null;
    deleteGate = null;
    afterInsert = null;
    failRowDeletes = false;
    failRowInserts = false;
    failRowUpdates = false;
    deletedRowIds.clear();
    _yourRatesReads = 0;
    _failingYourRatesRead = null;
    insertedRows.clear();
    updatedRowIds.clear();
  }
}
