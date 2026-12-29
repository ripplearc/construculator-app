import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();
  const formatter = QuantityFormatter();
  const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
  const gravel = NamedDensity(name: 'gravel', poundsPerCubicYard: 3000);

  MaterialWeight weighed(Volume volume, NamedDensity density) => trades
      .weightsFor(volume, [density], system: MeasurementSystem.imperial)
      .single;

  test('a volume that shows 2yd³ is weighed as stored: 2.004yd³ of concrete '
      'is 8,116.2lbs, 4.06 ton, typed or as an answer (number display rules, '
      'part N11)', () {
    const volume = Volume(2.004 * 27, unit: Unit.yard);
    final weight = weighed(volume, concrete);
    expect(formatter.format(weight.weight), '4.06 ton');
    expect(weight.weight.hundredthsOfPound, closeTo(811620, 1e-6));

    final recounted = weight.recount(gravel)!;
    expect(recounted.weight.hundredthsOfPound, closeTo(601200, 1e-6));
  });

  test('2.01yd³ of gravel lands on the half-way value and reads 3.02 ton, '
      'and 0.0000000001yd³ still weighs more than 0', () {
    Weight typed(double cubicYards) =>
        weighed(Volume(cubicYards * 27, unit: Unit.yard), gravel).weight;

    expect(typed(2.01).hundredthsOfPound, closeTo(603000, 1e-6));
    expect(formatter.format(typed(2.01)), '3.02 ton');
    expect(typed(1e-10).hundredthsOfPound, closeTo(3e-5, 1e-12));
  });
}
