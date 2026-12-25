import 'package:construculator/libraries/analytics/domain/entities/analytics_group.dart';
import 'package:construculator/libraries/analytics/testing/fake_analytics_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FakeAnalyticsRepository', () {
    const project = AnalyticsGroup(groupType: 'project', groupKey: 'proj-1');

    late FakeAnalyticsRepository repository;

    setUp(() {
      repository = FakeAnalyticsRepository();
    });

    group('setGroups', () {
      test('records the list as it was when called', () async {
        final groups = [project];

        await repository.setGroups(groups);
        groups.clear();

        expect(repository.setGroupsCalls, [
          [project],
        ]);
        expect(repository.callSequence, ['setGroups']);
      });

      test('is forgotten by resetFake', () async {
        await repository.setGroups([project]);

        repository.resetFake();

        expect(repository.setGroupsCalls, isEmpty);
        expect(repository.callSequence, isEmpty);
      });
    });
  });
}
