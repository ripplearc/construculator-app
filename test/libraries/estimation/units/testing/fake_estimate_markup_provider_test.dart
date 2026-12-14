import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/testing/fake_estimate_markup_provider.dart';
import 'package:flutter_test/flutter_test.dart';

final _fifteenPercent = MarkupConfiguration(
  overallType: MarkupType.overall,
  overallValue: MarkupValue(type: MarkupValueType.percentage, value: 15),
);

void main() {
  group('FakeEstimateMarkupProvider', () {
    late FakeEstimateMarkupProvider provider;

    setUp(() => provider = FakeEstimateMarkupProvider());

    test('reports no markup until a test sets one', () async {
      final result = await provider.getMarkupCents(
        estimateId: 'estimate-1',
        configuration: _fifteenPercent,
      );

      expect(result.getRightOrNull(), 0);
    });

    test(
      'reports the markup a test sets for the estimate and markup',
      () async {
        provider.markupCentsFor = (id, configuration) =>
            id == 'estimate-1' ? configuration.overallValue.value.round() : -1;

        final result = await provider.getMarkupCents(
          estimateId: 'estimate-1',
          configuration: _fifteenPercent,
        );

        expect(result.getRightOrNull(), 15);
      },
    );

    test('returns the failure a test sets instead of a markup', () async {
      const failure = EstimationFailure(
        errorType: EstimationErrorType.unexpectedError,
      );
      provider.failure = failure;

      final result = await provider.getMarkupCents(
        estimateId: 'estimate-1',
        configuration: _fifteenPercent,
      );

      expect(result.getLeftOrNull(), failure);
    });
  });
}
