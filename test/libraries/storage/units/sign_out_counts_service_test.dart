import 'package:construculator/libraries/storage/models/delete_counts.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/sign_out_counts.dart';
import 'package:construculator/libraries/storage/sign_out_counts_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/sign_out_counts_test_helpers.dart';

void main() {
  group('SignOutCountsService', () {
    const ownerChange = DeleteCounts(
      isOwnerChange: true,
      isNoOwnerRecordSignOut: false,
      unsentEditsDeleted: 0,
    );

    late FakeDeviceSpaceStorageService deviceSpace;
    late SignOutCountsService service;

    setUp(() {
      deviceSpace = FakeDeviceSpaceStorageService();
      service = buildSignOutCountsService(deviceSpace);
    });

    test('reads zero for every count when nothing was added', () async {
      expect(
        await service.read(),
        const SignOutCounts(
          ownerChanges: 0,
          noOwnerRecordSignOuts: 0,
          unsentEditsDeleted: 0,
        ),
      );
    });

    test('adds one owner change to what is already stored', () async {
      await service.add(ownerChange);
      await service.add(ownerChange);

      expect((await service.read()).ownerChanges, 2);
    });

    test('adds one sign-out with no owner record', () async {
      await service.add(
        const DeleteCounts(
          isOwnerChange: false,
          isNoOwnerRecordSignOut: true,
          unsentEditsDeleted: 0,
        ),
      );

      expect(
        await service.read(),
        const SignOutCounts(
          ownerChanges: 0,
          noOwnerRecordSignOuts: 1,
          unsentEditsDeleted: 0,
        ),
      );
    });

    test('adds the number of unsent edits deleted', () async {
      await service.add(
        const DeleteCounts(
          isOwnerChange: false,
          isNoOwnerRecordSignOut: false,
          unsentEditsDeleted: 4,
        ),
      );
      await service.add(
        const DeleteCounts(
          isOwnerChange: false,
          isNoOwnerRecordSignOut: false,
          unsentEditsDeleted: 3,
        ),
      );

      expect((await service.read()).unsentEditsDeleted, 7);
    });

    test('writes nothing for a count that is zero', () async {
      await service.add(
        const DeleteCounts(
          isOwnerChange: false,
          isNoOwnerRecordSignOut: false,
          unsentEditsDeleted: 0,
        ),
      );

      expect(deviceSpace.valueOf(DeviceSetting.ownerChangeCount), isNull);
      expect(
        deviceSpace.valueOf(DeviceSetting.noOwnerRecordSignOutCount),
        isNull,
      );
      expect(
        deviceSpace.valueOf(DeviceSetting.unsentEditsDeletedCount),
        isNull,
      );
    });

    test('keeps the other counts when one count cannot be written', () async {
      deviceSpace.settingsThatFailToWrite.add(DeviceSetting.ownerChangeCount);

      await service.add(
        const DeleteCounts(
          isOwnerChange: true,
          isNoOwnerRecordSignOut: true,
          unsentEditsDeleted: 2,
        ),
      );

      expect(
        await service.read(),
        const SignOutCounts(
          ownerChanges: 0,
          noOwnerRecordSignOuts: 1,
          unsentEditsDeleted: 2,
        ),
      );
    });

    test('does not throw when the device space cannot be read', () async {
      deviceSpace.shouldThrowOnRead = true;

      await service.add(ownerChange);

      deviceSpace.shouldThrowOnRead = false;
      expect((await service.read()).ownerChanges, 0);
    });

    test('read throws when the device space cannot be read', () async {
      deviceSpace.shouldThrowOnRead = true;

      await expectLater(service.read(), throwsException);
    });

    group('holdUnsentEdits', () {
      Object? held() => deviceSpace.valueOf(DeviceSetting.heldUnsentEditsCount);

      test('saves the number and returns it', () async {
        expect(await service.holdUnsentEdits(4), 4);
        expect(held(), 4);
      });

      test('saves nothing for zero', () async {
        expect(await service.holdUnsentEdits(0), 0);
        expect(held(), isNull);
      });

      test('keeps a larger number an unfinished run saved', () async {
        await service.holdUnsentEdits(4);

        expect(await service.holdUnsentEdits(1), 4);
        expect(held(), 4);
      });

      test('replaces a smaller number with the new one', () async {
        await service.holdUnsentEdits(4);

        expect(await service.holdUnsentEdits(6), 6);
        expect(held(), 6);
      });

      test('returns the number when it cannot be saved', () async {
        deviceSpace.shouldThrowOnWrite = true;

        expect(await service.holdUnsentEdits(3), 3);
      });

      test('returns the number when the device space cannot be read', () async {
        deviceSpace.shouldThrowOnRead = true;

        expect(await service.holdUnsentEdits(3), 3);
      });

      test('is dropped by add', () async {
        await service.holdUnsentEdits(4);

        await service.add(ownerChange);

        expect(held(), isNull);
      });

      test('does not stop add when it cannot be dropped', () async {
        deviceSpace.shouldThrowOnRemove = true;

        await service.add(ownerChange);

        expect((await service.read()).ownerChanges, 1);
      });
    });
  });
}
