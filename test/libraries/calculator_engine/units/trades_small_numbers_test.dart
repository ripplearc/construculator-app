import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const trades = Trades();
  const formatter = QuantityFormatter();

  group('CA-1639: counts and weights use the digits a small number shows', () {
    int postsEveryTwelveMillimetresOver(Rational inches) => trades
        .fenceFor(
          Length.exact(inches, unit: Unit.millimetre),
          onCentre: Length.exact(
            const Rational(60, 127),
            unit: Unit.millimetre,
          ),
          railsPerSection: 1,
        )!
        .posts;

    Weight concreteIn(Volume volume) => trades
        .weightsFor(volume, const [
          NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
        ], system: MeasurementSystem.imperial)
        .single
        .weight;

    test('480.004mm shows 480mm: 40 spacings of 12mm, and 41 posts', () {
      const inches = Rational(480004 * 5, 127000);
      expect(
        formatter.format(Length.exact(inches, unit: Unit.millimetre)),
        '480mm',
      );
      expect(postsEveryTwelveMillimetresOver(inches), 41);
    });

    test('480.08mm shows 480.08mm: a little over 40 spacings of 12mm, and '
        '42 posts', () {
      const inches = Rational(24004, 1270);
      expect(
        formatter.format(Length.exact(inches, unit: Unit.millimetre)),
        '480.08mm',
      );
      expect(postsEveryTwelveMillimetresOver(inches), 42);
    });

    test('the smallest volume that shows, 0.0001yd³, weighs as shown: '
        '0.0002 ton of concrete', () {
      const volume = Volume(0.0001 * 27, unit: Unit.yard);
      expect(formatter.format(volume), '0.0001yd³');
      expect(formatter.format(concreteIn(volume)), '0.0002 ton');
    });

    test('0.00449yd³ shows 0.0045yd³ and is weighed as 0.0045yd³', () {
      const volume = Volume(0.00449 * 27, unit: Unit.yard);
      expect(formatter.format(volume), '0.0045yd³');
      expect(
        concreteIn(volume).hundredthsOfPound,
        closeTo(0.0045 * 405000, 1e-6),
      );
    });
  });
}
