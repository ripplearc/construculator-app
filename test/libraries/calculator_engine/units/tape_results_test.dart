import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = CalculatorPreferences(system: MeasurementSystem.metric);

  test('a result keeps its size, source, rate and material under a new '
      'System of units', () {
    final size = PieceSize(
      width: const Length(48 * Length.ticksPerInch, unit: Unit.inch),
      height: const Length(96 * Length.ticksPerInch, unit: Unit.inch),
    );
    final results = [
      ResultChip(
        key: Trade.drywall.resultKey,
        value: const Scalar(5.63),
        size: size,
      ),
      ResultChip(
        key: Trade.masonry.coveredAreaKey,
        value: const Area(180 * 144),
        namedFrom: DeterministicRules.areaKey,
      ),
      const ResultChip(
        key: MaterialCost.key,
        value: Money(2214),
        rate: CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
      ),
      const ResultChip(
        key: MaterialWeight.key,
        value: Weight(810000, unit: Unit.metricTon),
        density: NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
      ),
    ];

    for (final result in results) {
      expect(
        Tape(chips: [result]).withPreferences(metric).chips.last,
        result,
        reason: result.key,
      );
    }
  });
}
