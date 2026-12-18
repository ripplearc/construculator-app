import 'dart:async';

import 'package:construculator/libraries/auth/check/check_state.dart';
import 'package:construculator/libraries/auth/check/retry_attempts.dart';
import 'package:construculator/libraries/auth/check/testing/fake_check_finished_state.dart';
import 'package:construculator/libraries/auth/check/unstopped_run_handler.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeCheckFinishedState state;
  late FakeDeviceSpaceStorageService deviceSpace;
  late RetryAttempts attempts;
  late UnstoppedRunHandler handler;

  setUp(() {
    state = FakeCheckFinishedState();
    deviceSpace = FakeDeviceSpaceStorageService();
    // ignore: no_direct_instantiation, reason: the real counter runs on a fake device space
    attempts = RetryAttempts(deviceSpace: deviceSpace);
    // ignore: no_direct_instantiation, reason: the class under test runs on fakes
    handler = UnstoppedRunHandler(state: state, attempts: attempts);
  });

  tearDown(() => state.dispose());

  group('UnstoppedRunHandler', () {
    test('asks for a restart', () async {
      await handler.handle();

      expect(state.value, const RestartRequired());
    });

    test('counts the hung run on the phone', () async {
      await handler.handle();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('offers Erase afterwards', () async {
      await handler.handle();

      expect(await attempts.shouldOfferErase(userId: null, flag: null), isTrue);
    });

    test('still asks for a restart when the count cannot be saved', () async {
      deviceSpace.shouldThrowOnWrite = true;

      await handler.handle();

      expect(state.value, const RestartRequired());
    });

    test('asks for a restart before the hung run is counted', () async {
      deviceSpace.saveGate = Completer<void>();

      final handling = handler.handle();

      expect(state.value, const RestartRequired());
      deviceSpace.saveGate!.complete();
      await handling;
    });

    test('completes only after the hung run is counted', () async {
      deviceSpace.saveGate = Completer<void>();

      final handling = handler.handle();
      deviceSpace.saveGate!.complete();
      await handling;

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('counts a hung run once however many dropped items call it', () async {
      await handler.handle();
      await handler.handle();
      await handler.handle();

      expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test(
      'a later call completes without waiting for the first count',
      () async {
        deviceSpace.saveGate = Completer<void>();
        final first = handler.handle();

        await handler.handle();

        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), isNull);
        deviceSpace.saveGate!.complete();
        await first;
        expect(deviceSpace.valueOf(DeviceSetting.hungRunCount), 1);
      },
    );
  });
}
