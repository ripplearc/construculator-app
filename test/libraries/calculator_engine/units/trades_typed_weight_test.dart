import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();
  const formatter = QuantityFormatter();
  const concrete = NamedDensity(name: 'concrete', poundsPerCubicYard: 4050);
  const gravel = NamedDensity(name: 'gravel', poundsPerCubicYard: 3000);

  MaterialWeight weighed(
    Volume volume,
    NamedDensity density, {
    bool isTyped = true,
  }) => trades
      .weightsFor(
        volume,
        [density],
        system: MeasurementSystem.imperial,
        isTyped: isTyped,
      )
      .single;

  test('a typed volume is weighed as it was typed: 2.004yd³ of concrete '
      'is 8,116.2lbs, 4.06 ton, where the same volume as an answer shows '
      'and weighs 2yd³, 4.05 ton (row 624)', () {
    const volume = Volume(2.004 * 27, unit: Unit.yard);
    final weight = weighed(volume, concrete);
    expect(formatter.format(weight.weight), '4.06 ton');
    expect(weight.weight.hundredthsOfPound, 811620);
    final asAnswer = weighed(volume, concrete, isTyped: false);
    expect(formatter.format(asAnswer.weight), '4.05 ton');
    expect(weight, isNot(asAnswer));

    final recounted = weight.recount(gravel)!;
    expect(recounted.weight.hundredthsOfPound, 601200);
    expect(recounted.isTyped, isTrue);
  });

  test('a typed 2.01yd³ of gravel lands on the same half-way value as the '
      'answer, 3.02 ton, and a typed 0.0000000001yd³ still weighs more '
      'than 0', () {
    Weight typed(double cubicYards) =>
        weighed(Volume(cubicYards * 27, unit: Unit.yard), gravel).weight;

    expect(typed(2.01).hundredthsOfPound, 603000);
    expect(formatter.format(typed(2.01)), '3.02 ton');
    expect(typed(1e-10).hundredthsOfPound, closeTo(3e-5, 1e-12));
  });
}
