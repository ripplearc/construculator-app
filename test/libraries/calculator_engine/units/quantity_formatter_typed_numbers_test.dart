import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The price and the waste the user typed, on their pills and in the editors
/// they open: every decimal shows, so the cost can be checked by hand.
void main() {
  const formatter = QuantityFormatter();

  group('QuantityFormatter, a typed price or waste', () {
    for (final (dollars, pill, field) in const [
      (0.00001, '\$0.00001/ft²', '0.00001'),
      (0.12345, '\$0.12345/ft²', '0.12345'),
      (12.3, '\$12.30/ft²', '12.3'),
      (150.0, '\$150.00/ft²', '150'),
      (1234.5678, '\$1,234.5678/ft²', '1234.5678'),
      (0.0, '\$0.00/ft²', '0'),
    ]) {
      test('a price of $dollars reads $pill and its editor opens on '
          '$field', () {
        expect(
          formatter.formatRate(
            CostRate(unit: RateUnit.squareFoot, dollars: dollars),
          ),
          pill,
        );
        expect(formatter.formatCostEntry(dollars), field);
      });
    }

    for (final (percent, pill, field) in const [
      (2.555, '2.555%', '2.555'),
      (99.999, '99.999%', '99.999'),
      (7.0, '7%', '7'),
    ]) {
      test('a waste of $percent reads $pill and its editor opens on '
          '$field', () {
        expect(formatter.formatWaste(percent), pill);
        expect(formatter.formatCostEntry(percent), field);
      });
    }
  });
}
