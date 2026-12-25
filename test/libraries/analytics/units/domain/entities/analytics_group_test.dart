import 'package:construculator/libraries/analytics/domain/entities/analytics_group.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AnalyticsGroup', () {
    AnalyticsGroup build({
      String groupType = 'project',
      String groupKey = 'proj-1',
      Map<String, dynamic>? properties,
    }) => AnalyticsGroup(
      groupType: groupType,
      groupKey: groupKey,
      properties: properties,
    );

    test('is equal when type, key and properties match', () {
      expect(
        build(properties: {'name': 'a'}),
        build(properties: {'name': 'a'}),
      );
    });

    test('differs when only the type differs', () {
      expect(build(), isNot(build(groupType: 'company')));
    });

    test('differs when only the key differs', () {
      expect(build(), isNot(build(groupKey: 'proj-2')));
    });

    test('differs when only the properties differ', () {
      expect(
        build(properties: {'name': 'a'}),
        isNot(build(properties: {'name': 'b'})),
      );
    });

    test('has no properties unless given', () {
      expect(build().properties, isNull);
    });

    test('does not allow its properties to be changed', () {
      final analyticsGroup = build(properties: {'name': 'a'});

      expect(
        () => analyticsGroup.properties!['name'] = 'b',
        throwsUnsupportedError,
      );
    });
  });
}
