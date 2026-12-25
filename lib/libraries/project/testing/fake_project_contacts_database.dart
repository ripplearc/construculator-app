import 'dart:async';

import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_database_wrapper.dart';

/// A [FakePowerSyncDatabaseWrapper] that remembers the `project_contacts`
/// rows written to it, so a read or a watch finds what an earlier step wrote.
///
/// It emulates only the statements `PowerSyncLocalProjectContactDataSource`
/// issues: the `SELECT` by project id, read once or watched, and the `INSERT`,
/// which refuses a row whose id is already there, as the real table does. A
/// read of another table or by another column throws.
class FakeProjectContactsDatabase extends FakePowerSyncDatabaseWrapper {
  static const _selectByProject =
      'SELECT * FROM project_contacts WHERE project_id = ?';
  static final _insertColumns = RegExp(r'\(([^)]*)\)\s*VALUES');

  final List<Map<String, Object?>> _rows = [];
  final _firstWatch = Completer<void>();
  // Synchronous, so each change is read as the rows stood when it was made.
  final _changes = StreamController<void>.broadcast(sync: true);

  /// While set, the next `INSERT` first stores this row, as another write
  /// landing in between would, and then throws.
  Map<String, Object?>? rowWrittenDuringNextInsert;

  /// Completes once the rows have been watched.
  Future<void> get firstWatch => _firstWatch.future;

  /// The stored rows, in the order they were written.
  List<Map<String, Object?>> get rows => List.unmodifiable(_rows);

  /// Stores [row] as a row the sync stream delivered.
  void deliver(Map<String, Object?> row) {
    _rows.add(row);
    _changes.add(null);
  }

  /// Sends the current rows to the watchers again, as a change to another
  /// project's row does.
  void touch() => _changes.add(null);

  @override
  Future<List<Map<String, dynamic>>> getAll(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    await super.getAll(sql, parameters);
    _checkRead(sql);
    return _rowsOf(parameters.single);
  }

  @override
  Stream<List<Map<String, dynamic>>> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = kDefaultWatchThrottle,
  }) {
    super.watch(sql, parameters: parameters, throttle: throttle);
    _checkRead(sql);
    return Stream.multi((controller) {
      controller.add(_rowsOf(parameters.single));
      final subscription = _changes.stream.listen(
        (_) => controller.add(_rowsOf(parameters.single)),
      );
      controller.onCancel = subscription.cancel;
      if (!_firstWatch.isCompleted) _firstWatch.complete();
    });
  }

  @override
  Future<void> execute(
    String sql, [
    List<Object?> parameters = const [],
  ]) async {
    await super.execute(sql, parameters);
    final meanwhile = rowWrittenDuringNextInsert;
    if (meanwhile != null) {
      rowWrittenDuringNextInsert = null;
      deliver(meanwhile);
      throw StateError('UNIQUE constraint failed');
    }
    final written = sql.startsWith('INSERT INTO project_contacts ')
        ? _insertColumns.firstMatch(sql)?.group(1)
        : null;
    if (written == null) throw StateError('Not an INSERT: $sql');
    final columns = written.split(',').map((column) => column.trim()).toList();
    final row = Map<String, Object?>.fromIterables(columns, parameters);
    if (_rows.any((stored) => stored['id'] == row['id'])) {
      throw StateError('UNIQUE constraint failed');
    }
    deliver(row);
  }

  void _checkRead(String sql) {
    if (sql != _selectByProject) throw StateError('Unexpected read: $sql');
  }

  List<Map<String, dynamic>> _rowsOf(Object? projectId) => [
    for (final row in _rows)
      if (row['project_id'] == projectId) Map<String, dynamic>.from(row),
  ];
}
