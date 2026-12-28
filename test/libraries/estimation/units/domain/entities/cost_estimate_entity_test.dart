import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CostEstimate detail level and show markup', () {
    test(
      'a new estimate has no saved level and the markup inside the prices',
      () {
        final estimate = CostEstimate.defaultEstimate();

        expect(estimate.detailLevel, isNull);
        expect(estimate.showMarkup, isFalse);
      },
    );

    test('copyWith replaces the level and the switch', () {
      final estimate = CostEstimate.defaultEstimate().copyWith(
        detailLevel: EstimateDetailLevel.quantities,
        showMarkup: true,
      );

      expect(estimate.detailLevel, EstimateDetailLevel.quantities);
      expect(estimate.showMarkup, isTrue);
    });

    test('copyWith keeps the level and the switch when not given', () {
      final estimate = CostEstimate.defaultEstimate(
        detailLevel: EstimateDetailLevel.detailed,
        showMarkup: true,
      ).copyWith(estimateName: 'Renamed');

      expect(estimate.detailLevel, EstimateDetailLevel.detailed);
      expect(estimate.showMarkup, isTrue);
    });

    test('estimates that differ only in level or switch are not equal', () {
      final base = CostEstimate.defaultEstimate(createdAt: DateTime(2026));

      expect(
        base.copyWith(detailLevel: EstimateDetailLevel.summary),
        isNot(base),
      );
      expect(base.copyWith(showMarkup: true), isNot(base));
    });
  });

  group('CostEstimate company name', () {
    test('copyWith replaces the name, and keeps it when not given', () {
      final named = CostEstimate.defaultEstimate().copyWith(
        companyName: 'Rivera Drywall',
      );

      expect(named.companyName, 'Rivera Drywall');
      expect(
        named.copyWith(estimateName: 'Renamed').companyName,
        'Rivera Drywall',
      );
    });

    test('estimates that differ only in the name are not equal', () {
      final base = CostEstimate.defaultEstimate(createdAt: DateTime(2026));

      expect(base.copyWith(companyName: 'Rivera Drywall'), isNot(base));
    });
  });
}
