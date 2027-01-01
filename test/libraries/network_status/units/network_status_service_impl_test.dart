import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:construculator/libraries/app_lifecycle/testing/fake_app_lifecycle_wrapper.dart';
import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/network_status_service_impl.dart';
import 'package:construculator/libraries/network_status/testing/fake_connectivity_sdk.dart';
import 'package:construculator/libraries/network_status/testing/fake_internet_reachability_sdk.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeConnectivitySdk sdk;
  late FakeInternetReachabilitySdk reachability;
  late FakeAppLifecycleWrapper lifecycle;
  late FakeClockImpl clock;

  setUp(() {
    clock = FakeClockImpl(DateTime.utc(2026, 12, 13, 9));
    sdk = FakeConnectivitySdk();
    reachability = FakeInternetReachabilitySdk();
    lifecycle = FakeAppLifecycleWrapper();
    addTearDown(sdk.dispose);
    addTearDown(reachability.dispose);
  });

  NetworkStatusServiceImpl startService() {
    // ignore: no_direct_instantiation
    final service = NetworkStatusServiceImpl(
      connectivitySdk: sdk,
      reachabilitySdk: reachability,
      appLifecycle: lifecycle,
      clock: clock,
    );
    addTearDown(service.dispose);
    return service;
  }

  Future<NetworkStatusServiceImpl> createService() async {
    final service = startService();
    await service.ready;
    return service;
  }

  Future<NetworkStatusServiceImpl> createOnlineService() async {
    final service = startService();
    await service.changes.first;
    return service;
  }

  Future<NetworkStatusServiceImpl> createUncheckedService() {
    reachability.holdChecks();
    return createService();
  }

  group('NetworkStatusServiceImpl', () {
    group('initial status', () {
      test('is unknown before the network is read', () {
        sdk.holdCheck();

        final service = startService();

        expect(service.current, NetworkStatus.unknown);
      });

      test('is unknown while the first check is running', () async {
        final service = await createUncheckedService();

        expect(service.current, NetworkStatus.unknown);
      });

      test('goes from unknown to online when the first check passes', () async {
        final service = await createUncheckedService();
        final next = service.changes.first;

        await reachability.releaseCheck(true);

        expect(await next, NetworkStatus.online);
        expect(service.current, NetworkStatus.online);
      });

      test('goes from unknown to offline when the first check finds no '
          'internet', () async {
        final service = await createUncheckedService();
        final next = service.changes.first;

        await reachability.releaseCheck(false);

        expect(await next, NetworkStatus.offline);
        expect(service.current, NetworkStatus.offline);
      });

      test('stays unknown when the first check fails, until the next check '
          'answers', () async {
        final service = await createUncheckedService();

        await reachability.failCheck();
        final afterFailure = service.current;
        final next = service.changes.first;
        reachability.tick();
        await reachability.releaseCheck(true);

        expect(afterFailure, NetworkStatus.unknown);
        expect(await next, NetworkStatus.online);
      });

      test('stays unknown in the background until the app is on screen and a '
          'check answers', () async {
        lifecycle.setInForeground(false);
        final service = await createService();
        sdk.emit([ConnectivityResult.mobile]);
        final inBackground = service.current;
        final next = service.changes.first;

        lifecycle.setInForeground(true);

        expect(inBackground, NetworkStatus.unknown);
        expect(await next, NetworkStatus.online);
      });

      test('stays online while a later check is running', () async {
        final service = await createOnlineService();
        reachability.holdChecks();

        sdk.emit([ConnectivityResult.mobile]);

        expect(service.current, NetworkStatus.online);
      });

      test('is offline when the phone starts with no network', () async {
        sdk.emit([ConnectivityResult.none]);

        final service = await createService();

        expect(service.current, NetworkStatus.offline);
      });

      test('is offline when the system reports no networks at all', () async {
        sdk.emit([]);

        final service = await createService();

        expect(service.current, NetworkStatus.offline);
      });

      test('checks the internet anyway when the first reading fails', () async {
        sdk.shouldThrowOnCheck = true;

        final service = await createOnlineService();

        expect(service.current, NetworkStatus.online);
        expect(reachability.checkCount, 1);
        expect(reachability.isPolling, isTrue);
      });

      test(
        'does not start checking after a failed first reading if a change was heard',
        () async {
          sdk.holdCheck();
          sdk.shouldThrowOnCheck = true;
          final service = startService();
          sdk.emit([ConnectivityResult.none]);
          sdk.shouldThrowOnCheck = false;

          await service.ready;

          expect(service.current, NetworkStatus.offline);
          expect(reachability.isPolling, isFalse);
        },
      );

      test('a first reading that fails after dispose starts nothing', () async {
        sdk.holdCheck();
        final service = startService();
        await service.dispose();

        await sdk.failHeldCheck();
        await service.ready;

        expect(reachability.isPolling, isFalse);
        expect(reachability.checkCount, 0);
      });

      test(
        'keeps a change heard while the first reading was pending',
        () async {
          sdk.holdCheck();
          final service = startService();

          sdk.emit([ConnectivityResult.none]);
          sdk.releaseCheck([ConnectivityResult.wifi]);
          await service.ready;

          expect(service.current, NetworkStatus.offline);
          expect(reachability.checkCount, 0);
        },
      );
    });

    group('mapping system values', () {
      for (final online in [
        [ConnectivityResult.wifi],
        [ConnectivityResult.mobile],
        [ConnectivityResult.ethernet],
        [ConnectivityResult.vpn],
        [ConnectivityResult.bluetooth],
        [ConnectivityResult.other],
        [ConnectivityResult.satellite],
        [ConnectivityResult.wifi, ConnectivityResult.mobile],
        [ConnectivityResult.none, ConnectivityResult.wifi],
      ]) {
        test(
          '$online is checked and reads as online when the check passes',
          () async {
            sdk.emit([ConnectivityResult.none]);
            final service = await createService();
            reachability.holdChecks();
            final next = service.changes.first;

            sdk.emit(online);
            await reachability.releaseCheck(true);

            expect(await next, NetworkStatus.online);
          },
        );
      }

      test('none reads as offline', () async {
        final service = await createService();

        sdk.emit([ConnectivityResult.none]);

        expect(service.current, NetworkStatus.offline);
      });

      test('a list of only none values reads as offline', () async {
        final service = await createService();

        sdk.emit([ConnectivityResult.none, ConnectivityResult.none]);

        expect(service.current, NetworkStatus.offline);
      });
    });

    group('changes', () {
      test('emits each time the status flips', () async {
        final service = await createOnlineService();

        final emissions = expectLater(
          service.changes,
          emitsInOrder([NetworkStatus.offline, NetworkStatus.online]),
        );
        sdk.emit([ConnectivityResult.none]);
        sdk.emit([ConnectivityResult.mobile]);

        await emissions;
      });

      test('does not emit when the system reports the same status', () async {
        final service = await createOnlineService();
        final emitted = service.changes.toList();

        sdk.emit([ConnectivityResult.mobile]);
        sdk.emit([ConnectivityResult.wifi, ConnectivityResult.mobile]);
        sdk.emit([ConnectivityResult.none]);
        sdk.emit([ConnectivityResult.none]);
        await service.dispose();

        expect(await emitted, [NetworkStatus.offline]);
      });

      test('does not emit when a check finds the phone still online', () async {
        final service = await createOnlineService();
        final emitted = service.changes.toList();

        sdk.emit([ConnectivityResult.wifi]);
        await service.dispose();

        expect(await emitted, isEmpty);
      });
    });

    group('online since', () {
      test(
        'is null until the first check passes, then the time it passed',
        () async {
          final service = await createUncheckedService();
          final beforeCheck = service.onlineSince;
          clock.advance(const Duration(seconds: 2));

          await reachability.releaseCheck(true);

          expect(beforeCheck, isNull);
          expect(service.onlineSince, DateTime.utc(2026, 12, 13, 9, 0, 2));
        },
      );

      test('is cleared when the phone goes offline', () async {
        final service = await createOnlineService();

        clock.advance(const Duration(hours: 1));
        sdk.emit([ConnectivityResult.none]);

        expect(service.onlineSince, isNull);
      });

      test('is the time the check passes when the signal returns', () async {
        sdk.emit([ConnectivityResult.none]);
        final service = await createService();
        reachability.holdChecks();
        clock.advance(const Duration(hours: 30));
        sdk.emit([ConnectivityResult.wifi]);
        clock.advance(const Duration(seconds: 2));
        final checkPassedAt = clock.now();

        final next = service.changes.first;
        await reachability.releaseCheck(true);
        await next;

        expect(service.onlineSince, checkPassedAt);
      });

      test('keeps its time while the phone stays online', () async {
        final service = await createOnlineService();

        clock.advance(const Duration(hours: 5));
        sdk.emit([ConnectivityResult.mobile]);
        reachability.tick();

        expect(service.onlineSince, DateTime.utc(2026, 12, 13, 9));
      });

      test('stays cleared when a network appears that cannot reach the '
          'internet', () async {
        sdk.emit([ConnectivityResult.none]);
        final service = await createService();
        reachability.holdChecks();

        sdk.emit([ConnectivityResult.wifi]);
        await reachability.releaseCheck(false);

        expect(service.onlineSince, isNull);
      });

      test('starts again at the new time when the app restarts', () async {
        await createOnlineService();
        clock.advance(const Duration(hours: 30));
        final restartedAt = clock.now();

        final restarted = await createOnlineService();

        expect(restarted.onlineSince, restartedAt);
      });
    });

    group('checking that the internet works', () {
      test(
        'a network that appears stays offline until the check passes',
        () async {
          sdk.emit([ConnectivityResult.none]);
          final service = await createService();
          reachability.holdChecks();

          sdk.emit([ConnectivityResult.wifi]);
          expect(service.current, NetworkStatus.offline);

          final next = service.changes.first;
          await reachability.releaseCheck(true);

          expect(await next, NetworkStatus.online);
        },
      );

      test('a network that cannot reach the internet stays offline', () async {
        sdk.emit([ConnectivityResult.none]);
        final service = await createService();
        reachability.holdChecks();
        final emitted = service.changes.toList();

        sdk.emit([ConnectivityResult.wifi]);
        await reachability.releaseCheck(false);
        await service.dispose();

        expect(await emitted, isEmpty);
        expect(service.current, NetworkStatus.offline);
      });

      test(
        'a network that is already online goes offline when the check fails',
        () async {
          final service = await createOnlineService();
          reachability.holdChecks();
          final next = service.changes.first;
          reachability.tick();

          await reachability.releaseCheck(false);

          expect(await next, NetworkStatus.offline);
        },
      );

      test('switching between networks checks again', () async {
        final service = await createService();
        final checksBefore = reachability.checkCount;

        sdk.emit([ConnectivityResult.mobile]);

        expect(reachability.checkCount, checksBefore + 1);
        await service.dispose();
      });

      test('losing the network ends a check still waiting', () async {
        sdk.emit([ConnectivityResult.none]);
        final service = await createService();
        reachability.holdChecks();
        sdk.emit([ConnectivityResult.wifi]);

        sdk.emit([ConnectivityResult.none]);
        await reachability.releaseCheck(true);

        expect(service.current, NetworkStatus.offline);
      });

      test(
        'an older check that finishes late does not overrule a newer one',
        () async {
          sdk.emit([ConnectivityResult.none]);
          final service = await createService();
          reachability.holdChecks();
          sdk.emit([ConnectivityResult.wifi]);
          sdk.emit([ConnectivityResult.mobile]);
          final next = service.changes.first;

          await reachability.releaseNewestCheck(true);
          expect(await next, NetworkStatus.online);
          await reachability.releaseCheck(false);

          expect(service.current, NetworkStatus.online);
        },
      );

      test('a failed check leaves the status as it was', () async {
        final service = await createOnlineService();
        reachability.holdChecks();
        reachability.tick();

        await reachability.failCheck();

        expect(service.current, NetworkStatus.online);
      });
    });

    group('checking on a timer', () {
      test(
        'starts when a network is attached and the app is on screen',
        () async {
          await createService();

          expect(reachability.isPolling, isTrue);
        },
      );

      test('keeps one timer when the network switches', () async {
        await createService();
        sdk.emit([ConnectivityResult.mobile]);
        sdk.emit([ConnectivityResult.wifi]);
        final checksBefore = reachability.checkCount;

        reachability.tick();

        expect(reachability.checkCount, checksBefore + 1);
      });

      test('checks again on each tick and reports the answer', () async {
        final service = await createOnlineService();
        reachability.holdChecks();

        final goesOffline = service.changes.first;
        reachability.tick();
        await reachability.releaseCheck(false);
        expect(await goesOffline, NetworkStatus.offline);

        final comesBack = service.changes.first;
        reachability.tick();
        await reachability.releaseCheck(true);
        expect(await comesBack, NetworkStatus.online);
      });

      test(
        'recovers after a check at a network change found no internet',
        () async {
          final service = await createOnlineService();
          reachability.holdChecks();
          final goesOffline = service.changes.first;
          sdk.emit([ConnectivityResult.mobile]);
          await reachability.releaseCheck(false);
          expect(await goesOffline, NetworkStatus.offline);

          final comesBack = service.changes.first;
          reachability.tick();
          await reachability.releaseCheck(true);

          expect(await comesBack, NetworkStatus.online);
        },
      );

      test(
        'ignores a tick check that finishes after the network was lost',
        () async {
          final service = await createOnlineService();
          reachability.holdChecks();
          reachability.tick();

          sdk.emit([ConnectivityResult.none]);
          await reachability.releaseCheck(true);

          expect(service.current, NetworkStatus.offline);
        },
      );

      test(
        'ignores a check that finishes after the app went to the background',
        () async {
          final service = await createOnlineService();
          reachability.holdChecks();
          reachability.tick();

          lifecycle.setInForeground(false);
          await reachability.releaseCheck(false);

          expect(service.current, NetworkStatus.online);
        },
      );

      test('does not start when there is no network', () async {
        sdk.emit([ConnectivityResult.none]);

        await createService();

        expect(reachability.isPolling, isFalse);
      });

      test('stops when the network is lost', () async {
        await createService();

        sdk.emit([ConnectivityResult.none]);

        expect(reachability.isPolling, isFalse);
      });

      test('does not start when the app begins in the background', () async {
        lifecycle.setInForeground(false);

        await createService();

        expect(reachability.isPolling, isFalse);
      });

      test('stops in the background', () async {
        await createService();

        lifecycle.setInForeground(false);

        expect(reachability.isPolling, isFalse);
      });

      test('starts again with a check when the app comes back', () async {
        await createService();
        lifecycle.setInForeground(false);
        final checksBefore = reachability.checkCount;

        lifecycle.setInForeground(true);

        expect(reachability.isPolling, isTrue);
        expect(reachability.checkCount, checksBefore + 1);
      });

      test('does not check when the app comes back with no network', () async {
        await createService();
        lifecycle.setInForeground(false);
        sdk.emit([ConnectivityResult.none]);
        final checksBefore = reachability.checkCount;

        lifecycle.setInForeground(true);

        expect(reachability.isPolling, isFalse);
        expect(reachability.checkCount, checksBefore);
      });

      test(
        'waits for the app to come back before checking a new network',
        () async {
          sdk.emit([ConnectivityResult.none]);
          await createService();
          lifecycle.setInForeground(false);
          final checksBefore = reachability.checkCount;

          sdk.emit([ConnectivityResult.wifi]);

          expect(reachability.isPolling, isFalse);
          expect(reachability.checkCount, checksBefore);
        },
      );
    });

    group('dispose', () {
      test('stops listening to the operating system', () async {
        final service = await createService();
        expect(sdk.hasListener, isTrue);

        await service.dispose();

        expect(sdk.hasListener, isFalse);
      });

      test('stops listening to the app lifecycle', () async {
        final service = await createService();
        expect(lifecycle.hasListener, isTrue);

        await service.dispose();

        expect(lifecycle.hasListener, isFalse);
      });

      test('stops the timer', () async {
        final service = await createService();

        await service.dispose();

        expect(reachability.isPolling, isFalse);
      });

      test('a first reading that finishes after dispose is ignored', () async {
        sdk.holdCheck();
        final service = startService();
        await service.dispose();

        await sdk.releaseCheck([ConnectivityResult.wifi]);

        expect(reachability.isPolling, isFalse);
        expect(reachability.checkCount, 0);
      });

      test(
        'a no-network first reading after dispose changes nothing',
        () async {
          sdk.holdCheck();
          final service = startService();
          await service.dispose();

          await sdk.releaseCheck([ConnectivityResult.none]);

          expect(service.current, NetworkStatus.unknown);
        },
      );

      test('a check that finishes after dispose changes nothing', () async {
        final service = await createOnlineService();
        reachability.holdChecks();
        reachability.tick();
        await service.dispose();

        await reachability.releaseCheck(false);

        expect(service.current, NetworkStatus.online);
      });

      test('stops reacting to the app lifecycle', () async {
        final service = await createService();
        await service.dispose();
        final checksBefore = reachability.checkCount;

        lifecycle.setInForeground(false);
        lifecycle.setInForeground(true);

        expect(reachability.checkCount, checksBefore);
      });

      test('closes changes', () async {
        final service = await createService();

        final done = expectLater(service.changes, emitsDone);
        await service.dispose();

        await done;
      });
    });
  });
}
