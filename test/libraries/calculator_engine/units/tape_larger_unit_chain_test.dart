import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.isEmpty) continue;
      current = changed(switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'm' => current.pressUnit(Unit.metre),
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '/' => current.typeFraction(),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        'SIN' => current.pressTrigKey(TrigFunction.sine),
        '⌫' => current.backspace(),
        'ATAN' => current.pressTrigKey(TrigFunction.arctangent),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String landed(Tape tape) {
    if (tape.chips.last case ResultChip(:final value)) {
      return formatter.format(value);
    }
    throw StateError('the tape does not end on a result: ${tape.chips}');
  }

  group('an answer above 19,999,999.99 lands in the next larger unit '
      '(CA-1571; Section 5.3)', () {
    for (final (keys, text) in const [
      ('7 0 0 0 ft × 7 0 0 0 ft =', '1,124.8852acre'),
      ('1 0 0 0 0 0 0 0 mm × 2 =', '20,000m'),
      ('1 9 9 9 9 9 9 . 9 6 mm × 1 0 =', '20,000m'),
      ('1 0 0 0 0 0 0 0 ft ft ft × 3 =', '1,111,111.11yd³'),
      ('1 0 0 0 0 0 0 0 lbs × 3 =', '15,000 ton'),
      ('1 0 0 0 0 0 0 0 in in × 3 0 0 =', '478.2675acre'),
      ('1 9 9 9 9 9 9 9 mm + 0 . 4 mm =', '19,999,999mm'),
      ('1 9 9 9 9 9 9 9 yd × 1 =', '19,999,999yd'),
      ('1 5 0 0 0 0 0 0 cm × 2 =', '300,000m'),
      ('1 5 0 0 0 0 0 0 kg × 2 =', '30,000 m tons'),
      ('9 9 9 9 9 9 9 cm cm cm ÷ 0 . 1 cm =', '10,000m²'),
      ('9 9 9 9 9 9 9 yd yd yd ÷ 0 . 1 yd =', '20,661.155acre'),
    ]) {
      test('$keys lands Calc $text, never Too large (CA-1571; decision tree '
          'rows 130, 379, 424, 809 and 854)', () {
        expect(landed(press(const Tape(), keys)), text);
      });
    }

    for (final keys in const [
      '9 9 9 9 9 9 9 m m m × 1 0 =',
      '5 0 0 0 0 0 0 yd × 5 =',
      '1 9 9 9 9 9 9 9 ft × 1 0 0 0 =',
      '1 0 0 0 0 0 0 0 bf × 3 =',
    ]) {
      test('$keys is above the limit in the largest unit too, so it lands Too '
          'large (CA-1571; decision tree rows 76 and 384)', () {
        expect(
          press(const Tape(), keys).chips.last,
          const ErrorChip(CalculationError.outOfRange),
        );
      });
    }

    test('20000000 mm cannot be typed: its eighth digit is refused, and a '
        'typed number never moves to a larger unit (decision tree rows 70 '
        'and 74)', () {
      expect(
        press(const Tape(), '2 0 0 0 0 0 0').typeDigit('0'),
        const TapeEntryRefused(EntryRefusal.tooLarge),
      );
      expect(
        press(const Tape(), '1 5 0 0 0 0 0 0 ft').pressUnit(Unit.inch),
        const TapeEntryRefused(EntryRefusal.tooLarge),
      );
    });

    test('later math goes on from the exact value, not from the yards shown: '
        '19999999ft + 1ft = − 1ft = is 19999999ft again, and a step on the '
        'way over the limit keeps its own unit (rule 4.15; CA-1571)', () {
      const sum = '1 9 9 9 9 9 9 9 ft + 1 ft';
      expect(landed(press(const Tape(), '$sum = − 1 ft =')), '19999999ft 0in');
      expect(landed(press(const Tape(), '$sum − 1 ft =')), '19999999ft 0in');
      expect(
        landed(press(const Tape(), '7 0 0 0 ft × 7 0 0 0 ft = ÷ 7 0 0 0 ft =')),
        '7000ft 0in',
      );
    });

    test('a step after an area or a volume that moved goes on in the unit it '
        'was made in, as the same keys without the = do: the acre is not a '
        'unit the user picked (decision tree row 810; CA-1571)', () {
      const area = '7 0 0 0 ft × 7 0 0 0 ft =';
      for (final (keys, text) in const [
        ('$area ÷ 1 0 =', '4,900,000ft²'),
        ('7 0 0 0 ft × 7 0 0 0 ft ÷ 1 0 =', '4,900,000ft²'),
        ('$area × 2 =', '2,249.7704acre'),
        ('$area × 2 = ÷ 2 0 =', '4,900,000ft²'),
        ('( 7 0 0 0 ft × 7 0 0 0 ft ( ÷ 1 0 =', '4,900,000ft²'),
        ('1 0 0 0 0 0 0 0 cm cm × 5 = ÷ 1 0 =', '5,000,000cm²'),
        ('1 0 0 0 0 0 0 0 cm cm cm × 5 = ÷ 1 0 =', '5,000,000cm³'),
        ('0 ft ft − ( 7 0 0 0 ft × 7 0 0 0 ft ( = ÷ 1 0 =', '-4,900,000ft²'),
      ]) {
        expect(landed(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('a step after a weight or a length that moved goes on in the unit '
        'it was made in too, as the same keys without the = do (decision '
        'tree row 810; CA-1571)', () {
      for (final (keys, moved, next) in const [
        ('1 5 0 0 0 0 0 0 kg × 2', '30,000 m tons', '3,000,000kg'),
        ('1 5 0 0 0 0 0 0 lbs × 2', '15,000 ton', '3,000,000lbs'),
        ('1 9 9 9 9 9 9 9 cm × 2', '399,999.98m', '3,999,999.8cm'),
        ('1 0 0 0 0 0 0 0 mm × 2', '20,000m', '2,000,000mm'),
        ('1 9 9 9 9 9 9 9 ft + 1 ft', '6,666,666.67yd', '2000000ft 0in'),
      ]) {
        final answer = press(const Tape(), '$keys =');
        expect(landed(answer), moved, reason: keys);
        expect(landed(press(answer, '÷ 1 0 =')), next, reason: keys);
        expect(
          landed(press(const Tape(), '$keys ÷ 1 0 =')),
          next,
          reason: '$keys with no =',
        );
      }
    });

    test('a step after a weight or a length read in a unit the user picked '
        'goes on in that unit (CA-1571)', () {
      for (final (keys, next) in const [
        ('1 5 0 0 0 0 0 0 lbs × 2 = kg ÷ 1 0 =', '1,360,777.11kg'),
        ('1 9 9 9 9 9 9 9 ft + 1 ft = m ÷ 1 0 =', '609,600m'),
      ]) {
        expect(landed(press(const Tape(), keys)), next, reason: keys);
      }
    });

    test('a unit tap never changes the cost of an answer that moved to a '
        'larger unit (rule 4.15; CA-1571)', () {
      const rates = [
        CostRate(unit: RateUnit.squareFoot, dollars: 0.1),
        CostRate(unit: RateUnit.squareYard, dollars: 123),
        CostRate(unit: RateUnit.cubicMetre, dollars: 196),
        CostRate(unit: RateUnit.cubicFoot, dollars: 6.5),
      ];
      String costOf(Tape tape) => switch (tape.chips.last) {
        ResultChip(:final value) => switch (const Trades().costFor(
          value,
          rates,
        )) {
          final cost? => formatter.format(cost.cost),
          null => 'no cost',
        },
        final chip => throw StateError('no result: $chip'),
      };
      for (final (keys, tap, cost) in const [
        ('4 0 0 0 0 ft × 1 0 0 0 ft =', 'yd', '\$4,000,000.00'),
        ('5 0 0 0 mm × 5 0 0 0 mm × 1 0 0 0 mm =', 'ft', '\$4,900.00'),
      ]) {
        final answer = press(
          const Tape(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ),
          keys,
        );
        expect(costOf(answer), cost, reason: keys);
        expect(costOf(press(answer, tap)), cost, reason: '$keys $tap');
      }
    });

    test('a step after an area read in a unit the user picked goes on in that '
        'unit (CA-1571)', () {
      const area = '7 0 0 0 ft × 7 0 0 0 ft =';
      expect(landed(press(const Tape(), '$area m ÷ 1 0 =')), '455,224.9m²');
      expect(
        landed(press(const Tape(), '2 0 0 ft × 8 0 ft = m × 2 =')),
        '2,972.9m²',
      );
    });

    test('a unit key that would carry the moved answer back over the limit '
        'is refused, and a larger or equal one is taken (decision tree row '
        '70; CA-1571)', () {
      final moved = press(const Tape(), '1 9 9 9 9 9 9 9 ft + 1 ft =');
      for (final unit in [Unit.foot, Unit.inch]) {
        expect(
          moved.pressUnit(unit),
          const TapeEntryRefused(EntryRefusal.tooLarge),
          reason: unit.name,
        );
      }
      expect(landed(press(moved, 'm')), '6,096,000m');
    });

    test('a bracket over the limit closes on its value in yards, and = lands '
        'the same yards (CA-1571)', () {
      const group = '( 1 9 9 9 9 9 9 9 ft + 1 ft (';
      final closed = press(const Tape(), group);
      expect(
        closed.runningTotal,
        isA<ChainValue>().having(
          (total) => formatter.format(formatter.asOffered(total.value)),
          'offered',
          '6,666,666.67yd',
        ),
      );
      expect(landed(press(closed, '=')), '6,666,666.67yd');
      expect(landed(press(closed, '− 1 ft =')), '19999999ft 0in');
    });

    test('a step that fails after one over the limit names a total that '
        'yards can show (CA-1571)', () {
      final failed = press(const Tape(), '1 9 9 9 9 9 9 9 ft + 1 ft + 5 lbs');
      expect(
        failed.runningTotal,
        isA<ChainFailed>()
            .having(
              (failure) => failure.error,
              'error',
              CalculationError.dimensionError,
            )
            .having(
              (failure) => switch (failure.left) {
                final left? => formatter.format(formatter.asOffered(left)),
                null => null,
              },
              'left',
              '6,666,666.67yd',
            ),
      );
    });

    test('an edit that takes the answer over the limit moves it up, and one '
        'that brings it back moves it down (rule 4.8; CA-1571)', () {
      final small = press(const Tape(), '9 9 9 9 9 9 9 ft × 1 =');
      final over = press(changed(small.tapChip(1)), '⌫ 3 =');
      expect(landed(over), '9,999,999yd');
      final back = press(changed(over.tapChip(1)), '⌫ 1 =');
      expect(landed(back), '9999999ft 0in');
    });

    test('an answer read in inches that an edit takes over the limit reads '
        'in the first larger unit that shows it (CA-1571)', () {
      final read = press(const Tape(), '1 0 0 0 0 0 0 ft × 1 = in');
      expect(landed(read), '12,000,000in');
      final over = press(changed(read.tapChip(1)), '⌫ 2 =');
      expect(landed(over), '2000000ft 0in');
    });

    test('a first value that writes above the limit in its own unit goes on '
        'in a larger one (CA-1571; decision tree row 424)', () {
      const formatter = QuantityFormatter();
      for (final (keys, text) in [
        ('1 9 9 9 9 9 9 9 . 6 mm + 1 mm + 1 mm =', '20,000m'),
        ('1 9 9 9 9 9 9 9 ft 1 1 . 9 9 in + 1 in + 1 in =', '6,666,666.72yd'),
        ('1 9 9 9 9 9 9 9 . 5 ft 1 2 in + 1 in =', '6,666,666.86yd'),
      ]) {
        final landed = press(const Tape(), keys);
        expect(
          formatter.format((landed.chips.last as ResultChip).value),
          text,
          reason: keys,
        );
      }
    });

    test('a named answer that is not the total of the chain before it '
        'keeps its unit', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      List<String> calcs(Tape tape) => [
        for (final chip in tape.chips)
          if (chip case ResultChip(:final value)) tape.formatter.format(value),
      ];
      final sides = press(const Tape(), '[Length] 1 2 ft [Width] 1 m');
      final perimeter = const DeterministicRules()
          .answersFor(sides.namedValues)
          .singleWhere((answer) => answer.key == 'Perimeter');
      final named = changed(sides.landAnswer('Perimeter', perimeter.value));
      expect(calcs(named), hasLength(1));
      expect(calcs(named.withPreferences(metric)), calcs(named));
    });

    test('a value over 19,999,999.99 in every unit of its kind lands the Too '
        'large error chip, and ⌫ removes it (CA-1571; decision tree row '
        '368)', () {
      final sides = press(
        const Tape(),
        '[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft',
      );
      final area = const DeterministicRules()
          .answersFor(sides.namedValues)
          .first;
      expect(area.key, DeterministicRules.areaKey);
      final landed = changed(sides.landAnswer(area.key, area.value));
      expect(
        landed.chips.last,
        isA<ErrorChip>()
            .having((chip) => chip.error, 'error', CalculationError.outOfRange)
            .having((chip) => chip.answerKey, 'answerKey', area.key),
      );
      expect(changed(landed.backspace()).chips, sides.chips);
    });
  });
}
