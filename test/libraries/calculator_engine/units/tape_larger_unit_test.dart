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

  Answer answerOf(Tape tape, String key) => const DeterministicRules()
      .answersFor(tape.namedValues, formatter: tape.formatter)
      .singleWhere((answer) => answer.key == key);

  Tape accepted(Tape tape, String key) =>
      changed(tape.landAnswer(key, answerOf(tape, key).value));

  const clearSevenDigitsAndUnit = '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫';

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

    test('a volume of a sum that mixes systems keeps the unit a tape saved it '
        'in when no system lands it there, as an old unit tap left it', () {
      final mixed = press(const Tape(), '10 m × 10 ft × 10 ft =');
      expect(landed(mixed), '121.51yd³');
      final saved = Tape(
        chips: [
          for (final chip in mixed.chips)
            switch (chip) {
              ResultChip(value: final Volume volume) => chip.withValue(
                volume.spelledIn(Unit.foot),
              ),
              _ => chip,
            },
        ],
      );
      expect(landed(saved), '3,280.84ft³');

      expect(landed(saved.withPreferences(metric)), '3,280.84ft³');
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

  group('an answer only one System of units can show (rule 4.14; CA-1571)', () {
    const imperial = CalculatorPreferences.defaults;

    List<String> answers(Tape tape) => [
      for (final chip in tape.chips)
        if (chip is! ValueChip) textOf(tape, chip),
    ];

    test('reads as the same keys typed under the system that arrives, there '
        'and back: acres under Imperial, Too large in m²', () {
      for (final (keys, acres) in const [
        ('20000 ft × 20000 ft − 1 m m =', '9,182.7362acre'),
        ('6666666 yd × 9 yd + 13 m m =', '12,396.6962acre'),
      ]) {
        final underImperial = press(const Tape(), keys);
        final underMetric = press(const Tape(preferences: metric), keys);
        expect(landed(underImperial), acres, reason: keys);
        expect(landed(underMetric), tooLarge, reason: keys);

        final metricArrived = underImperial.withPreferences(metric);
        expect(metricArrived, underMetric, reason: keys);
        expect(landed(metricArrived.withPreferences(imperial)), acres);
        final imperialArrived = underMetric.withPreferences(imperial);
        expect(landed(imperialArrived), acres, reason: keys);
        expect(imperialArrived.withPreferences(metric), underMetric);
      }
    });

    test(
      'takes the answers that go on from it along, and brings them back',
      () {
        final tape = press(
          const Tape(),
          '20000 ft × 20000 ft − 1 m m = × 2 = ÷ 8 =',
        );
        const acres = ['9,182.7362acre', '18,365.4724acre', '2,295.6841acre'];
        expect(answers(tape), acres);
        final inMetric = tape.withPreferences(metric);
        expect(answers(inMetric), [tooLarge, tooLarge, tooLarge]);
        expect(answers(inMetric.withPreferences(imperial)), acres);
      },
    );

    test('leaves an answer of its own chain alone', () {
      final tape = press(
        const Tape(preferences: metric),
        '20000 ft × 20000 ft − 1 m m = 12 ft + 1 m =',
      );
      expect(answers(tape), [tooLarge, '4.66m']);
      expect(answers(tape.withPreferences(imperial)), [
        '9,182.7362acre',
        '15ft 3-3/8in',
      ]);
    });

    test(
      'stays Too large where the system that arrives shows it no better',
      () {
        final tape = press(const Tape(), '20000 ft × 20000 ft × 1 m =');
        expect(landed(tape), tooLarge);
        expect(tape.withPreferences(metric).chips, tape.chips);
      },
    );

    test('takes a covered area and its count along, and brings them back with '
        'what they were made from (decision tree row 665)', () {
      const sheet = PieceSize(
        width: Length(48 * Length.ticksPerInch, unit: Unit.inch),
        height: Length(96 * Length.ticksPerInch, unit: Unit.inch),
      );
      final area = press(const Tape(), '20000 ft × 20000 ft − 1 m m =');
      final covered = changed(area.pressTradeKey(Trade.drywall));
      final count = const Arbiter()
          .arbitrate(covered, const TradeStores(sheetSizes: [sheet]))
          .counts
          .single;
      final counted = changed(
        covered.landAnswer(
          count.trade.resultKey,
          count.value,
          size: count.size,
        ),
      );
      final inMetric = counted.withPreferences(metric);
      expect(answers(inMetric), [tooLarge, tooLarge]);
      expect(inMetric.withPreferences(imperial), counted);
    });

    test('keeps the last answer shown while an edit before it is open', () {
      final open = press(
        const Tape(),
        '20000 ft × 20000 ft − 1 m m = tap:1 ⌫ ⌫ 1 ft',
      );
      final inMetric = open.withPreferences(metric);
      expect(landed(inMetric), '9,183.1953acre');
      expect(landed(press(inMetric, '=')), tooLarge);
    });

    test('a volume = wrote in cubic yards follows it, there and back, and a '
        'typed one in a bracket stays in feet (decision tree rows 662 and '
        '766)', () {
      final yards = press(const Tape(), '644 yd × 6324490 cm × 5 mm =');
      expect(landed(yards), '243,561.67yd³');
      final inMetric = yards.withPreferences(metric);
      expect(landed(inMetric), tooLarge);
      expect(inMetric.withPreferences(imperial), yards);

      final mixed = press(const Tape(), '96 in × 12 m × 141661 yd =');
      expect(landed(mixed.withPreferences(metric)), '3,790,292.41m³');
      expect(mixed.withPreferences(metric).withPreferences(imperial), mixed);

      for (final (keys, underImperial, underMetric) in const [
        ('10 m × 10 ft × 10 ft =', '121.51yd³', '92.9m³'),
        ('1 m × 1 ft × 1 ft =', '3.28ft³', '0.09m³'),
        ('12 ft × 12 ft × 3.125 ft =', '16.67yd³', '16.67yd³'),
      ]) {
        final tape = press(const Tape(), keys);
        expect(landed(tape), underImperial, reason: keys);
        final there = tape.withPreferences(metric);
        expect(landed(there), underMetric, reason: keys);
        expect(there.withPreferences(imperial), tape, reason: keys);
      }

      final typed = press(const Tape(preferences: metric), '( 29 ft ft ft ( =');
      expect(landed(typed.withPreferences(imperial)), '29ft³');
    });

    test('a mixed volume typed under Metric first reads under Imperial as a '
        'new calculation there does, and in metres again on the way back '
        '(CA-1717; rule 4.14)', () {
      for (final (keys, underMetric, underImperial) in const [
        ('10 m × 10 ft × 10 ft =', '92.9m³', '121.51yd³'),
        ('1 m × 1 ft × 1 ft =', '0.09m³', '3.28ft³'),
      ]) {
        final tape = press(const Tape(preferences: metric), keys);
        expect(landed(tape), underMetric, reason: keys);
        final there = tape.withPreferences(imperial);
        expect(landed(there), underImperial, reason: keys);
        expect(landed(press(const Tape(), keys)), underImperial, reason: keys);
        expect(there.withPreferences(metric), tape, reason: keys);
      }
    });

    test('a mixed volume a unit tap wrote in inches keeps them under Metric '
        '(CA-1717)', () {
      final tapped = press(const Tape(), '10 m × 10 ft × 10 ft = in');
      expect(landed(tapped), '5,669,291.34in³');
      expect(landed(tapped.withPreferences(metric)), '5,669,291.34in³');
    });

    test('keeps the unit a unit tap gave the area a trade key named', () {
      final tapped = press(const Tape(), '12 ft ft + 1 m m = m');
      final covered = changed(tapped.pressTradeKey(Trade.drywall));
      expect(landed(covered), '2.11m²');
      final there = covered.withPreferences(metric);
      expect(there.withPreferences(imperial), covered);
    });
  });

  group('a named answer above the limit (decision tree rows 147 and 368)', () {
    final huge = press(const Tape(), '[Length] 9999999 ft [Width] 9999999 ft');

    test('lands in the larger unit that shows it, and as Too large where none '
        'does', () {
      final acres = press(const Tape(), '[Length] 99999 ft [Width] 99999 ft');
      expect(landed(accepted(acres, 'Area')), '229,563.82acre');
      final area = accepted(huge, 'Area');
      expect(landed(area), tooLarge);
      final offered = const Arbiter()
          .arbitrate(accepted(area, 'Perimeter'), const TradeStores())
          .offers
          .map((offer) => offer.key);
      expect(offered, contains('Diagonal'));
      expect(offered, isNot(contains('Area')));
      expect(landed(accepted(huge, 'Perimeter')), '13,333,332yd');
    });

    test('landed as Too large it is an answer of its own, not one an edit '
        'left, and is not offered again when a new Length would make it fit, '
        'as no landed answer is', () {
      List<String> offered(Tape tape) => [
        for (final offer in const Arbiter().ruleAnswersFor(tape)) offer.key,
      ];
      final area = accepted(huge, 'Area');
      expect(
        area.chips.last,
        isA<ErrorChip>().having(
          (chip) => chip.replacesAResult,
          'replacesAResult',
          isFalse,
        ),
      );
      final fits = press(const Tape(), '[Length] 9 ft [Width] 9 ft');

      for (final landedArea in [area, accepted(fits, 'Area')]) {
        expect(offered(press(landedArea, '[Length] 2 ft')), [
          'Diagonal',
          'Perimeter',
        ]);
      }
    });

    test('an edit that brings it under the limit shows it again, in the unit '
        'it was read in, and an edit above it again is Too large in place', () {
      final area = press(
        accepted(press(const Tape(), '[Length] 9 ft [Width] 2 ft'), 'Area'),
        'in',
      );
      expect(landed(area), '2,592in²');
      final over = press(
        press(area, 'tap:0 ⌫ ⌫ 9999999 ft ='),
        'tap:1 ⌫ ⌫ 9999999 ft =',
      );
      expect(landed(over), tooLarge);
      expect(over.chips, hasLength(area.chips.length));

      final back = press(
        press(over, 'tap:0 $clearSevenDigitsAndUnit 9 ft ='),
        'tap:1 $clearSevenDigitsAndUnit 2 ft =',
      );
      expect(landed(back), '2,592in²');
    });

    test(
      'one read in another unit by a unit tap moves up from that unit, or '
      'keeps the unit of its sides where no unit of that system shows it',
      () {
        Tape widened(String key, String unit, String length, String width) {
          final read = press(
            accepted(press(const Tape(), '[Length] 9 ft [Width] 2 ft'), key),
            unit,
          );
          return press(
            press(read, 'tap:0 ⌫ ⌫ $length ft ='),
            'tap:1 ⌫ ⌫ $width ft =',
          );
        }

        expect(
          landed(widened('Perimeter', 'mm', '9999999', '2')),
          '6,096,000.61m',
        );
        expect(
          landed(widened('Area', 'm', '99999', '99999')),
          '229,563.82acre',
        );
      },
    );

    test('a volume far above the limit is Too large in place, whatever unit '
        'it was read in', () {
      final read = press(
        accepted(
          press(const Tape(), '[Length] 2 yd [Width] 2 yd [Height] 2 yd'),
          'Volume',
        ),
        'in',
      );
      var over = read;
      for (final side in [0, 1, 2]) {
        over = press(over, 'tap:$side ⌫ ⌫ 9999999 yd =');
      }
      expect(landed(over), tooLarge);
      expect(over.chips, hasLength(read.chips.length));
    });

    test('the open edit keeps the last answer shown until it is finished', () {
      final open = press(
        accepted(
          press(const Tape(), '[Length] 9999999 ft [Width] 2 ft'),
          'Area',
        ),
        'tap:1 ⌫ ⌫ 9999999 ft',
      );
      expect(open.chips.last, isA<ResultChip>());
      expect(landed(press(open, '=')), tooLarge);
    });

    test(
      'goes and is named when an edit leaves nothing to work it out from',
      () {
        final emptied = press(
          accepted(huge, 'Area'),
          'tap:1 $clearSevenDigitsAndUnit',
        );
        final outcome = emptied.backspace() as TapeChanged;
        expect(outcome.removed, ['Area']);
        expect(outcome.tape.chips, hasLength(1));
      },
    );

    test('a covered area a trade key named is Too large in place and comes '
        'back, from the sides and from a chain', () {
      final sides = changed(
        press(
          const Tape(),
          '[Length] 9 ft [Width] 2 ft',
        ).pressTradeKey(Trade.drywall),
      );
      final chain = changed(
        press(const Tape(), '9 ft × 2 ft =').pressTradeKey(Trade.drywall),
      );
      for (final named in [sides, chain]) {
        expect(landed(named), '18ft²');
        final over = press(
          press(named, 'tap:0 ⌫ ⌫ 9999999 ft ='),
          'tap:1 ⌫ ⌫ 9999999 ft =',
        );
        expect(landed(over), tooLarge);
        final back = press(over, 'tap:1 $clearSevenDigitsAndUnit 2 ft =');
        expect(landed(back), '19,999,998ft²');
        expect(
          (back.chips.last as ResultChip).namedFrom,
          (named.chips.last as ResultChip).namedFrom,
        );
      }
    });

    test(
      'a covered area keeps the last answer shown while its side is open',
      () {
        final named = changed(
          press(
            const Tape(),
            '[Length] 9999999 ft [Width] 2 ft',
          ).pressTradeKey(Trade.drywall),
        );
        final open = press(named, 'tap:1 ⌫ ⌫ 9999999 ft');
        expect(open.chips.last, isA<ResultChip>());
        expect(landed(press(open, '=')), tooLarge);
      },
    );
  });

  group('a count above the limit (decision tree rows 462, 463 and 522)', () {
    const small = PieceSize(
      width: Length(4, unit: Unit.inch),
      height: Length(4, unit: Unit.inch),
    );
    const sheet = PieceSize(
      width: Length(48 * Length.ticksPerInch, unit: Unit.inch),
      height: Length(96 * Length.ticksPerInch, unit: Unit.inch),
    );
    const stores = TradeStores(sheetSizes: [small, sheet]);

    Tape counted(Tape tape, int at) {
      final count = const Arbiter().arbitrate(tape, stores).counts[at];
      return changed(
        tape.landAnswer(count.trade.resultKey, count.value, size: count.size),
      );
    }

    final area = press(const Tape(), '16000 ft ft');

    test('lands as Too large with no unit, keeps the area and its table, and '
        'the other size can still be accepted', () {
      final over = counted(area, 0);
      expect(landed(over), tooLarge);
      expect(over.countedArea, isNotNull);
      final arbitration = const Arbiter().arbitrate(over, stores);
      expect(arbitration.silence, StripSilence.chainFailed);
      expect(arbitration.counts, hasLength(2));

      final both = counted(over, 1);
      expect(landed(both), '500.00');
      expect(both.countedArea, isNotNull);
      expect(both.acceptedCounts, hasLength(2));
      expect(
        const Arbiter()
            .arbitrate(both, stores)
            .offers
            .where((offer) => offer.count != null),
        isEmpty,
      );
    });

    test('keeps the last count shown while its area is open', () {
      final open = press(
        counted(press(const Tape(), '18 ft ft'), 0),
        'tap:0 ⌫ ⌫ ⌫ 16000 ft ft',
      );
      expect(landed(open), '663,552.00');
      expect(landed(press(open, '=')), tooLarge);
    });

    group('stays when an edit takes the area before it above the limit, and '
        'counts again once the area is back (rule 4.8; row 665):', () {
      const longSheet = PieceSize(
        width: Length(48 * Length.ticksPerInch, unit: Unit.inch),
        height: Length(108 * Length.ticksPerInch, unit: Unit.inch),
      );
      const over = 'tap:1 ⌫ 9999999 ft =';
      const back = 'tap:1 $clearSevenDigitsAndUnit ⌫ 2 ft =';
      final sides = press(const Tape(), '[Length] 9999999 ft [Width] 1 ft');

      Tape countedAt(Tape tape, List<PieceSize> sizes) {
        final counts = const Arbiter().arbitrate(
          tape,
          TradeStores(sheetSizes: sizes, masonrySizes: sizes),
        );
        return counts.counts.fold(
          tape,
          (landing, count) => changed(
            landing.landAnswer(
              count.trade.resultKey,
              count.value,
              size: count.size,
            ),
          ),
        );
      }

      List<(String, PieceSize?)> countsOn(Tape tape) => [
        for (final chip in tape.chips.skip(3))
          (
            textOf(tape, chip),
            switch (chip) {
              ResultChip(:final size) ||
              ErrorChip(answer: ResultChip(:final size)) => size,
              _ => null,
            },
          ),
      ];

      for (final (name, area, sizes, returned) in [
        (
          'one count of an Area',
          accepted(sides, 'Area'),
          const [sheet],
          const ['624,999.94'],
        ),
        (
          'two counts, each at its own size',
          accepted(sides, 'Area'),
          const [sheet, longSheet],
          const ['624,999.94', '555,555.50'],
        ),
        (
          'a count that was Too large before the edit, and the one after it',
          accepted(sides, 'Area'),
          const [small, sheet],
          const [tooLarge, '624,999.94'],
        ),
        (
          'a count of a Drywall covered area',
          changed(sides.pressTradeKey(Trade.drywall)),
          const [sheet],
          const ['624,999.94'],
        ),
        (
          'a count of a Masonry covered area',
          changed(sides.pressTradeKey(Trade.masonry)),
          const [sheet],
          const ['624,999.94'],
        ),
      ]) {
        test(name, () {
          final counts = countedAt(area, sizes);
          final edited = press(counts, over);
          expect(textOf(edited, edited.chips[2]), tooLarge);
          expect(countsOn(edited), [
            for (final size in sizes) (tooLarge, size),
          ]);

          final undone = press(edited, back);
          expect(textOf(undone, undone.chips[2]), '19,999,998ft²');
          expect(countsOn(undone), [
            for (final (at, size) in sizes.indexed) (returned[at], size),
          ]);
        });
      }

      test('at the size its pill was edited to', () {
        final resized = changed(
          countedAt(accepted(sides, 'Area'), const [
            sheet,
          ]).withLastCountAt(longSheet),
        );
        expect(countsOn(press(press(resized, over), back)), [
          ('555,555.50', longSheet),
        ]);
      });

      test('at the size its pill was edited to while the count read Too '
          'large (row 522)', () {
        final tooLarge = press(
          countedAt(accepted(sides, 'Area'), const [sheet]),
          over,
        );
        final resized = changed(tooLarge.withLastCountAt(longSheet));
        expect(countsOn(press(resized, back)), [('555,555.50', longSheet)]);
      });

      test('nothing is named as removed, and the count keeps the last answer '
          'shown while the side is open', () {
        final open = press(
          countedAt(accepted(sides, 'Area'), const [sheet]),
          'tap:1 ⌫ 9999999 ft',
        );
        expect(countsOn(open), [('312,499.97', sheet)]);
        final closed = open.pressEquals() as TapeChanged;
        expect(closed.removed, isEmpty);
        expect(countsOn(closed.tape), [(tooLarge, sheet)]);
        expect(
          closed.tape.chips.last,
          isA<ErrorChip>().having(
            (chip) => chip.replacesAResult,
            'stands for a result an edit made fail (rule 4.8)',
            isTrue,
          ),
        );
      });

      test('it goes, and is named, with the side the area was made from, or '
          'when the area comes back as zero', () {
        final edited = press(
          countedAt(accepted(sides, 'Area'), const [sheet]),
          over,
        );
        final emptied = press(edited, 'tap:1 $clearSevenDigitsAndUnit ⌫');
        expect((emptied.backspace() as TapeChanged).removed, [
          'Area',
          Trade.drywall.resultKey,
        ]);
        final zero = press(emptied, '0 ft').pressEquals() as TapeChanged;
        expect(landed(zero.tape), '0ft²');
        expect(zero.removed, [Trade.drywall.resultKey]);
      });
    });
  });

  group('a tape saved before the calculator had a limit (CA-1571)', () {
    test('its results over the limit read in the larger unit, one no unit '
        'shows is Too large, and an edit brings it back', () {
      final value = answerOf(
        press(const Tape(), '[Length] 9999999 ft [Width] 9999999 ft'),
        'Area',
      ).value;
      final sides = press(
        const Tape(),
        '[Length] 9999999 ft [Width] 9999999 ft',
      ).chips.cast<ValueChip>();
      final held = Tape(
        chips: [
          for (final side in sides) side.copyWith(isActive: false),
          ResultChip(key: 'Area', value: value),
          const ResultChip(
            key: 'Perimeter',
            value: Length(39999996 * Length.ticksPerFoot, unit: Unit.foot),
          ),
        ],
      ).withTooLargeResultsMarked;
      expect(textOf(held, held.chips[2]), tooLarge);
      expect(textOf(held, held.chips[3]), '13,333,332yd');

      final edited = press(held, 'tap:1 $clearSevenDigitsAndUnit 2 ft =');
      expect(textOf(edited, edited.chips[2]), '19,999,998ft²');
      expect(textOf(edited, edited.chips[3]), '6,666,667.33yd');
    });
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
