import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// "A result never shows fewer decimals than the user typed" (number display
/// rules of 17 December 2026, part N3). The row numbers are those of the test
/// table of that page.
void main() {
  const units = {
    'ft': Unit.foot,
    'in': Unit.inch,
    'yd': Unit.yard,
    'm': Unit.metre,
    'mm': Unit.millimetre,
    'lbs': Unit.pound,
    'ton': Unit.ton,
  };

  TapeOutcome pressKey(Tape tape, String key) => switch (units[key]) {
    final unit? => tape.pressUnit(unit),
    null => switch (key) {
      '%' => tape.pressPercent(),
      '+' => tape.pressOperator(Operator.add),
      '−' => tape.pressOperator(Operator.subtract),
      '×' => tape.pressOperator(Operator.multiply),
      '÷' => tape.pressOperator(Operator.divide),
      '=' => tape.pressEquals(),
      '(' || ')' => tape.pressBracket(),
      '⌫' => tape.backspace(),
      'DMS' => tape.pressDmsKey(),
      '/' => tape.typeFraction(),
      'SIN' => tape.pressTrigKey(TrigFunction.sine),
      'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
      'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
      'cycle' => tape.cyclePitchSpelling(),
      '[Drywal]' => switch (tape.pressTradeKey(Trade.drywall)) {
        final outcome? => outcome,
        null => throw StateError('no area to name on ${tape.chips}'),
      },
      _ when key.startsWith('tap') => tape.tapChip(int.parse(key.substring(3))),
      _ when key.startsWith('[') => tape.pressFunctionKey(
        key.substring(1, key.length - 1),
        keyWantsUnit: !PlainNumberKeys.all.contains(
          key.substring(1, key.length - 1),
        ),
        readsDegrees: key == '[${PlainNumberKeys.pitch}]',
      ),
      _ => tape.typeDigit(key),
    },
  };

  Tape changed(TapeOutcome outcome, String reason) => switch (outcome) {
    TapeChanged(:final tape) => tape,
    _ => throw StateError('$reason was refused: $outcome'),
  };

  Tape press(String keys, {Tape on = const Tape()}) => keys
      .split(' ')
      .fold(
        on,
        (tape, key) => changed(pressKey(tape, key), '"$key" in "$keys"'),
      );

  String textOf(TapeChip chip, Tape tape) => switch (chip) {
    ResultChip(:final value, :final typed) => tape.formatter.format(
      value,
      typed: typed,
    ),
    ValueChip(:final text) => text,
    ErrorChip(:final error) => error.name,
    BracketChip(:final expression) => expression,
  };

  String lastText(Tape tape) => textOf(tape.chips.last, tape);

  Quantity ruleAnswer(Tape tape, String key) => const DeterministicRules()
      .answersFor(tape.namedValues)
      .singleWhere((answer) => answer.key == key)
      .value;

  String answerText(Tape tape, String key) {
    final value = tape.formatter.asLanded(ruleAnswer(tape, key));
    return tape.formatter.format(value, typed: tape.typedBehind(key, value));
  }

  Tape land(Tape tape, String key) =>
      changed(tape.landAnswer(key, ruleAnswer(tape, key)), 'landing $key');

  Tape inSystem(Tape tape, MeasurementSystem system) =>
      tape.withPreferences(CalculatorPreferences(system: system));

  Tape landSheets(Tape tape, PieceSize sheet) {
    final area = switch (tape.countedArea) {
      final area? => area,
      null => throw StateError('no area to count on ${tape.chips}'),
    };
    final count = const Trades().countsFor(Trade.drywall, area, [sheet]).single;
    return changed(
      tape.landAnswer(count.trade.resultKey, count.value, size: count.size),
      'landing the sheets',
    );
  }

  Tape landTrig(Tape tape) => switch (tape.trigAnswer) {
    final answer? => changed(
      tape.landAnswer(answer.key, answer.value),
      'landing ${answer.key}',
    ),
    null => throw StateError('no trig answer on ${tape.chips}'),
  };

  group('a result keeps the decimals typed on the way to it', () {
    for (final (row, keys, text) in [
      (3, '0 . 0 7 4 yd yd yd × 1 =', '0.074yd³'),
      (11, '0 . 9 9 9 9 yd yd yd × 1 =', '0.9999yd³'),
      (14, '1 2 3 4 5 . 6 7 8 yd yd yd × 1 =', '12,345.678yd³'),
      (18, '1 . 5 yd yd yd + 0 . 7 3 4 yd yd yd =', '2.234yd³'),
      (19, '1 . 2 3 4 5 6 yd yd yd ÷ 7 =', '0.17637yd³'),
      (20, '3 . 3 7 5 yd yd yd × 1 = ft', '91.13ft³'),
      (21, '3 . 3 7 5 yd yd yd × 1 = ft yd', '3.375yd³'),
      (22, '1 3 . 5 yd yd yd ÷ 4 =', '3.38yd³'),
      (31, '1 2 . 5 ft × 1 0 . 2 5 ft =', '128.13ft²'),
      (80, '0 . 5 mm + 0 . 2 5 mm =', '0.75mm'),
      (109, '0 . 3 9 9 5 ft × 0 . 3 9 9 5 ft =', '0.1596ft²'),
    ]) {
      test('row $row: $keys reads $text', () {
        expect(lastText(press(keys)), text);
      });
    }

    test('rows 93 and 135: an angle, which keeps two decimals at least', () {
      expect(lastText(press('ASIN . 5 + 1 0 . 1 2 5 =')), '40.125°');
      expect(lastText(press('ASIN . 5 + 2 3 . 1 =')), '53.10°');
    });

    test('the largest count of the chain wins, wherever it was typed', () {
      expect(lastText(press('1 . 1 2 5 m + 1 . 5 m =')), '2.625m');
      expect(lastText(press('1 . 5 m + 1 . 1 2 5 m =')), '2.625m');
      expect(lastText(press('1 m + 1 . 1 2 5 m + 1 . 5 m =')), '3.625m');
    });

    test('a zero typed at the end counts for nothing', () {
      expect(lastText(press('1 3 . 5 0 0 yd yd yd ÷ 4 =')), '3.38yd³');
    });

    test('no more than six count', () {
      expect(
        lastText(press('0 . 1 2 3 4 5 6 7 8 yd yd yd × 1 =')),
        '0.123457yd³',
      );
    });

    test('those of a bracket count', () {
      expect(lastText(press('( 1 . 1 2 5 m × 3 ) + 1 m =')), '4.375m');
      expect(lastText(press('1 m + ( 1 . 1 2 5 m × 3 ) =')), '4.375m');
    });

    test('those of a percent count', () {
      expect(lastText(press('1 0 m + 7 . 1 2 5 % =')), '10.713m');
      expect(lastText(press('1 0 m + 7 % =')), '10.7m');
    });

    test('those behind a result the chain goes on from count', () {
      expect(lastText(press('1 . 1 2 5 m × 3 = + 1 m =')), '4.375m');
      expect(lastText(press('1 . 1 2 5 m × 3 = + 1 m = + 1 m =')), '5.375m');
    });

    test('those of a chain before the last one do not', () {
      expect(lastText(press('1 . 1 2 5 m × 3 = 1 3 . 5 m ÷ 4 =')), '3.38m');
    });
  });

  group('the typed decimals count in the home unit only', () {
    test('feet with inches and decimal feet are one unit, feet', () {
      final landed = press('1 2 . 3 4 5 ft × 1 =');
      expect(lastText(landed), '12ft 4-1/8in');
      expect(lastText(press('ft', on: landed)), '12.345ft');
    });

    test('a typed number that a unit key converts and converts back', () {
      final typed = press('3 . 3 7 5 yd yd yd');
      expect(lastText(typed), '3.375yd³');
      final feet = press('ft', on: typed);
      expect(lastText(feet), '91.13ft³');
      expect(lastText(press('yd', on: feet)), '3.375yd³');
    });

    test('a length in inches, once it reads in decimal inches again', () {
      final fraction = press('1 2 . 3 4 5 6 7 in m in');
      expect(lastText(fraction), '12-3/8in');
      expect(lastText(press('in', on: fraction)), '12.34567in');
    });

    test('a length typed in yards gives none to its decimal inches', () {
      final fraction = press('1 . 2 3 4 5 6 yd in');
      expect(lastText(fraction), '44-7/16in');
      expect(lastText(press('in', on: fraction)), '44.444in');
    });

    test('a converted number still counts its decimals in the next result', () {
      expect(lastText(press('3 . 3 7 5 yd yd yd ft × 1 =')), '3.375yd³');
    });

    test('a converted number that ⌫ takes the power off', () {
      final lowered = press('1 . 1 2 5 yd m m ⌫');
      expect(lastText(lowered), '1.03m');
      expect(lastText(press('yd', on: lowered)), '1.125yd');
    });

    test('a converted number with a power reads its first text again', () {
      final raised = press('1 . 1 2 5 yd m m');
      expect(lastText(raised), '1.03m²');
      final yards = press('yd', on: raised);
      expect(lastText(yards), '1.23yd²');
      expect(lastText(press('m', on: yards)), '1.03m²');
    });
  });

  group('a converted value keeps the unit it first appeared in', () {
    test('when a trade key names it', () {
      final named = press('1 0 . 1 2 5 yd yd ft [Drywal]');
      expect(lastText(named), '91.13ft²');
      expect(lastText(press('yd', on: named)), '10.125yd²');
      final touched = press('tap0 tap0', on: named);
      expect(lastText(touched), '91.13ft²');
      expect(lastText(press('yd', on: touched)), '10.125yd²');
    });

    test('when a trade key names an answer that was converted', () {
      final named = press(
        'yd [Drywal]',
        on: land(press('[Length] 1 . 1 2 5 m [Width] 1 m'), 'Area'),
      );
      expect(lastText(named), '1.35yd²');
      final metric = inSystem(named, MeasurementSystem.metric);
      expect(lastText(metric), '1.35yd²');
      expect(lastText(press('m', on: metric)), '1.125m²');
    });

    test('when it is edited after a unit key converted it', () {
      final feet = press('3 . 3 7 5 yd yd yd × 1 = ft');
      expect(lastText(feet), '91.13ft³');
      final edited = press('tap1 ⌫ 3', on: feet);
      expect(lastText(edited), '273.38ft³');
    });

    test('when ⌫ comes back to it', () {
      final back = press('1 . 1 2 5 yd ft × 3 ⌫ ⌫');
      expect(lastText(press('yd', on: back)), '1.125yd');
    });

    test('when the area the values make is named and edited', () {
      final named = press('[Length] 1 . 1 2 5 m [Width] 1 m [Drywal]');
      expect(lastText(named), '1.125m²');
      final edited = press('tap0 ⌫ ⌫ ⌫ 6 2 5 m', on: named);
      expect(lastText(edited), '1.1625m²');
      expect(edited.chips.last.typed, TypedDecimals(4, unit: Unit.metre));
    });

    test('when the System of units changes and changes back', () {
      final feet = press('3 . 3 7 5 yd yd yd × 1 = ft ×');
      expect(textOf(feet.chips[2], feet), '91.13ft³');
      final metric = inSystem(feet, MeasurementSystem.metric);
      expect(textOf(metric.chips[2], metric), '91.13ft³');
      final imperial = inSystem(metric, MeasurementSystem.imperial);
      expect(textOf(imperial.chips[2], imperial), '91.13ft³');
    });

    test('when a new System of units reads a converted Calc', () {
      final feet = press('2 . 5 5 5 5 yd yd × 1 = ft');
      expect(lastText(feet), '23ft²');
      final metric = inSystem(feet, MeasurementSystem.metric);
      expect(lastText(metric), '23ft²');
      expect(lastText(press('yd', on: metric)), '2.5555yd²');
    });

    test('when it is the left side of a clash', () {
      TypedDecimals leftOf(String keys) => switch (press(keys).runningTotal) {
        ChainFailed(:final leftTyped) => leftTyped,
        final total => throw StateError('no clash in "$keys": $total'),
      };
      expect(
        leftOf('1 . 1 2 5 yd ft + 1 lbs'),
        TypedDecimals(3, unit: Unit.yard),
      );
      expect(
        leftOf('1 . 1 2 5 m × 3 + 1 lbs'),
        TypedDecimals(3, unit: Unit.metre),
      );
    });
  });

  group('a count of sheets has no typed decimals', () {
    const sheet = PieceSize(
      width: Length(48 * 64, unit: Unit.inch),
      height: Length(96 * 64, unit: Unit.inch),
    );

    test('so what is computed from it reads the same before and after an '
        'edit', () {
      final counted = landSheets(press('1 0 . 1 2 5 yd yd'), sheet);
      expect(lastText(counted), '2.85');
      expect(counted.chips.last.typed, TypedDecimals.none);
      final times = press('× 3 =', on: counted);
      expect(lastText(times), '8.54');
      final edited = press('tap0 ⌫ ⌫ ⌫ 5 yd yd', on: times);
      expect(edited.chips.map((chip) => textOf(chip, edited)), [
        '10.125yd²',
        '2.85',
        '3',
        '8.54',
      ]);
    });
  });

  group('a cost is made from the number on screen with its typed decimals '
      '(row 624 and number test rows 11, 14 and 21)', () {
    CostRate per(RateUnit unit, double dollars) =>
        CostRate(unit: unit, dollars: dollars);
    final concrete = per(RateUnit.cubicYard, 150);

    ResultChip offered(Tape tape, CostRate rate) {
      final offer = const Arbiter()
          .arbitrate(tape, TradeStores(rates: [rate]))
          .offers
          .singleWhere((offer) => offer.key == MaterialCost.key);
      return ResultChip(key: offer.key, value: offer.value, rate: rate);
    }

    String costOf(String keys, CostRate rate) {
      final tape = press(keys);
      return tape.formatter.format(offered(tape, rate).value);
    }

    Tape costed(String keys, CostRate rate) {
      final tape = press(keys);
      return changed(
        tape.landAnswer(
          MaterialCost.key,
          offered(tape, rate).value,
          rate: rate,
        ),
        'landing the cost',
      );
    }

    test('of a volume, an area and an area in acres', () {
      expect(costOf('3 . 3 7 5 yd yd yd × 1 =', concrete), r'$506.25');
      expect(
        costOf('1 2 3 4 5 . 6 7 8 yd yd yd × 1 =', concrete),
        r'$1,851,851.70',
      );
      expect(
        costOf('1 . 2 3 4 m × 1 m =', per(RateUnit.squareMetre, 100)),
        r'$123.40',
      );
      const acres = Area(0.123456 * 43560 * 144 * 4096, unit: Unit.acre);
      expect(
        MaterialCost(
          quantity: acres,
          rate: per(RateUnit.squareFoot, 1),
          typed: TypedDecimals(6, unit: Unit.acre),
        ).cost.cents,
        closeTo(537774.34, 0.01),
      );
    });

    test('but not in a unit they were not typed in', () {
      final inFeet = MaterialCost(
        quantity: const Volume(91.125),
        rate: per(RateUnit.cubicFoot, 6.5),
        typed: TypedDecimals(3, unit: Unit.yard),
      );
      expect(const QuantityFormatter().format(inFeet.cost), r'$592.35');
    });

    test('the same after a unit tap', () {
      final volume = '3 . 3 7 5 yd yd yd × 1 =';
      expect(costOf('$volume ft', concrete), r'$506.25');
      expect(costOf('$volume ft yd', concrete), r'$506.25');
    });

    test('again after an edit', () {
      final cost = costed('3 yd yd yd × 1 =', concrete);
      expect(lastText(cost), r'$450.00');
      final edited = press('tap0 ⌫ ⌫ ⌫ . 3 7 5 yd yd yd', on: cost);
      expect(lastText(edited), r'$506.25');
    });

    test('and at another rate or waste', () {
      final cost = MaterialCost.of(const Volume(91.125, unit: Unit.yard), [
        concrete,
      ], typed: TypedDecimals(3, unit: Unit.yard));
      final recounted = cost!.recount(concrete.copyWith(dollars: 100));
      expect(recounted!.cost, const Money(33750));
      expect(recounted, isNot(cost));
    });

    test('and a typed value is priced whole at a given rate too', () {
      const twoCubicFeet = Volume(2, unit: Unit.yard);
      String costAt({required bool isTyped}) =>
          const QuantityFormatter().format(
            const Trades()
                .costAt(concrete, twoCubicFeet, isTyped: isTyped)!
                .cost,
          );
      expect(costAt(isTyped: true), r'$11.11');
      expect(costAt(isTyped: false), r'$11.10');
    });

    test('so two costs that differ only in them are not equal', () {
      MaterialCost typedAs(int decimals) => MaterialCost(
        quantity: const Volume(91.125, unit: Unit.yard),
        rate: concrete,
        typed: TypedDecimals(decimals, unit: Unit.yard),
      );
      expect(typedAs(3), typedAs(3));
      expect(typedAs(3), isNot(typedAs(2)));
    });
  });

  test('a cost has no typed decimals', () {
    const rate = CostRate(unit: RateUnit.squareYard, dollars: 12.3);
    final area = press('1 0 . 1 2 5 yd yd × 1 =');
    final cost = switch (area.chips.last) {
      ResultChip(:final value) => const Trades().costFor(value, [rate]),
      final chip => throw StateError('no area on $chip'),
    };
    final priced = changed(
      area.landAnswer(MaterialCost.key, cost!.cost, rate: rate),
      'landing the cost',
    );
    expect(lastText(priced), startsWith(r'$'));
    expect(priced.chips.last.typed, TypedDecimals.none);
  });

  group('an answer a rule works out', () {
    const base = '[Length] 1 . 1 2 5 m [Width] 1 m';

    test('keeps the decimals of the values it is worked out from', () {
      expect(answerText(press(base), 'Area'), '1.125m²');
      expect(lastText(land(press(base), 'Area')), '1.125m²');
    });

    test('the most of any one of them, wherever it was typed', () {
      final tape = press('[Length] 1 m [Width] 1 . 1 2 5 m');
      expect(answerText(tape, 'Area'), '1.125m²');
    });

    test('and not those of a value it does not use', () {
      const oneDecimal = '[Length] 1 3 . 5 m [Width] 0 . 2 5 m';
      final tape = press('$oneDecimal [Height] 1 . 2 3 4 5 6 m');
      expect(answerText(tape, 'Area'), '3.38m²');
    });

    test('reads the last value of a key typed twice', () {
      final tape = press('$base [Length] 1 3 . 5 m [Width] 0 . 2 5 m');
      expect(answerText(tape, 'Area'), '3.38m²');
    });

    test('keeps them when a value before it is edited', () {
      final landed = land(press(base), 'Area');
      final edited = press('tap0 ⌫ ⌫ ⌫ 6 2 5 m', on: landed);
      expect(edited.chips.map((chip) => textOf(chip, edited)), [
        '1.1625m',
        '1m',
        '1.1625m²',
      ]);
    });
  });

  group('a trig answer', () {
    test('keeps the decimals of the ratio it is worked out from', () {
      expect(lastText(landTrig(press('ASIN 0 . 6 1 5 6 6 1'))), '37.999965°');
      expect(lastText(landTrig(press('ATAN 1 6 . 1 2 5 ÷ 1 2'))), '53.344°');
      expect(lastText(landTrig(press('ATAN 1 6 ÷ 1 2 . 1 2 5'))), '52.845°');
      expect(lastText(press('ATAN 1 6 ÷ 1 2 . 1 2 5 + 1 0 =')), '62.845°');
    });

    test('keeps them when the ratio it names is edited', () {
      final landed = landTrig(press('ATAN 1 6 ÷ 1 2'));
      expect(lastText(landed), '53.13°');
      expect(lastText(press('tap1 . 1 2 5', on: landed)), '52.845°');
    });

    test('keeps them when the chain it was landed on is edited', () {
      final landed = press('2 ÷ 4 = ASIN');
      expect(lastText(landed), '30.00°');
      final edited = press('tap1 ⌫ 4 . 1 2 5', on: landed);
      expect(lastText(edited), '29.003°');
    });

    test('and not those of the number its chain starts with', () {
      final tape = press('1 0 . 1 2 5 + ASIN . 3');
      final answer = tape.trigAnswer!;
      expect(
        tape.formatter.format(
          answer.value,
          typed: tape.typedBehind(answer.key, answer.value),
        ),
        '17.46°',
      );
    });

    test('and not those of the chain before its key', () {
      expect(
        lastText(landTrig(press('1 . 2 3 4 5 6 m × 1 = ASIN . 5'))),
        '30.00°',
      );
    });
  });

  test('a reading of "Read it as" keeps them for the unit it came from', () {
    final typed = press('3 . 3 7 5 yd yd yd');
    final feet = changed(
      typed.acceptConversion(const Volume(91.125)),
      'the reading in feet',
    );
    expect(lastText(feet), '91.13ft³');
    final yards = changed(
      feet.acceptConversion(const Volume(91.125, unit: Unit.yard)),
      'the reading in yards',
    );
    expect(lastText(yards), '3.375yd³');
    expect(lastText(press('ft yd', on: yards)), '3.375yd³');
  });

  group('an answer of another kind keeps them, whatever unit the value it is '
      'worked out from is read in', () {
    const concrete = NamedDensity(name: 'Concrete', poundsPerCubicYard: 4050);

    String offeredWeight(Tape tape) {
      final offer = const Arbiter()
          .arbitrate(tape, const TradeStores(densities: [concrete]))
          .offers
          .singleWhere((offer) => offer.key == MaterialWeight.key);
      return tape.formatter.format(
        offer.value,
        typed: tape.typedBehind(offer.key, offer.value),
      );
    }

    test('the weight of a volume, before and after a unit key', () {
      for (final volume in ['3 . 3 7 5 yd yd yd', '3 . 3 7 5 yd yd yd × 1 =']) {
        expect(offeredWeight(press(volume)), '6.834 ton', reason: volume);
        expect(
          offeredWeight(press('$volume ft')),
          '6.834 ton',
          reason: '$volume, then Feet',
        );
        expect(
          offeredWeight(press('$volume m')),
          '6.834 ton',
          reason: '$volume, then m',
        );
      }
    });

    test('the footing of a length, before and after a unit key', () {
      const footing = Volume(13.5, unit: Unit.yard);
      for (final length in ['2 2 . 1 2 5 ft', '2 2 . 1 2 5 ft yd']) {
        expect(
          press(length).typedBehind(FootingVolume.resultKey, footing),
          TypedDecimals(3, unit: Unit.yard),
          reason: length,
        );
      }
    });
  });

  group('an edit formats the results after it again', () {
    test('with more decimals and with fewer', () {
      final landed = press('1 3 . 5 m ÷ 4 =');
      expect(lastText(landed), '3.38m');
      final more = press('tap0 ⌫ 0 5 m', on: landed);
      expect(lastText(more), '3.376m');
      final fewer = press('⌫ ⌫ ⌫ m', on: more);
      expect(lastText(fewer), '3.38m');
    });
  });

  group('typed decimals leave alone', () {
    test('a fraction and a feet-inch result', () {
      expect(lastText(press('1 . 0 6 2 5 in + 1 / 2 in =')), '0ft 1-9/16in');
      expect(lastText(press('5 . 1 2 5 ft + 1 ft =')), '6ft 1-1/2in');
    });

    test('an entry with a fraction, which has none to give', () {
      expect(lastText(press('3 / 8 m × 1 =')), '0.38m');
    });

    test('an angle while it shows degrees, minutes and seconds', () {
      final landed = press('ASIN . 5 + 1 0 . 1 2 5 =');
      final inSeconds = press('DMS', on: landed);
      expect(lastText(inSeconds), "40°07'30\"");
      expect(lastText(press('DMS', on: inSeconds)), '40.125°');
    });

    test('and a recalled angle too', () {
      final landed = press('ASIN . 5 + 1 0 . 1 2 5 =');
      final sum = landed.chips.last as ResultChip;
      final recalled = changed(
        press('[Pitch]').recall(
          const AngleMemory()
              .filedAnswer(
                sum.value as Angle,
                formatter: const Tape().formatter,
                typed: sum.typed,
              )
              .remembered
              .single,
        ),
        'the recall',
      );
      expect(lastText(recalled), '40.125');
      final inSeconds = press('DMS', on: recalled);
      expect(lastText(inSeconds), "40°07'30\"");
      expect(lastText(press('DMS', on: inSeconds)), '40.125');
    });

    for (final (typed, inSeconds) in [
      ('38.5', "38°30'00\""),
      ('38.50', "38°30'00\""),
      ('38', "38°00'00\""),
      ('38.125', "38°07'30\""),
    ]) {
      test('a typed $typed° out of the angle drawer, which reads as it was '
          'typed again after D:M:S and back (decision tree row 772)', () {
        final sine = press('SIN ${typed.split('').join(' ')}');
        final filed = const AngleMemory().filed(
          sine.chips.last as ValueChip,
          parser: sine.parser,
          formatter: sine.formatter,
        );
        for (final key in ['[Pitch]', 'SIN']) {
          final recalled = changed(
            press(key).recall(filed.remembered.single),
            'the recall under $key',
          );
          expect(lastText(recalled), typed, reason: key);
          final toggled = press('DMS', on: recalled);
          expect(lastText(toggled), inSeconds, reason: key);
          expect(lastText(press('DMS', on: toggled)), typed, reason: key);
        }
      });
    }

    test('and so does one that ⌫ comes back to', () {
      final sine = press('SIN 3 8 . 5');
      final filed = const AngleMemory().filed(
        sine.chips.last as ValueChip,
        parser: sine.parser,
        formatter: sine.formatter,
      );
      final recalled = changed(
        press('SIN').recall(filed.remembered.single),
        'the recall',
      );
      final back = press('× ⌫', on: recalled);
      expect(lastText(back), '38.5');
      expect(lastText(press('DMS DMS', on: back)), '38.5');
    });

    test('an angle that was worked out, or typed in D:M:S, has no typed text '
        'and reads two decimals in degrees (CA-1640)', () {
      final sum = press('ASIN . 5 + 8 . 5 =');
      expect(lastText(sum), '38.50°');
      final answer = const AngleMemory().filedAnswer(
        (sum.chips.last as ResultChip).value as Angle,
        formatter: sum.formatter,
        typed: sum.chips.last.typed,
      );
      final sine = press('SIN 3 8 DMS 3 0');
      final inSeconds = const AngleMemory().filed(
        sine.chips.last as ValueChip,
        parser: sine.parser,
        formatter: sine.formatter,
      );
      for (final (filed, toggles) in [(answer, 2), (inSeconds, 1)]) {
        var recalled = changed(
          press('SIN').recall(filed.remembered.single),
          'the recall',
        );
        for (var i = 0; i < toggles; i++) {
          recalled = press('DMS', on: recalled);
        }
        expect(lastText(recalled), '38.50');
      }
    });

    test('a typed angle filed again while it shows D:M:S still reads as it '
        'was typed', () {
      final sine = press('SIN 3 8 . 5');
      AngleMemory filed(Tape tape) => const AngleMemory().filed(
        tape.chips.last as ValueChip,
        parser: tape.parser,
        formatter: tape.formatter,
      );
      Tape recall(AngleMemory memory) =>
          changed(press('SIN').recall(memory.remembered.single), 'the recall');
      final again = recall(filed(press('DMS', on: recall(filed(sine)))));
      expect(lastText(again), "38°30'00\"");
      expect(lastText(press('DMS', on: again)), '38.5');
    });

    test('a chain with a trig ratio in it', () {
      expect(lastText(press('1 . 2 3 4 5 × SIN 3 0 =')), '0.6173');
    });

    test('a trig ratio', () {
      expect(lastText(landTrig(press('SIN 3 0 . 1 2 5'))), '0.501888');
    });
  });

  group('the limit of 19,999,999.99 is read on the number shown', () {
    test('with the typed decimals', () {
      expect(
        lastText(press('1 9 9 9 9 9 9 9 . 9 9 m + 0 . 0 0 4 m =')),
        CalculationError.outOfRange.name,
      );
      expect(
        lastText(press('1 9 9 9 9 9 9 9 . 9 9 m × 1 =')),
        '19,999,999.99m',
      );
    });

    test('in the unit the answer lands in', () {
      expect(
        lastText(press('1 0 0 ft × 1 0 0 ft × 5 3 9 9 9 . 9 9 9 9 8 3 8 ft =')),
        CalculationError.outOfRange.name,
      );
    });

    test('of an answer and a weight on the strip, and of a counted area', () {
      const concrete = NamedDensity(name: 'Concrete', poundsPerCubicYard: 4050);
      List<String> offers(String keys) => const Arbiter()
          .arbitrate(press(keys), const TradeStores(densities: [concrete]))
          .offers
          .map((offer) => offer.key)
          .toList();
      const longSide = '[Length] 1 9 9 9 9 9 9 9 . 9 9 m [Height]';
      expect(offers('$longSide 4 8 . 9 4 m'), contains('Diagonal'));
      expect(offers('$longSide 4 8 . 9 4 9 7 m'), isEmpty);
      const volume = '9 8 7 6 5 4 3 . 2';
      expect(offers('$volume yd yd yd'), contains(MaterialWeight.key));
      expect(
        offers('$volume 0 5 3 yd yd yd'),
        isNot(contains(MaterialWeight.key)),
      );
      const sides = '[Length] 1 0 0 0 0 0 0 0 m [Width] 1 . 9 9 9 9 9 9 9 9';
      expect(lastText(press('$sides 9 m [Drywal]')), '19,999,999.99m²');
      expect(press('$sides 9 0 5 m').pressTradeKey(Trade.drywall), isNull);
    });

    test('so the strip offers a volume in the unit it lands in', () {
      Quantity firstOffer(String keys) => const Arbiter()
          .arbitrate(press(keys), const TradeStores())
          .offers
          .first
          .value;
      const box = '[Width] 1 ft [Height] 2 ft [Length] 9 9 9 9 9 9 9 . 9 9';
      expect(firstOffer('$box 5 ft').unit, Unit.foot);
      expect(firstOffer('$box 7 ft').unit, Unit.yard);
      const chain = '1 ft × 2 ft × 9 9 9 9 9 9 9 . 9 9';
      expect(firstOffer('$chain 5 ft').unit, Unit.foot);
      expect(firstOffer('$chain 7 ft').unit, Unit.yard);
    });

    test('of a weight that an edit makes again', () {
      const concrete = NamedDensity(name: 'Concrete', poundsPerCubicYard: 4050);
      final typed = press('9 8 7 6 5 4 3 . 2 yd yd yd');
      final offer = const Arbiter()
          .arbitrate(typed, const TradeStores(densities: [concrete]))
          .offers
          .firstWhere((offer) => offer.key == MaterialWeight.key);
      final weighed = changed(
        typed.landAnswer(offer.key, offer.value, density: concrete),
        'the weight',
      );
      expect(lastText(weighed), '19,999,999.98 ton');
      final edited = press('tap0 ⌫ ⌫ ⌫ ⌫ 1 yd yd yd =', on: weighed);
      expect(edited.acceptedWeights, isNotEmpty);
      final above = press('tap0 ⌫ ⌫ ⌫ 0 5 3 yd yd yd =', on: weighed);
      expect(above.acceptedWeights, isEmpty);
    });

    test('of a result that a unit key converts: 19,999,999.9932ft is refused, '
        'and the result and its strip stay', () {
      final total = press('6 6 6 6 6 6 6 . 6 6 yd + 0 . 0 0 4 4 yd =');
      expect(lastText(total), '19,999,999ft 11-15/16in');
      expect(
        const Arbiter().arbitrate(total, const TradeStores()).conversions,
        isNotEmpty,
      );
      expect(
        total.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.tooLarge),
      );

      expect(
        lastText(press('6 6 6 6 6 6 6 . 6 6 yd + 0 . 0 0 3 3 yd = ft')),
        '19,999,999.9899ft',
      );
    });

    test('after an edit too', () {
      final landed = press('1 m + 0 . 0 0 4 m =');
      expect(lastText(landed), '1.004m');
      final edited = press('tap0 ⌫ ⌫ 1 9 9 9 9 9 9 9 . 9 9 m =', on: landed);
      expect(lastText(edited), CalculationError.outOfRange.name);
    });
  });

  test('the volume of a bracket on its own gives them to the Alert that names '
      'it', () {
    expect(
      press('( 1 . 1 2 5 yd yd yd × 3 (').volumeOnItsOwn,
      isA<({int index, Volume volume, TypedDecimals typed})>()
          .having((found) => found.volume.unit, 'unit', Unit.yard)
          .having(
            (found) => found.typed,
            'typed',
            TypedDecimals(3, unit: Unit.yard),
          ),
    );
  });

  test('a new setting keeps the decimals typed on the way', () {
    final landed = press('1 . 1 2 5 6 m × 1 =');
    final changedSetting = landed.withPreferences(
      const CalculatorPreferences(metreDisplay: MetreDisplay.oneDecimal),
    );
    expect(lastText(changedSetting), '1.1256m');
  });

  group('a new System of units is another unit, and they come back with the '
      'first one', () {
    test('for a result it moves out of its first unit', () {
      final landed = press('1 . 1 2 5 6 m m + 1 ft ft =');
      expect(lastText(landed), '13.1159ft²');
      final metric = inSystem(landed, MeasurementSystem.metric);
      expect(lastText(metric), '1.22m²');
      final imperial = inSystem(metric, MeasurementSystem.imperial);
      expect(lastText(imperial), '13.1159ft²');
    });

    test('for a saved result a unit key had converted', () {
      final converted = press('1 . 1 2 5 6 m m + 1 ft ft = m');
      expect(lastText(converted), '1.22m²');
      final shown = converted.chips.last as ResultChip;
      var tape = Tape(
        chips: [
          ...converted.chips.sublist(0, converted.chips.length - 1),
          ResultChip(key: shown.key, value: shown.value, typed: shown.typed),
        ],
      );
      for (final (system, text) in [
        (MeasurementSystem.metric, '1.22m²'),
        (MeasurementSystem.imperial, '13.1159ft²'),
        (MeasurementSystem.metric, '1.22m²'),
      ]) {
        tape = inSystem(tape, system);
        expect(lastText(tape), text, reason: '$system');
      }
    });
  });

  group('a typed pitch keeps them in the spelling it was typed in', () {
    Tape pitchOf(String keys, String key) => land(press(keys), key);

    test('degrees, and not as a grade', () {
      final degrees = pitchOf(
        '[Pitch] 3 0 . 1 2 5',
        DeterministicRules.pitchDegreesKey,
      );
      expect(lastText(degrees), '30.125°');
      final grade = press('cycle', on: degrees);
      expect(lastText(grade), '58.03%');
      expect(lastText(press('cycle cycle', on: grade)), '30.125°');
    });

    test('degrees, when another spelling of the pitch is taken', () {
      final degrees = pitchOf(
        '[Pitch] 3 0 . 1 2 5',
        DeterministicRules.pitchDegreesKey,
      );
      final grade = changed(
        degrees.landAnswer(
          DeterministicRules.pitchGradeKey,
          const Angle(30.125).spelledAs(AngleSpelling.grade),
        ),
        'the grade',
      );
      expect(lastText(grade), '58.03%');
      expect(lastText(press('cycle cycle', on: grade)), '30.125°');
    });

    test('a slope in percent, and not in degrees', () {
      final degrees = pitchOf(
        '[Slope] 4 7 . 2 5 5',
        DeterministicRules.pitchDegreesKey,
      );
      expect(lastText(degrees), '25.29°');
      expect(lastText(press('cycle', on: degrees)), '47.255%');
    });

    test('the one it was typed in, after the angle drawer', () {
      for (final (keys, degrees, first, firstText) in [
        ('[Slope] 7 2 . 9 4 1 6 7', '36.11°', 'cycle', '72.94167%'),
        ('[Pitch] 6 . 1 2 5 in', '27.04°', 'cycle cycle', '6-1/8in/12in'),
      ]) {
        final typed = pitchOf(keys, DeterministicRules.pitchDegreesKey);
        expect(lastText(typed), degrees, reason: keys);
        final pitch = typed.chips.last as ResultChip;
        final recalled = changed(
          press('[Pitch]').recall(
            const AngleMemory()
                .filedAnswer(
                  pitch.value as Angle,
                  formatter: const Tape().formatter,
                  typed: pitch.typed,
                )
                .remembered
                .single,
          ),
          'the recall',
        );
        final again = land(recalled, DeterministicRules.pitchDegreesKey);
        expect(lastText(again), degrees, reason: '$keys recalled');
        expect(lastText(press(first, on: again)), firstText, reason: keys);
      }
    });

    test('a rise in 12 inches, and not in degrees', () {
      final rise = pitchOf(
        '[Pitch] 7 . 1 2 5 in',
        DeterministicRules.pitchRiseKey,
      );
      expect(rise.chips.last.typed.homeSpelling, AngleSpelling.risePerFoot);
      expect(lastText(press('cycle', on: rise)), '30.70°');
    });
  });

  test('a value whose last number still needs its unit gives none', () {
    final tape = press('[Length] 1 . 1 2 5 m [Width] 1 m [Length] 2');
    expect(answerText(tape, DeterministicRules.areaKey), '1.125m²');
  });

  test('a pitch worked out from a rise and a run keeps them in every '
      'spelling', () {
    final pitch = land(
      press('[Rise] 1 . 1 2 5 m [Run] 3 m'),
      DeterministicRules.pitchDegreesKey,
    );
    expect(pitch.chips.last.typed, TypedDecimals(3));
    expect(press('cycle', on: pitch).chips.last.typed, TypedDecimals(3));
  });
}
