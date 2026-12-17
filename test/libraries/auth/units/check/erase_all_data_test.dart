import 'dart:async';

import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/erase_all_data.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:construculator/libraries/auth/queue/auth_event_queue.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:construculator/libraries/sentry/fake_sentry_wrapper.dart';
import 'package:construculator/libraries/sentry/interfaces/sentry_wrapper.dart';
import 'package:construculator/libraries/storage/interfaces/owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_app_files_eraser.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_owner_record_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCheckFinishedState state;
  late FakePowerSyncManager powerSync;
  late FakeAppFilesEraser appFiles;
  late FakeStorageService userSpace;
  late FakeOwnerRecordStorageService ownerRecords;
  late FakeDeviceSpaceStorageService deviceSpace;
  late RetryAttempts attempts;
  late AuthEventQueue queue;
  late EraseAllData eraseAllData;

  setUp(() {
    state = FakeCheckFinishedState();
    powerSync = FakePowerSyncManager();
    appFiles = FakeAppFilesEraser();
    userSpace = FakeStorageService();
    ownerRecords = FakeOwnerRecordStorageService();
    deviceSpace = FakeDeviceSpaceStorageService();
    // ignore: no_direct_instantiation, reason: the real counter runs on a fake device space
    attempts = RetryAttempts(deviceSpace: deviceSpace);
    // ignore: no_direct_instantiation, reason: the queue is built from its settings
    queue = AuthEventQueue(
      actionTimeout: const Duration(milliseconds: 100),
      onUnstoppedRun: state.requireRestart,
    );
    // ignore: no_direct_instantiation, reason: the class under test runs on fakes
    eraseAllData = EraseAllData(
      queue: queue,
      state: state,
      powerSync: powerSync,
      appFiles: appFiles,
      userSpace: userSpace,
      ownerRecords: ownerRecords,
      attempts: attempts,
    );
    ownerRecords.seed(
      OwnerRecord(
        userId: 'user-old',
        pendingDelete: const PendingDelete.arrivalOf('user-a'),
      ),
    );
  });

  tearDown(() => state.dispose());

  group('EraseAllData', () {
    test('does nothing unless the state is blocked', () async {
      state.emit(const FinishedFor('user-a'));

      await eraseAllData.erase();

      expect(powerSync.closeCallCount, 0);
      expect(appFiles.eraseCallCount, 0);
      expect(state.value, const FinishedFor('user-a'));
    });

    test(
      'closes the database, erases the files and ends in restart required',
      () async {
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        expect(powerSync.closeCallCount, 1);
        expect(appFiles.eraseCallCount, 1);
        expect(state.value, const RestartRequired());
      },
    );

    test(
      'rewrites the owner record for the arriving user with no flag',
      () async {
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        final read = await ownerRecords.read() as OwnerRecordFound;
        expect(read.record, OwnerRecord(userId: 'user-a'));
      },
    );

    test('removes the owner record when nobody is signed in', () async {
      state.emit(const Blocked(null));

      await eraseAllData.erase();

      expect(await ownerRecords.read(), isA<OwnerRecordAbsent>());
    });

    test('repairs an owner record that cannot be read', () async {
      ownerRecords.shouldReadUnknown = true;
      state.emit(const Blocked(null));

      await eraseAllData.erase();

      ownerRecords.shouldReadUnknown = false;
      expect(await ownerRecords.read(), isA<OwnerRecordAbsent>());
    });

    test('clears the user space of the storage library', () async {
      await userSpace.saveData('key', 'value');
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();

      expect(await userSpace.getData<String>('key'), isNull);
    });

    test('still tries the other steps when closing the database fails, and '
        'leaves the owner record alone', () async {
      powerSync.shouldThrowOnClose = true;
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();

      final read = await ownerRecords.read() as OwnerRecordFound;
      expect(read.record.userId, 'user-old');
      expect(appFiles.eraseCallCount, 1);
      expect(state.value, const RestartRequired());
    });

    test('forgets the hung runs once the erase worked', () async {
      await attempts.recordHungRun();
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), isNull);
    });

    test('keeps the hung runs when a step failed', () async {
      await attempts.recordHungRun();
      appFiles.shouldThrowOnErase = true;
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('still asks for a restart when a step fails', () async {
      appFiles.shouldThrowOnErase = true;
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();

      expect(state.value, const RestartRequired());
    });

    test('a second erase after the restart is required does nothing', () async {
      state.emit(const Blocked('user-a'));
      await eraseAllData.erase();

      await eraseAllData.erase();

      expect(powerSync.closeCallCount, 1);
    });

    test('an erase queued behind another one does nothing', () async {
      state.emit(const Blocked('user-a'));

      await Future.wait([eraseAllData.erase(), eraseAllData.erase()]);

      expect(powerSync.closeCallCount, 1);
      expect(appFiles.eraseCallCount, 1);
    });

    test('does not wait for the queue when the state is not blocked', () async {
      await queue.enqueueWithoutEvent(
        item: (run) => run.step(() => Completer<void>().future),
        settle: (_) async {},
      );
      state.emit(const FinishedFor('user-a'));

      await eraseAllData.erase();

      expect(state.value, const FinishedFor('user-a'));
    });

    test('an erase that finds the state changed when its turn comes does '
        'nothing and does not ask for a restart', () async {
      state.emit(const Blocked('user-a'));
      final earlierItem = Completer<void>();
      final earlierItemDone = queue.enqueueWithoutEvent(
        item: (_) => earlierItem.future,
        settle: (_) async {},
      );

      final erasing = eraseAllData.erase();
      state.emit(const FinishedFor('user-a'));
      earlierItem.complete();
      await earlierItemDone;
      await erasing;

      expect(state.value, const FinishedFor('user-a'));
      expect(powerSync.closeCallCount, 0);
    });

    test(
      'still clears the user space when deleting the app files fails',
      () async {
        await userSpace.saveData('key', 'value');
        appFiles.shouldThrowOnErase = true;
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        expect(await userSpace.getData<String>('key'), isNull);
      },
    );

    test(
      'asks for a restart and keeps the owner record when a step hangs',
      () async {
        powerSync.closeGate = Completer<void>();
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        final read = await ownerRecords.read() as OwnerRecordFound;
        expect(read.record.userId, 'user-old');
        expect(appFiles.eraseCallCount, 0);
        expect(state.value, const RestartRequired());
      },
    );

    test('asks for a restart when forgetting the hung runs hangs', () async {
      deviceSpace.removeGate = Completer<void>();
      state.emit(const Blocked('user-a'));

      await eraseAllData.erase();
      deviceSpace.removeGate!.complete();

      expect(state.value, const RestartRequired());
    });

    group('Sentry', () {
      late FakeSentryWrapper sentry;

      setUp(() {
        sentry = FakeSentryWrapper();
        AppLogger.setSentryWrapper(sentry);
      });

      tearDown(() => AppLogger.setSentryWrapper(null));

      test('logs a warning when the erase worked', () async {
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        expect(
          sentry.breadcrumbs.where(
            (call) =>
                call.message.contains('Erased all data on this phone') &&
                call.level == SentryEventLevel.warning,
          ),
          hasLength(1),
        );
      });

      test('reports the first failed step with its own stack when several '
          'steps fail', () async {
        powerSync.shouldThrowOnClose = true;
        appFiles.shouldThrowOnErase = true;
        appFiles.errorToThrow = ArgumentError('erase failed');
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        final reported = sentry.exceptions.singleWhere(
          (call) => '${call.contexts}'.contains('Queue item failed'),
        );
        expect(reported.exception, isA<LoggedErrorType>());
        expect((reported.exception as LoggedErrorType).type, 'StateError');
        expect('${reported.stackTrace}', contains('disconnectAndClose'));
        expect('${reported.stackTrace}', isNot(contains('eraseAppFiles')));
      });

      test('gets no erase event when a step failed', () async {
        appFiles.shouldThrowOnErase = true;
        state.emit(const Blocked('user-a'));

        await eraseAllData.erase();

        expect(
          sentry.messages.where(
            (call) => call.message.contains('Erased all data on this phone'),
          ),
          isEmpty,
        );
      });
    });
  });
}
