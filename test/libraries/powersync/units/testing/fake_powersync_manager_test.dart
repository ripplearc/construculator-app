import 'package:construculator/libraries/powersync/testing/fake_powersync_manager.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakePowerSyncManager', () {
    test('connectKeepingData counts apart and connects like connect', () async {
      final fake = FakePowerSyncManager();

      await fake.connectKeepingData();

      expect(fake.connectKeepingDataCallCount, 1);
      expect(fake.connectCallCount, 1);
    });

    test(
      'connectKeepingData fails while shouldThrowOnConnect is set',
      () async {
        final fake = FakePowerSyncManager()..shouldThrowOnConnect = true;

        await expectLater(fake.connectKeepingData(), throwsStateError);

        expect(fake.connectKeepingDataCallCount, 1);
      },
    );

    test('calls onConnect when connect starts, before it fails', () async {
      final fake = FakePowerSyncManager()..shouldThrowOnConnect = true;
      var calls = 0;
      fake.onConnect = () => calls++;

      await expectLater(fake.connect(), throwsStateError);

      expect(calls, 1);
      expect(fake.connectCallCount, 1);
    });
  });
}
