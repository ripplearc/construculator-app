import 'dart:async';

import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/project/data/data_source/interfaces/local_project_contact_data_source.dart';
import 'package:construculator/libraries/project/data/models/project_contact_dto.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:flutter/foundation.dart';

/// Reads and writes project contacts in the phone's PowerSync database.
///
/// The contacts arrive with the on-demand `user_cost_estimates` sync stream, so
/// a watch holds that stream while it is listened to. It does not wait for a
/// first sync: it shows what the phone holds and follows the rows as they
/// arrive.
///
/// Failures are logged here, at the storage boundary, and rethrown for the
/// repository to translate.
class PowerSyncLocalProjectContactDataSource
    implements LocalProjectContactDataSource {
  final PowerSyncDatabaseWrapper _database;
  final Clock _clock;
  static final _logger = AppLogger().tag(
    'PowerSyncLocalProjectContactDataSource',
  );

  static const _syncStreamName = 'user_cost_estimates';

  static const _selectSql =
      'SELECT * FROM ${DatabaseConstants.projectContactsTable} '
      'WHERE ${DatabaseConstants.projectIdColumn} = ?';

  static const _insertSql =
      'INSERT INTO ${DatabaseConstants.projectContactsTable} '
      '(${DatabaseConstants.idColumn}, ${DatabaseConstants.projectIdColumn}, '
      '${DatabaseConstants.nameColumn}, ${DatabaseConstants.roleColumn}, '
      '${DatabaseConstants.otherRoleColumn}, '
      '${DatabaseConstants.emailColumn}, ${DatabaseConstants.createdAtColumn}, '
      '${DatabaseConstants.updatedAtColumn}) VALUES (?, ?, ?, ?, ?, ?, ?, ?)';

  /// Creates a data source over [_database], stamping writes from [_clock].
  PowerSyncLocalProjectContactDataSource({
    required this._database,
    required this._clock,
  });

  @override
  Stream<List<ProjectContactDto>> watchContactsByProjectId(String projectId) {
    return Stream.multi((controller) async {
      SyncStreamHandle? handle;
      StreamSubscription<List<ProjectContactDto>>? subscription;
      var cancelled = false;

      controller.onCancel = () async {
        cancelled = true;
        await subscription?.cancel();
        handle?.unsubscribe();
        handle = null;
      };

      void fail(Object error, StackTrace stack) {
        _logger.error(
          'Failed to read the project contacts from the phone',
          error,
          stack,
        );
        controller.addError(error, stack);
      }

      try {
        final activated = await _database.syncStream(_syncStreamName);
        if (cancelled) {
          activated.unsubscribe();
          return;
        }
        handle = activated;
      } catch (error, stack) {
        fail(error, stack);
        await controller.close();
        return;
      }

      subscription = _database
          .watch(_selectSql, parameters: [projectId])
          .map((rows) => rows.map(ProjectContactDto.fromRow).toList())
          .distinct(listEquals)
          .listen(controller.add, onError: fail, onDone: controller.close);
    });
  }

  @override
  Future<List<ProjectContactDto>> loadContactsByProjectId(
    String projectId,
  ) async {
    try {
      final rows = await _database.getAll(_selectSql, [projectId]);
      return rows.map(ProjectContactDto.fromRow).toList();
    } catch (error, stack) {
      _logger.error(
        'Failed to read the project contacts from the phone',
        error,
        stack,
      );
      rethrow;
    }
  }

  @override
  Future<void> insertContact(ProjectContactDto contact) async {
    final now = _clock.now().toUtc().toIso8601String();
    try {
      await _database.execute(_insertSql, [
        contact.id,
        contact.projectId,
        contact.name,
        contact.role,
        contact.otherRole,
        contact.email,
        now,
        now,
      ]);
    } catch (error, stack) {
      if ('$error'.contains('UNIQUE constraint failed')) {
        _logger.warning('A project contact with this id is already stored');
        rethrow;
      }
      _logger.error(
        'Failed to save a project contact on the phone',
        error,
        stack,
      );
      rethrow;
    }
  }
}
