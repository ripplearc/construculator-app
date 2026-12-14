import 'dart:async';

import 'package:construculator/libraries/auth/check/kept_data_limit_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const days = 30;
  final startOfRun = DateTime.utc(2026, 12, 1, 9);

  late FakeDeviceSpaceStorageService deviceSpace;
  late FakeClockImpl clock;
  late KeptDataLimitService service;

  Future<void> seedLastOpened(DateTime value) =>
      deviceSpace.saveSetting<String>(
        DeviceSetting.lastOpenedDate,
        value.toIso8601String(),
      );

  DateTime? savedLastOpened() {
    final saved = deviceSpace.valueOf(DeviceSetting.lastOpenedDate);
    return saved is String ? DateTime.parse(saved) : null;
  }

  setUp(() {
    deviceSpace = FakeDeviceSpaceStorageService();
    clock = FakeClockImpl(startOfRun);
    // ignore: no_direct_instantiation, reason: the class under test is built from its fakes
    service = KeptDataLimitService(
      deviceSpace: deviceSpace,
      clock: clock,
      days: days,
    );
  });

  group('KeptDataLimitService', () {
    group('recordStartAndCheckClock', () {
      test('does not trust the first start and saves its time', () async {
        final reading = await service.recordStartAndCheckClock();

        expect(reading.isTrusted, isFalse);
        expect(reading.now, startOfRun);
        expect(savedLastOpened(), startOfRun);
      });

      test('trusts a start one day after the last one', () async {
        await seedLastOpened(startOfRun.subtract(const Duration(days: 1)));

        final reading = await service.recordStartAndCheckClock();

        expect(reading.isTrusted, isTrue);
        expect(savedLastOpened(), startOfRun);
      });

      test('trusts a start at the same time as the last one', () async {
        await seedLastOpened(startOfRun);

        expect((await service.recordStartAndCheckClock()).isTrusted, isTrue);
      });

      test('trusts a jump of exactly twice the limit', () async {
        await seedLastOpened(
          startOfRun.subtract(const Duration(days: days * 2)),
        );

        expect((await service.recordStartAndCheckClock()).isTrusted, isTrue);
      });

      test(
        'does not trust a jump of one second over twice the limit',
        () async {
          await seedLastOpened(
            startOfRun.subtract(const Duration(days: days * 2, seconds: 1)),
          );

          final reading = await service.recordStartAndCheckClock();

          expect(reading.isTrusted, isFalse);
          expect(savedLastOpened(), startOfRun);
        },
      );

      test('does not trust a clock one second before the last start', () async {
        await seedLastOpened(startOfRun.add(const Duration(seconds: 1)));

        final reading = await service.recordStartAndCheckClock();

        expect(reading.isTrusted, isFalse);
      });

      test('re-bases the last start to now after a backward step', () async {
        await seedLastOpened(startOfRun.add(const Duration(days: 400)));

        await service.recordStartAndCheckClock();

        expect(savedLastOpened(), startOfRun);
      });

      test('trusts the next start after a backward step', () async {
        await seedLastOpened(startOfRun.add(const Duration(days: 400)));
        await service.recordStartAndCheckClock();
        clock.advance(const Duration(days: 1));

        expect((await service.recordStartAndCheckClock()).isTrusted, isTrue);
      });

      test('does not trust a saved value that is not a date', () async {
        await deviceSpace.saveSetting<String>(
          DeviceSetting.lastOpenedDate,
          'oops',
        );

        final reading = await service.recordStartAndCheckClock();

        expect(reading.isTrusted, isFalse);
        expect(savedLastOpened(), startOfRun);
      });

      test('does not trust a saved value that is not a string', () async {
        await deviceSpace.saveSetting<int>(DeviceSetting.lastOpenedDate, 5);

        expect((await service.recordStartAndCheckClock()).isTrusted, isFalse);
      });

      test('compares times in UTC when the clock reads local time', () async {
        await seedLastOpened(DateTime.utc(2026, 11, 30, 9));
        clock.set(DateTime(2026, 12, 1, 9));

        final reading = await service.recordStartAndCheckClock();

        expect(reading.now.isUtc, isTrue);
        expect(reading.now, DateTime(2026, 12, 1, 9).toUtc());
      });

      test(
        'does not trust the start when the device space cannot be read',
        () async {
          await seedLastOpened(startOfRun.subtract(const Duration(days: 1)));
          deviceSpace.shouldThrowOnRead = true;

          final reading = await service.recordStartAndCheckClock();

          expect(reading.isTrusted, isFalse);
          expect(reading.now, startOfRun);
        },
      );

      test(
        'does not trust the start when the device space does not answer in time',
        () async {
          await seedLastOpened(startOfRun.subtract(const Duration(days: 1)));
          deviceSpace.holdReadsUntil = Completer<void>().future;
          // ignore: no_direct_instantiation, reason: a short timeout is built from the same fakes
          final impatient = KeptDataLimitService(
            deviceSpace: deviceSpace,
            clock: clock,
            days: days,
            storageTimeout: const Duration(milliseconds: 10),
          );

          final reading = await impatient.recordStartAndCheckClock();

          expect(reading.isTrusted, isFalse);
          expect(reading.now, startOfRun);
        },
      );

      test(
        'does not trust the start when the device space cannot be written',
        () async {
          await seedLastOpened(startOfRun.subtract(const Duration(days: 1)));
          deviceSpace.shouldThrowOnWrite = true;

          final reading = await service.recordStartAndCheckClock();

          expect(reading.isTrusted, isFalse);
          expect(reading.now, startOfRun);
        },
      );
    });

    group('isExpired', () {
      final signedOut = startOfRun.subtract(const Duration(days: 100));
      const trusted = true;

      StartClockReading readingAt(DateTime now, {bool isTrusted = trusted}) =>
          StartClockReading(now: now, isTrusted: isTrusted);

      test('is false one second before the limit', () {
        final reading = readingAt(
          signedOut.add(const Duration(days: days, seconds: -1)),
        );

        expect(service.isExpired(signedOut, reading), isFalse);
      });

      test('is false exactly at the limit', () {
        final reading = readingAt(signedOut.add(const Duration(days: days)));

        expect(service.isExpired(signedOut, reading), isFalse);
      });

      test('is true one second after the limit', () {
        final reading = readingAt(
          signedOut.add(const Duration(days: days, seconds: 1)),
        );

        expect(service.isExpired(signedOut, reading), isTrue);
      });

      test('is false for an old sign-out when the reading is not trusted', () {
        final reading = readingAt(startOfRun, isTrusted: false);

        expect(service.isExpired(signedOut, reading), isFalse);
      });

      test('is false when the sign-out date lies after now', () {
        final reading = readingAt(startOfRun);

        expect(
          service.isExpired(startOfRun.add(const Duration(days: 1)), reading),
          isFalse,
        );
      });

      test('uses the limit it was built with', () {
        // ignore: no_direct_instantiation, reason: a second limit is built from the same fakes
        final sevenDays = KeptDataLimitService(
          deviceSpace: deviceSpace,
          clock: clock,
          days: 7,
        );
        final reading = readingAt(signedOut.add(const Duration(days: 8)));

        expect(sevenDays.isExpired(signedOut, reading), isTrue);
        expect(service.isExpired(signedOut, reading), isFalse);
      });
    });

    group('clampSignOutDate', () {
      final reading = StartClockReading(now: startOfRun, isTrusted: true);

      test('lowers a sign-out date that lies after now to now', () {
        final later = startOfRun.add(const Duration(seconds: 1));

        expect(service.clampSignOutDate(later, reading), startOfRun);
      });

      test('keeps a sign-out date before now', () {
        final earlier = startOfRun.subtract(const Duration(seconds: 1));

        expect(service.clampSignOutDate(earlier, reading), earlier);
      });

      test('keeps a sign-out date equal to now', () {
        expect(service.clampSignOutDate(startOfRun, reading), startOfRun);
      });

      test(
        'keeps a sign-out date after now when the reading is not trusted',
        () {
          final later = startOfRun.add(const Duration(days: 3));
          final untrusted = StartClockReading(
            now: startOfRun,
            isTrusted: false,
          );

          expect(service.clampSignOutDate(later, untrusted), later);
        },
      );
    });
  });
}
