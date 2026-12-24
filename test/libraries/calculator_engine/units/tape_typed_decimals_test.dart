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
      expect(lastText(press('( 1 . 1 2 5 yd × 3 ) + 1 yd =')), '4.375yd');
      expect(lastText(press('1 yd + ( 1 . 1 2 5 yd × 3 ) =')), '4.375yd');
    });

    test('those of a percent count', () {
      expect(lastText(press('1 0 yd + 7 . 1 2 5 % =')), '10.713yd');
      expect(lastText(press('1 0 yd + 7 % =')), '10.7yd');
    });

    test('those behind a result the chain goes on from count', () {
      expect(lastText(press('1 . 1 2 5 yd × 3 = + 1 yd =')), '4.375yd');
      expect(
        lastText(press('1 . 1 2 5 yd × 3 = + 1 yd = + 1 yd =')),
        '5.375yd',
      );
    });

    test('those of a chain before the last one do not', () {
      expect(lastText(press('1 . 1 2 5 yd × 3 = 1 3 . 5 yd ÷ 4 =')), '3.38yd');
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

    test('when a trade key names it in a unit it is too large to show in', () {
      final named = press('2 0 . 1 2 5 m m mm [Drywal]');
      expect(lastText(press('m', on: named)), '20.125m²');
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
        leftOf('1 . 1 2 5 yd × 3 + 1 lbs'),
        TypedDecimals(3, unit: Unit.yard),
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

  group('an edit formats the results after it again', () {
    test('with more decimals and with fewer', () {
      final landed = press('1 3 . 5 yd ÷ 4 =');
      expect(lastText(landed), '3.38yd');
      final more = press('tap0 ⌫ 0 5 yd', on: landed);
      expect(lastText(more), '3.376yd');
      final fewer = press('⌫ ⌫ ⌫ yd', on: more);
      expect(lastText(fewer), '3.38yd');
    });
  });

  group('typed decimals leave alone', () {
    test('a fraction and a feet-inch result', () {
      expect(lastText(press('1 . 0 6 2 5 in + 1 / 2 in =')), '0ft 1-9/16in');
      expect(lastText(press('5 . 1 2 5 ft + 1 ft =')), '6ft 1-1/2in');
    });

    test('an entry with a fraction, which has none to give', () {
      expect(lastText(press('3 / 8 yd × 1 =')), '0.38yd');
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
        lastText(press('1 9 9 9 9 9 9 9 . 9 9 yd + 0 . 0 0 4 yd =')),
        CalculationError.outOfRange.name,
      );
      expect(
        lastText(press('1 9 9 9 9 9 9 9 . 9 9 yd × 1 =')),
        '19,999,999.99yd',
      );
    });

    test('in the unit the answer lands in', () {
      expect(
        lastText(press('1 0 0 ft × 1 0 0 ft × 5 3 9 9 9 . 9 9 9 9 8 3 8 ft =')),
        CalculationError.outOfRange.name,
      );
    });

    test('after an edit too', () {
      final landed = press('1 yd + 0 . 0 0 4 yd =');
      expect(lastText(landed), '1.004yd');
      final edited = press('tap0 ⌫ ⌫ 1 9 9 9 9 9 9 9 . 9 9 yd =', on: landed);
      expect(lastText(edited), CalculationError.outOfRange.name);
    });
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
