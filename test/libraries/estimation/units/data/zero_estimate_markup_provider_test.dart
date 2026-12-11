import 'package:construculator/libraries/estimation/data/zero_estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ZeroEstimateMarkupProvider', () {
    test('reports no markup, even for a saved percentage', () async {
      final result = await const ZeroEstimateMarkupProvider().getMarkupCents(
        estimateId: 'estimate-1',
        configuration: MarkupConfiguration(
          overallType: MarkupType.overall,
          overallValue: MarkupValue(
            type: MarkupValueType.percentage,
            value: 15,
          ),
        ),
      );

      expect(result.getRightOrNull(), 0);
    });
  });
}
