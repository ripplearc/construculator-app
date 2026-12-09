import 'dart:async';

import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeDeviceSpaceStorageService', () {
    late FakeDeviceSpaceStorageService fake;

    setUp(() => fake = FakeDeviceSpaceStorageService());

    test('reads back a saved setting and exposes it through valueOf', () async {
      await fake.saveSetting<bool>(DeviceSetting.onboardingSeen, true);

      expect(await fake.getSetting<bool>(DeviceSetting.onboardingSeen), isTrue);
      expect(fake.valueOf(DeviceSetting.onboardingSeen), isTrue);
    });

    test('a value of another type reads as nothing', () async {
      await fake.saveSetting<int>(DeviceSetting.hungRunCount, 1);

      expect(await fake.getSetting<String>(DeviceSetting.hungRunCount), isNull);
    });

    test('a held read answers only after the hold is released', () {
      fakeAsync((async) {
        fake.saveSetting<int>(DeviceSetting.hungRunCount, 4);
        final release = Completer<void>();
        fake.holdReadsUntil = release.future;
        int? answer;
        fake
            .getSetting<int>(DeviceSetting.hungRunCount)
            .then((v) => answer = v);
        async.flushMicrotasks();
        expect(answer, isNull);
        release.complete();
        async.flushMicrotasks();
        expect(answer, 4);
      });
    });

    test('readStarted completes when a read starts, before the hold ends', () {
      fake.holdReadsUntil = Completer<void>().future;
      expect(fake.readStarted.isCompleted, isFalse);

      unawaited(fake.getSetting<int>(DeviceSetting.hungRunCount));

      expect(fake.readStarted.isCompleted, isTrue);
    });

    test('reset makes readStarted wait for the next read', () async {
      await fake.getSetting<int>(DeviceSetting.hungRunCount);
      expect(fake.readStarted.isCompleted, isTrue);

      fake.reset();

      expect(fake.readStarted.isCompleted, isFalse);
    });

    test('reset releases the hold', () async {
      fake.holdReadsUntil = Completer<void>().future;

      fake.reset();

      expect(await fake.getSetting<int>(DeviceSetting.hungRunCount), isNull);
    });

    test('removeSetting forgets the setting', () async {
      await fake.saveSetting<int>(DeviceSetting.hungRunCount, 1);

      await fake.removeSetting(DeviceSetting.hungRunCount);

      expect(fake.valueOf(DeviceSetting.hungRunCount), isNull);
    });

    test('a read fails while shouldThrowOnRead is set', () async {
      fake.shouldThrowOnRead = true;

      await expectLater(
        fake.getSetting<bool>(DeviceSetting.onboardingSeen),
        throwsException,
      );
    });

    test(
      'a write fails and stores nothing while shouldThrowOnWrite is set',
      () async {
        fake.shouldThrowOnWrite = true;

        await expectLater(
          fake.saveSetting<bool>(DeviceSetting.onboardingSeen, true),
          throwsStateError,
        );
        expect(fake.valueOf(DeviceSetting.onboardingSeen), isNull);
      },
    );

    test(
      'a write fails only for the settings in settingsThatFailToWrite',
      () async {
        fake.settingsThatFailToWrite.add(DeviceSetting.hungRunCount);

        await expectLater(
          fake.saveSetting<int>(DeviceSetting.hungRunCount, 1),
          throwsStateError,
        );
        await fake.saveSetting<bool>(DeviceSetting.onboardingSeen, true);

        expect(fake.valueOf(DeviceSetting.hungRunCount), isNull);
        expect(fake.valueOf(DeviceSetting.onboardingSeen), isTrue);
      },
    );

    test('reset clears the settings and the failure switches', () async {
      await fake.saveSetting<int>(DeviceSetting.hungRunCount, 1);
      fake.shouldThrowOnRead = true;
      fake.shouldThrowOnWrite = true;
      fake.settingsThatFailToWrite.add(DeviceSetting.hungRunCount);

      fake.reset();

      expect(fake.valueOf(DeviceSetting.hungRunCount), isNull);
      expect(await fake.getSetting<int>(DeviceSetting.hungRunCount), isNull);
      await fake.saveSetting<int>(DeviceSetting.hungRunCount, 2);
      expect(fake.valueOf(DeviceSetting.hungRunCount), 2);
    });

    test('removeSetting fails when told to, and keeps the value', () async {
      await fake.saveSetting(DeviceSetting.hungRunCount, 1);
      fake.shouldThrowOnRemove = true;

      await expectLater(
        fake.removeSetting(DeviceSetting.hungRunCount),
        throwsStateError,
      );
      expect(fake.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('reset also clears the remove failure switch', () async {
      fake.shouldThrowOnRemove = true;

      fake.reset();

      await expectLater(
        fake.removeSetting(DeviceSetting.hungRunCount),
        completes,
      );
    });

    test('a save waits for its gate', () async {
      fake.saveGate = Completer<void>();

      final saving = fake.saveSetting(DeviceSetting.hungRunCount, 1);
      expect(fake.valueOf(DeviceSetting.hungRunCount), isNull);
      fake.saveGate!.complete();
      await saving;

      expect(fake.valueOf(DeviceSetting.hungRunCount), 1);
    });

    test('a removal waits for its gate', () async {
      await fake.saveSetting(DeviceSetting.hungRunCount, 1);
      fake.removeGate = Completer<void>();

      final removing = fake.removeSetting(DeviceSetting.hungRunCount);
      expect(fake.valueOf(DeviceSetting.hungRunCount), 1);
      fake.removeGate!.complete();
      await removing;

      expect(fake.valueOf(DeviceSetting.hungRunCount), isNull);
    });

    test('reset forgets both gates', () async {
      fake.saveGate = Completer<void>();
      fake.removeGate = Completer<void>();

      fake.reset();

      expect(fake.saveGate, isNull);
      expect(fake.removeGate, isNull);
    });
  });
}
