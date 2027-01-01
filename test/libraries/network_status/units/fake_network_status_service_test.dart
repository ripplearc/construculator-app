import 'package:construculator/libraries/network_status/interfaces/network_status.dart';
import 'package:construculator/libraries/network_status/testing/fake_network_status_service.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late FakeNetworkStatusService fake;

  setUp(() {
    fake = FakeNetworkStatusService();
    addTearDown(fake.dispose);
  });

  group('FakeNetworkStatusService', () {
    test('starts online', () {
      expect(fake.current, NetworkStatus.online);
    });

    test('emits to listeners when the status is set', () async {
      final emissions = expectLater(
        fake.changes,
        emitsInOrder([NetworkStatus.offline, NetworkStatus.online]),
      );

      fake.setStatus(NetworkStatus.offline);
      fake.setStatus(NetworkStatus.online);

      await emissions;
    });

    test('updates current when the status is set', () {
      fake.setStatus(NetworkStatus.offline);

      expect(fake.current, NetworkStatus.offline);
    });

    test('does not emit when the status is set to its current value', () async {
      final emissions = expectLater(fake.changes, emits(NetworkStatus.offline));

      fake.setStatus(NetworkStatus.online);
      fake.setStatus(NetworkStatus.offline);

      await emissions;
    });

    test('delivers a change before setStatus returns', () {
      NetworkStatus? seen;
      final subscription = fake.changes.listen((status) => seen = status);
      addTearDown(subscription.cancel);

      fake.setStatus(NetworkStatus.offline);

      expect(seen, NetworkStatus.offline);
    });

    test('reset returns to online', () {
      fake.setStatus(NetworkStatus.offline);

      fake.reset();

      expect(fake.current, NetworkStatus.online);
    });

    test('reset tells listeners', () async {
      fake.setStatus(NetworkStatus.offline);
      final emissions = expectLater(fake.changes, emits(NetworkStatus.online));

      fake.reset();

      await emissions;
    });

    test('is online since long ago when made with no clock', () {
      expect(fake.onlineSince, FakeNetworkStatusService.longAgo);
    });

    test('is online since the clock time it was made at', () {
      final clock = FakeClockImpl(DateTime.utc(2026, 12, 13));
      final timed = FakeNetworkStatusService(clock: clock);
      addTearDown(timed.dispose);

      expect(timed.onlineSince, DateTime.utc(2026, 12, 13));
    });

    test('clears online since when offline, and sets it to the clock time '
        'when online again', () {
      final clock = FakeClockImpl(DateTime.utc(2026, 12, 13));
      final timed = FakeNetworkStatusService(clock: clock);
      addTearDown(timed.dispose);

      timed.setStatus(NetworkStatus.offline);
      final offline = timed.onlineSince;
      clock.advance(const Duration(hours: 3));
      timed.setStatus(NetworkStatus.online);

      expect(offline, isNull);
      expect(timed.onlineSince, DateTime.utc(2026, 12, 13, 3));
    });

    test('can be unknown, with no online since', () {
      fake.setStatus(NetworkStatus.unknown);

      expect(fake.current, NetworkStatus.unknown);
      expect(fake.onlineSince, isNull);
    });

    test('dispose closes changes', () async {
      final done = expectLater(fake.changes, emitsDone);

      fake.dispose();

      await done;
    });
  });
}
