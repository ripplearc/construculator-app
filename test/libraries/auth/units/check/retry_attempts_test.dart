import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/models/owner_record.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeDeviceSpaceStorageService deviceSpace;
  late RetryAttempts attempts;
  const arrival = PendingDelete.arrivalOf('user-a');

  setUp(() {
    deviceSpace = FakeDeviceSpaceStorageService();
    // ignore: no_direct_instantiation, reason: the class under test is built from its fake
    attempts = RetryAttempts(deviceSpace: deviceSpace);
  });

  Future<void> fail({String? user = 'user-a', PendingDelete? flag = arrival}) =>
      attempts.recordFailure(userId: user, flag: flag);

  Future<bool> offered({
    String? user = 'user-a',
    PendingDelete? flag = arrival,
  }) => attempts.shouldOfferErase(userId: user, flag: flag);

  group('RetryAttempts', () {
    test('does not offer Erase before any retry failed', () async {
      expect(await offered(), isFalse);
    });

    test('does not offer Erase after one failed retry', () async {
      await fail();

      expect(await offered(), isFalse);
    });

    test('offers Erase after two failed retries', () async {
      await fail();
      await fail();

      expect(await offered(), isTrue);
    });

    test('counts a flag that is built again for each retry', () async {
      final flags = [
        'user-a',
        'user-a',
        'user-a',
      ].map(PendingDelete.arrivalOf).toList();
      await fail(flag: flags[0]);
      await fail(flag: flags[1]);

      expect(await offered(flag: flags[2]), isTrue);
    });

    test(
      'forgetting the failures of one user restarts only its count',
      () async {
        await fail();
        await fail();
        await fail(user: 'user-b');
        await fail(user: 'user-b');

        attempts.forgetFailures(userId: 'user-a', flag: arrival);
        await fail();

        expect(await offered(), isFalse);
        expect(await offered(user: 'user-b'), isTrue);
      },
    );

    test('counts each user separately', () async {
      await fail();
      await fail(user: 'user-b');

      expect(await offered(), isFalse);
      expect(await offered(user: 'user-b'), isFalse);
    });

    test('counts each flag separately', () async {
      await fail();
      await fail(flag: const PendingDelete.logoutOrNoOwnerRecord());

      expect(await offered(), isFalse);
    });

    test(
      'counts failures when nobody is signed in and no flag is set',
      () async {
        await fail(user: null, flag: null);
        await fail(user: null, flag: null);

        expect(await offered(user: null, flag: null), isTrue);
      },
    );

    test(
      'a hung retry is saved on the phone and offers Erase at once',
      () async {
        await attempts.recordHungRun();

        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
        expect(await offered(), isTrue);
      },
    );

    test('hung runs add up across retries', () async {
      await attempts.recordHungRun();
      await attempts.recordHungRun();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 2);
    });

    test('offers Erase after a restart when a run hung before', () async {
      await deviceSpace.saveSetting(DeviceSetting.hungRunCount, 1);
      // ignore: no_direct_instantiation, reason: a new object stands for a restart
      final afterRestart = RetryAttempts(deviceSpace: deviceSpace);

      expect(
        await afterRestart.shouldOfferErase(userId: 'user-a', flag: arrival),
        isTrue,
      );
    });

    test('the in-memory count does not survive a restart', () async {
      await fail();
      await fail();
      // ignore: no_direct_instantiation, reason: a new object stands for a restart
      final afterRestart = RetryAttempts(deviceSpace: deviceSpace);

      expect(
        await afterRestart.shouldOfferErase(userId: 'user-a', flag: arrival),
        isFalse,
      );
    });

    test(
      'a hung-run count that cannot be saved does not fail the retry',
      () async {
        deviceSpace.shouldThrowOnWrite = true;

        await attempts.recordHungRun();

        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), isNull);
      },
    );

    test('a hung-run count that cannot be read counts as none', () async {
      deviceSpace.shouldThrowOnRead = true;

      expect(await offered(), isFalse);
    });

    test(
      'a hung-run count that cannot be read still lets two failures offer Erase',
      () async {
        deviceSpace.shouldThrowOnRead = true;
        await fail();
        await fail();

        expect(await offered(), isTrue);
      },
    );

    test('forgetting the hung runs stops offering Erase', () async {
      await attempts.recordHungRun();

      await attempts.forgetHungRuns();

      expect(await offered(), isFalse);
    });

    test('a hung-run count that cannot be removed does not throw and stays '
        'saved', () async {
      await attempts.recordHungRun();
      deviceSpace.shouldThrowOnRemove = true;

      await expectLater(attempts.forgetHungRuns(), completes);

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('has no hung runs before any was counted', () async {
      expect(await attempts.hasHungRuns(), isFalse);
    });

    test('has hung runs once one was counted', () async {
      await attempts.recordHungRun();

      expect(await attempts.hasHungRuns(), isTrue);
    });

    test('has no hung runs when the count cannot be read', () async {
      await attempts.recordHungRun();
      deviceSpace.shouldThrowOnRead = true;

      expect(await attempts.hasHungRuns(), isFalse);
    });
  });
}
