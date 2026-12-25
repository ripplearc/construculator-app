import 'package:construculator/libraries/analytics/testing/fake_posthog_wrapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakePosthogWrapper', () {
    late FakePosthogWrapper wrapper;

    setUp(() {
      wrapper = FakePosthogWrapper();
    });

    test('flush counts the call and records it in the sequence', () async {
      await wrapper.flush();

      expect(wrapper.flushCallCount, 1);
      expect(wrapper.flushAndResetSequence, ['flush']);
    });

    test('flush and reset are recorded in call order', () async {
      await wrapper.reset();
      await wrapper.flush();

      expect(wrapper.flushAndResetSequence, ['reset', 'flush']);
    });

    test('flushErrorToThrow fails flush but not reset', () async {
      wrapper.flushErrorToThrow = StateError('flush failed');

      await expectLater(wrapper.flush(), throwsStateError);
      await wrapper.reset();

      expect(wrapper.flushCallCount, 0);
      expect(wrapper.resetCallCount, 1);
    });

    test('errorToThrow also fails flush', () async {
      wrapper.errorToThrow = StateError('boom');

      await expectLater(wrapper.flush(), throwsStateError);
    });

    test('resetFake clears the flush error', () async {
      wrapper.flushErrorToThrow = StateError('flush failed');

      wrapper.resetFake();

      expect(wrapper.flushErrorToThrow, isNull);
      await wrapper.flush();
      expect(wrapper.flushCallCount, 1);
    });

    test('resetFake clears the flush count and sequence', () async {
      await wrapper.flush();
      await wrapper.reset();

      wrapper.resetFake();

      expect(wrapper.flushCallCount, 0);
      expect(wrapper.flushAndResetSequence, isEmpty);
    });

    test('group throws only for a group type that has an error', () async {
      wrapper.groupErrors['company'] = StateError('company');

      await expectLater(
        wrapper.group(groupType: 'company', groupKey: 'comp-1'),
        throwsStateError,
      );
      await wrapper.group(groupType: 'project', groupKey: 'proj-1');

      expect(wrapper.groupCalls, [
        const GroupCall(groupType: 'project', groupKey: 'proj-1'),
      ]);
    });

    test('resetFake clears the group errors', () async {
      wrapper.groupErrors['company'] = StateError('company');

      wrapper.resetFake();
      await wrapper.group(groupType: 'company', groupKey: 'comp-1');

      expect(wrapper.groupCalls, [
        const GroupCall(groupType: 'company', groupKey: 'comp-1'),
      ]);
    });
  });
}
