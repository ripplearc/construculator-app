import 'package:construculator/libraries/analytics/domain/entities/analytics_event.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeAnalyticsRepository', () {
    const event = AnalyticsEvent(name: 'screen_viewed');

    late FakeAnalyticsRepository fake;

    setUp(() => fake = FakeAnalyticsRepository());

    test('track records the event and succeeds', () async {
      final result = await fake.track(event);

      expect(result.isRight(), isTrue);
      expect(fake.trackedEvents, [event]);
    });

    test(
      'track still records the event but fails while trackFailure is set',
      () async {
        fake.trackFailure = NetworkFailure();

        final result = await fake.track(event);

        expect(result.getLeftOrNull(), NetworkFailure());
        expect(fake.trackedEvents, [event]);
      },
    );

    test('resetFake clears the recorded events and the failure', () async {
      fake.trackFailure = NetworkFailure();
      await fake.track(event);

      fake.resetFake();

      expect(fake.trackedEvents, isEmpty);
      expect((await fake.track(event)).isRight(), isTrue);
    });
  });
}
