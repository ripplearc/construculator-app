import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const metric = CalculatorPreferences(system: MeasurementSystem.metric);
  const tooLarge = 'Too large';

  const units = {
    'in': Unit.inch,
    'ft': Unit.foot,
    'yd': Unit.yard,
    'mm': Unit.millimetre,
    'cm': Unit.centimetre,
    'm': Unit.metre,
    'lbs': Unit.pound,
    'kg': Unit.kilogram,
    'ton': Unit.ton,
    'mton': Unit.metricTon,
  };
  final operators = {
    for (final operator in Operator.values) operator.symbol: operator,
  };

  Tape changed(TapeOutcome? outcome) => switch (outcome) {
    TapeChanged(:final tape) => tape,
    _ => throw StateError('expected the tape to change, got $outcome'),
  };

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.length > 1 && double.tryParse(key) != null) {
        current = press(current, key.split('').join(' '));
        continue;
      }
      current = changed(switch (key) {
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        '⌫' => current.backspace(),
        _ when units.containsKey(key) => current.pressUnit(
          units[key] ?? (throw StateError(key)),
        ),
        _ when operators.containsKey(key) => current.pressOperator(
          operators[key] ?? (throw StateError(key)),
        ),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String textOf(Tape tape, TapeChip? chip) => switch (chip) {
    ResultChip(:final value) => tape.formatter.format(value),
    ErrorChip(error: CalculationError.outOfRange) => tooLarge,
    _ => throw StateError('no answer: $chip'),
  };

  String landed(Tape tape) => textOf(tape, tape.chips.lastOrNull);

  group('a result just below, at and just above 19,999,999.99 (Section 5.3; '
      'CA-1571)', () {
    for (final (measure, below, at, above) in const [
      (
        'yd',
        ('19999999.98 yd × 1 =', '19,999,999.98yd'),
        ('19999999.98 yd + . 0 1 yd =', '19,999,999.99yd'),
        ('19999999.99 yd + . 0 1 yd =', tooLarge),
      ),
      (
        'm',
        ('19999999.98 m × 1 =', '19,999,999.98m'),
        ('19999999.98 m + . 0 1 m =', '19,999,999.99m'),
        ('19999999.99 m + . 0 1 m =', tooLarge),
      ),
      (
        'mm',
        ('19999998 mm × 1 =', '19,999,998mm'),
        ('19999998 mm + 1 mm =', '19,999,999mm'),
        ('19999999 mm + 1 mm =', '20,000m'),
      ),
      (
        'cm',
        ('19999999.98 cm × 1 =', '19,999,999.98cm'),
        ('19999999.98 cm + . 0 1 cm =', '19,999,999.99cm'),
        ('19999999.99 cm + . 0 1 cm =', '200,000m'),
      ),
      (
        'ft²',
        ('19999999.98 × 1 ft ft =', '19,999,999.98ft²'),
        ('19999999.99 × 1 ft ft =', '19,999,999.99ft²'),
        ('19999999 ft ft + 1 ft ft =', '459.1368acre'),
      ),
      (
        'm²',
        ('19999999.98 m m × 1 =', '19,999,999.98m²'),
        ('19999999.98 m m + . 0 1 m m =', '19,999,999.99m²'),
        ('19999999.99 m m + . 0 1 m m =', tooLarge),
      ),
      (
        'yd³',
        ('19999999.98 yd yd yd × 1 =', '19,999,999.98yd³'),
        ('19999999.98 yd yd yd + . 0 1 yd yd yd =', '19,999,999.99yd³'),
        ('19999999.99 yd yd yd + . 0 1 yd yd yd =', tooLarge),
      ),
      (
        'mm³',
        ('19999998 mm mm mm × 1 =', '19,999,998mm³'),
        ('19999998 mm mm mm + 1 mm mm mm =', '19,999,999mm³'),
        ('19999999 mm mm mm + 1 mm mm mm =', '0.02m³'),
      ),
      (
        'cm³',
        ('19999999.98 cm cm cm × 1 =', '19,999,999.98cm³'),
        ('19999999.98 cm cm cm + . 0 1 cm cm cm =', '19,999,999.99cm³'),
        ('19999999.99 cm cm cm + . 0 1 cm cm cm =', '20m³'),
      ),
      (
        'lbs',
        ('19999999.98 lbs × 1 =', '19,999,999.98lbs'),
        ('19999999.98 lbs + . 0 1 lbs =', '19,999,999.99lbs'),
        ('19999999.99 lbs + . 0 1 lbs =', '10,000 ton'),
      ),
      (
        'kg',
        ('19999999.98 kg × 1 =', '19,999,999.98kg'),
        ('19999999.98 kg + . 0 1 kg =', '19,999,999.99kg'),
        ('19999999.99 kg + . 0 1 kg =', '20,000 m tons'),
      ),
      (
        'ton',
        ('19999999.98 ton × 1 =', '19,999,999.98 ton'),
        ('19999999.98 ton + . 0 1 ton =', '19,999,999.99 ton'),
        ('19999999.99 ton + . 0 1 ton =', tooLarge),
      ),
      (
        'a plain number',
        ('19999999.98 × 1 =', '19,999,999.98'),
        ('19999999.98 + . 0 1 =', '19,999,999.99'),
        ('19999999.99 + . 0 1 =', tooLarge),
      ),
    ]) {
      test('in $measure', () {
        for (final (keys, text) in [below, at, above]) {
          expect(landed(press(const Tape(), keys)), text, reason: keys);
        }
      });
    }

    test('a length in feet and inches, whose last step is 1/16in', () {
      for (final (keys, text) in const [
        ('19999999 ft × 1 =', '19999999ft 0in'),
        ('19999999 ft + 1 1 in =', '19999999ft 11in'),
        ('19999999 ft + 1 2 in =', '6,666,666.67yd'),
      ]) {
        expect(landed(press(const Tape(), keys)), text, reason: keys);
      }
    });
  });

  group('a result below zero moves as the same one above zero does '
      '(CA-1571)', () {
    for (final (keys, text) in const [
      ('1 ft − 19999999 ft − 2 ft =', '-6,666,666.67yd'),
      ('1 ft − 7001 ft × 7000 ft =', '-1,124.8852acre'),
      ('1 ft ft − 7000 ft ft × 7000 =', '-1,124.7245acre'),
      ('1 ft ft ft − 10000001 ft ft ft × 3 =', '-1,111,111.11yd³'),
      ('1 mm mm mm − 10000001 mm mm mm × 2 =', '-0.02m³'),
      ('1 lbs − 10000001 lbs × 2 =', '-10,000 ton'),
      ('1 yd − 10000001 yd × 2 =', tooLarge),
      ('1 m m m − 10000001 m m m × 2 =', tooLarge),
    ]) {
      test('$keys reads $text', () {
        expect(landed(press(const Tape(), keys)), text);
      });
    }

    test('a smaller area below zero offered in acres keeps four decimals', () {
      final small = press(const Tape(), '1 ft ft − 16001 ft ft =');
      final value = (small.chips.last as ResultChip).value as Area;
      expect(formatter.format(value.spelledIn(Unit.acre)), '-0.3673acre');
    });
  });

  test('a unit chosen by a unit tap holds after an edit until the answer is '
      'over the limit there, and is used again once it is not', () {
    final inches = press(const Tape(), '1000 ft × 1 = in');
    expect(landed(inches), '12,000in');
    final feet = press(inches, 'tap:1 ⌫ 5000 =');
    expect(landed(feet), '5000000ft 0in');
    final yards = press(feet, 'tap:1 ⌫ ⌫ ⌫ ⌫ 50000 =');
    expect(landed(yards), '16,666,666.67yd');
    expect(landed(press(yards, 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫ 2 =')), '24,000in');
  });

  test('a unit tap picked in the other system gives way to the unit the chain '
      'answered in when no unit of its own system shows the answer', () {
    final feet = press(const Tape(), '10 m × 1 = ft');
    final large = press(feet, 'tap:0 ⌫ ⌫ ⌫ 19999999 m =');
    expect(landed(large), '19,999,999m');
  });

  group('a new System of units (rule 4.14; CA-1571)', () {
    test('the moved answer of a sum that mixes systems follows it there and '
        'back', () {
      final yards = press(const Tape(), '19999999 ft + 1 m =');
      expect(landed(yards), '6,666,667.43yd');
      final metres = yards.withPreferences(metric);
      expect(landed(metres), '6,096,000.7m');
      expect(
        landed(metres.withPreferences(CalculatorPreferences.defaults)),
        '6,666,667.43yd',
      );
    });

    test('an area and a weight follow it too', () {
      for (final (keys, imperial, inMetric) in const [
        ('19999999 ft ft + 1 m m =', '459.137acre', '1,858,061.71m²'),
        ('19999999 lbs + 1 kg =', '10,000 ton', '9,071,847.95kg'),
      ]) {
        final mixed = press(const Tape(), keys);
        expect(landed(mixed), imperial, reason: keys);
        expect(landed(mixed.withPreferences(metric)), inMetric, reason: keys);
      }
    });

    test('the moved answer of a sum in one system, and one a unit tap wrote, '
        'keep their unit', () {
      final yards = press(const Tape(), '19999999 ft + 1 ft =');
      expect(landed(yards.withPreferences(metric)), '6,666,666.67yd');
      final tapped = press(press(const Tape(), '19999999 ft + 1 m ='), 'm');
      expect(landed(tapped), '6,096,000.7m');
      expect(
        landed(
          tapped
              .withPreferences(metric)
              .withPreferences(CalculatorPreferences.defaults),
        ),
        '6,096,000.7m',
      );
    });

    test('a length that a unit tap wrote keeps its unit too on an opened tape, '
        'where the tap is not known', () {
      final tapped = press(const Tape(), '12 ft + 1 m = yd');
      expect(landed(tapped), '5.09yd');
      final opened = Tape(
        chips: [
          for (final chip in tapped.chips)
            if (chip case ResultChip(:final key, :final value))
              ResultChip(key: key, value: value)
            else
              chip,
        ],
      );
      expect(landed(opened.withPreferences(metric)), '5.09yd');
    });
  });

  test('a tape saved before the calculator had a limit reads its results over '
      'the limit in the larger unit, and one no unit shows is Too large '
      '(CA-1571)', () {
    final held = Tape(
      chips: const [
        ResultChip(
          key: 'Area',
          value: Area(9000000000000000000, unit: Unit.foot),
        ),
        ResultChip(
          key: 'Perimeter',
          value: Length(39999996 * Length.ticksPerFoot, unit: Unit.foot),
        ),
      ],
    ).withTooLargeResultsMarked;
    expect(textOf(held, held.chips.firstOrNull), tooLarge);
    expect(landed(held), '13,333,332yd');
  });

  test('a result that takes another value keeps everything else (CA-1571)', () {
    const counted = ResultChip(
      key: 'Number of sheets',
      value: Scalar(1),
      operator: Operator.add,
      isUnitTapped: true,
      readIn: Unit.inch,
      size: PieceSize(
        width: Length(4, unit: Unit.inch),
        height: Length(4, unit: Unit.inch),
      ),
      namedFrom: 'Area',
      rate: CostRate(unit: RateUnit.squareFoot, dollars: 12),
      density: NamedDensity(name: 'concrete', poundsPerCubicYard: 4050),
    );
    expect(
      counted.withValue(const Scalar(2)),
      ResultChip(
        key: counted.key,
        value: const Scalar(2),
        operator: counted.operator,
        isUnitTapped: true,
        readIn: counted.readIn,
        size: counted.size,
        namedFrom: counted.namedFrom,
        rate: counted.rate,
        density: counted.density,
      ),
    );
  });
}
