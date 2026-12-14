import 'package:construculator/libraries/estimation/domain/entities/estimate_charge_entity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EstimateCharge', () {
    const charge = EstimateCharge(costCents: 365862, markupCents: 55096);

    test('adds the markup to the cost for the total', () {
      expect(charge.totalCents, 420958);
    });

    test('reads the cost, markup and total in dollars', () {
      expect(charge.cost, 3658.62);
      expect(charge.markup, 550.96);
      expect(charge.total, 4209.58);
    });

    test('has a markup when it adds a cent', () {
      expect(
        const EstimateCharge(costCents: 100, markupCents: 1).hasMarkup,
        isTrue,
      );
    });

    test(
      'has a markup when it takes a cent off, so the Total is explained',
      () {
        expect(
          const EstimateCharge(costCents: 100, markupCents: -1).hasMarkup,
          isTrue,
        );
      },
    );

    test('has no markup when it adds nothing', () {
      expect(
        const EstimateCharge(costCents: 100, markupCents: 0).hasMarkup,
        isFalse,
      );
    });

    test('equals a charge with the same cost and markup', () {
      expect(
        const EstimateCharge(costCents: 365862, markupCents: 55096),
        charge,
      );
    });

    test('differs from a charge with another markup', () {
      expect(
        const EstimateCharge(costCents: 365862, markupCents: 55097),
        isNot(charge),
      );
    });

    group('fromCost', () {
      test('turns the cost in dollars into cents', () {
        final result = EstimateCharge.fromCost(cost: 3658.62, markupCents: 5);

        expect(result.costCents, 365862);
        expect(result.markupCents, 5);
      });

      test('rounds a stray fraction of a cent to the nearest cent', () {
        expect(
          EstimateCharge.fromCost(cost: 10.005, markupCents: 0).costCents,
          1001,
        );
        expect(
          EstimateCharge.fromCost(cost: 10.004, markupCents: 0).costCents,
          1000,
        );
      });
    });
  });
}
