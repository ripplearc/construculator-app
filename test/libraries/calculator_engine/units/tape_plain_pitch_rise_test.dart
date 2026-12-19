import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const imperial = Tape();
  const metric = Tape(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );
  const parser = QuantityParser();
  const formatter = QuantityFormatter();
  const rules = DeterministicRules();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'pill' => tape.reInput(),
    '⌫' => tape.backspace(),
    'ft' => tape.pressUnit(Unit.foot, holdsLengthOnly: true),
    'in' => tape.pressUnit(Unit.inch, holdsLengthOnly: true),
    'lbs' => tape.pressUnit(Unit.pound, holdsLengthOnly: true),
    '+' => tape.pressOperator(Operator.add),
    '=' => tape.pressEquals(),
    'tap:0' => tape.tapChip(0),
    _ when key.startsWith('[') => tape.pressFunctionKey(
      key.substring(1, key.length - 1),
      keyWantsUnit: !PlainNumberKeys.all.contains(
        key.substring(1, key.length - 1),
      ),
      readsDegrees: key == '[${PlainNumberKeys.pitch}]',
    ),
    _ => tape.typeDigit(key),
  };

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(pressKey(current, key));
    }
    return current;
  }

  ValueChip pitchOf(Tape tape) => tape.chips.first as ValueChip;

  NumberReading? offeredReading(Tape tape) => switch (tape.readAsOffer) {
    ReadAsOffer(:final to) => to,
    null => null,
  };

  int? editedIndex(Tape tape) => switch (tape.editing) {
    (:final index, chip: _) => index,
    null => null,
  };

  Quantity? valueOf(Tape tape) => pitchOf(tape).value(parser);

  Quantity? typed(String digits, Unit unit) =>
      parser.parse([Token(digits: digits, unit: unit)]);

  List<String> strip(Tape tape) => [
    for (final answer in rules.answersFor(tape.namedValues))
      '${answer.key}: ${formatter.format(switch (answer.value) {
        final Length length => length.spelledIn(Unit.footInch),
        final other => other,
      })}',
  ];

  group('a plain Pitch number on an Imperial phone (product decision of 6 '
      'December 2026, CA-1541)', () {
    test('a plain number from 1 to 24 is inches of rise per 12in of run, '
        '1 and 24 included, decimals too', () {
      for (final (keys, rise) in const [
        ('[Pitch] 8', 8.0),
        ('[Pitch] 1', 1.0),
        ('[Pitch] 2 4', 24.0),
        ('[Pitch] 8 . 5', 8.5),
      ]) {
        final tape = press(imperial, keys);
        expect(valueOf(tape), Angle.ofRisePerFoot(rise), reason: keys);
        expect(pitchOf(tape).readsPlainNumberAsRise, isTrue, reason: keys);
      }
      expect(
        strip(press(imperial, '[Pitch] 8'))[1],
        'Pitch-rise per 12in run: 8in/12in',
      );
    });

    test('a plain number under 1 or over 24 keeps degrees, at the edges '
        'too', () {
      for (final (keys, degrees) in const [
        ('[Pitch] 2 5', 25.0),
        ('[Pitch] 0 . 5', 0.5),
        ('[Pitch] 0', 0.0),
        ('[Pitch] 0 . 9 9', 0.99),
        ('[Pitch] 2 4 . 0 1', 24.01),
        ('[Pitch] 1 9 9 9 9 9 9 9 . 9 9', 19999999.99),
      ]) {
        final tape = press(imperial, keys);
        expect(valueOf(tape), Angle(degrees), reason: keys);
        expect(pitchOf(tape).readsPlainNumberAsRise, isFalse, reason: keys);
      }
    });

    test('a Metric phone keeps degrees', () {
      final tape = press(metric, '[Pitch] 8');
      expect(valueOf(tape), const Angle(8));
      expect(pitchOf(tape).plainNumberReadsRise, isFalse);
    });

    test('a number with a length unit keeps its meaning, a point still '
        'open is not a rise yet, and a D:M:S spelling is an angle', () {
      expect(valueOf(press(imperial, '[Pitch] 8 ft')), typed('8', Unit.foot));
      expect(valueOf(press(imperial, '[Pitch] 8 in')), typed('8', Unit.inch));
      expect(
        pitchOf(press(imperial, '[Pitch] 8 .')).readsPlainNumberAsRise,
        isFalse,
      );
      expect(
        pitchOf(press(imperial, '[Pitch] 8 . 4 5 .')).readsPlainNumberAsRise,
        isFalse,
      );
      expect(
        pitchOf(
          press(imperial, '[Pitch] 8 . 4 5 . 3 0'),
        ).readsPlainNumberAsRise,
        isFalse,
      );
    });

    test('a weight is refused and the rise stays', () {
      final roof = press(imperial, '[Pitch] 5');
      expect(
        pressKey(roof, 'lbs'),
        const TapeEntryRefused(EntryRefusal.needsLength),
      );
      expect(valueOf(roof), Angle.ofRisePerFoot(5));
    });

    test('Inch on the rise is the same pitch, and Inch again is refused as '
        'on Pitch 8 Inch Inch (rows 456, 622)', () {
      final inch = press(imperial, '[Pitch] 8 in');
      expect(valueOf(inch), typed('8', Unit.inch));
      expect(switch (typed('8', Unit.inch)) {
        final Length rise => Angle.ofRise(rise).degrees,
        _ => double.nan,
      }, closeTo(Angle.ofRisePerFoot(8).degrees, 1e-9));
      expect(
        pressKey(inch, 'in'),
        const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.keepsLength)),
      );
    });

    test('Pitch 8 with Run 11ft 6in gives Rise 7ft 8in and the Diagonal at '
        'once', () {
      final roof = press(imperial, '[Pitch] 8 [Run] 1 1 ft 6 in');
      final answers = strip(roof);
      expect(answers, contains('Rise: 7ft 8in'));
      expect(
        answers.where((answer) => answer.startsWith('Diag')),
        hasLength(1),
      );
      expect(roof.readAsOffer, isNull, reason: 'the pill hides under Run');
    });

    test('the pill offers degrees first, then the rise again, and a lap '
        'never lands on the plain rise by mistake', () {
      var tape = press(imperial, '[Pitch] 8');
      expect(
        tape.readAsOffer,
        ReadAsOffer(
          chipIndex: 0,
          from: NumberReading.risePerFoot,
          to: NumberReading.degrees,
          next: EntryBuffer([const Token(digits: '8', typedAs: '8')]),
        ),
      );
      tape = press(tape, 'pill');
      expect(valueOf(tape), const Angle(8));
      expect(pitchOf(tape).readsPlainNumberAsRise, isFalse);
      expect(offeredReading(tape), NumberReading.risePerFoot);
      tape = press(tape, 'pill');
      expect(valueOf(tape), typed('8', Unit.inch));
      expect(offeredReading(tape), NumberReading.degrees);
      tape = press(tape, 'pill');
      expect(valueOf(tape), const Angle(8));
    });

    test('a decimal walks degrees and the rise and comes back to degrees, '
        'never D:M:S under Pitch (decision tree row 260) and never the '
        'plain rise', () {
      var tape = press(imperial, '[Pitch] 8 . 4 5 pill');
      expect(valueOf(tape), const Angle(8.45));
      tape = press(tape, 'pill');
      expect(valueOf(tape), typed('8.45', Unit.inch));
      tape = press(tape, 'pill');
      expect(valueOf(tape), const Angle(8.45));
      expect(pitchOf(tape).entry.isDegreesMinutesSeconds, isFalse);
      expect(pitchOf(tape).readsPlainNumberAsRise, isFalse);
    });

    test('a digit or ⌫ after "Use 8°" gives the number its default reading '
        'back', () {
      final picked = press(imperial, '[Pitch] 1 2 pill');
      expect(valueOf(picked), const Angle(12));
      expect(valueOf(press(picked, '⌫')), Angle.ofRisePerFoot(1));
      expect(valueOf(press(picked, '5')), const Angle(125));
      expect(
        valueOf(press(imperial, '[Pitch] 8 . 5 pill ⌫ 5')),
        Angle.ofRisePerFoot(8.5),
      );
    });

    test('a tap on the Pitch chip shows the pill again with the same offer, '
        'and taking it keeps the edit open and gives the 8° Rise', () {
      final roof = press(imperial, '[Pitch] 8 [Run] 1 1 ft 6 in');
      final reopened = press(roof, 'tap:0');
      expect(editedIndex(reopened), 0);
      expect(reopened.readAsOffer, press(imperial, '[Pitch] 8').readAsOffer);
      final degrees = press(reopened, 'pill');
      expect(editedIndex(degrees), 0);
      expect(degrees.chips, hasLength(2));
      expect(valueOf(degrees), const Angle(8));
      expect(strip(degrees), contains('Rise: 1ft 7-3/8in'));
      expect(offeredReading(degrees), NumberReading.risePerFoot);
    });

    test('a reopened chip on a Metric phone, or a recalled angle, offers '
        'nothing', () {
      expect(press(metric, '[Pitch] 8 [Run] 4 ft tap:0').readAsOffer, isNull);
      expect(
        press(imperial, '[Length] 2 ft [Width] 3 ft tap:0').readAsOffer,
        isNull,
      );
      final recalled = changed(
        press(imperial, '[Pitch]').recall(
          const RememberedAngle(
            entry: EntryBuffer([Token(digits: '8.13')]),
            value: Angle(8.13),
          ),
        ),
      );
      expect(pitchOf(recalled).readsPlainNumberAsRise, isFalse);
      expect(valueOf(recalled), const Angle(8.13));
      expect(press(recalled, '+ 2 tap:0').readAsOffer, isNull);
    });

    test('a reopened Imperial Pitch chip that is not a plain 1 to 24 offers '
        'nothing', () {
      expect(
        press(imperial, '[Pitch] 0 . 5 [Run] 4 ft tap:0').readAsOffer,
        isNull,
      );
      expect(
        press(imperial, '[Pitch] 6 in [Run] 4 ft tap:0').readAsOffer,
        isNull,
      );
      expect(
        press(imperial, '[Pitch] 2 5 [Run] 4 ft tap:0').readAsOffer,
        isNull,
      );
      expect(
        press(imperial, '[Pitch] 2 4 . 5 [Run] 4 ft tap:0').readAsOffer,
        isNull,
      );
      expect(
        press(imperial, '[Pitch] 3 0 . 4 5 . [Run] 4 ft tap:0').readAsOffer,
        isNull,
        reason: 'a D:M:S opened by a second point past 24 has no way back',
      );
    });

    test('a reopened Pitch 1 or 24 on an Imperial phone offers degrees', () {
      expect(
        offeredReading(press(imperial, '[Pitch] 1 [Run] 4 ft tap:0')),
        NumberReading.degrees,
      );
      expect(
        offeredReading(press(imperial, '[Pitch] 2 4 [Run] 4 ft tap:0')),
        NumberReading.degrees,
      );
    });

    test(
      'a reopened Pitch chip the pill re-read still offers the way back',
      () {
        final degrees = press(imperial, '[Pitch] 8 pill [Run] 4 ft tap:0');
        expect(offeredReading(degrees), NumberReading.risePerFoot);
        final rise = press(imperial, '[Pitch] 8 pill pill [Run] 4 ft tap:0');
        expect(offeredReading(rise), NumberReading.degrees);
      },
    );

    test('only Pitch reads a plain number as a rise, also when an empty '
        'chip is renamed to it', () {
      expect(valueOf(press(imperial, '[Slope] 8')), const Scalar(8));
      expect(valueOf(press(imperial, '[Sides] 8')), const Scalar(8));
      expect(
        valueOf(press(imperial, '[Length] [Pitch] 8')),
        Angle.ofRisePerFoot(8),
      );
      expect(valueOf(press(metric, '[Length] [Pitch] 8')), const Angle(8));
    });

    test('the System of units switched with Pitch on screen keeps what was '
        'typed (rule 4.14), and the next Pitch follows the new setting', () {
      final typed = press(imperial, '[Pitch] 8');
      final switched = typed.withPreferences(
        const CalculatorPreferences(system: MeasurementSystem.metric),
      );
      expect(valueOf(switched), Angle.ofRisePerFoot(8));
      final next = press(switched, '+ [Pitch] 8');
      expect((next.chips.last as ValueChip).value(parser), const Angle(8));
    });

    test('the angle drawer files the rise as the degrees it is worth, in '
        'the rise spelling (rule 4.16)', () {
      final filed = pitchOf(press(imperial, '[Pitch] 8')).filedAngle(parser);
      expect(filed, Angle.ofRisePerFoot(8));
      expect(
        filed,
        isA<Angle>().having(
          (angle) => angle.spelling,
          'spelling',
          AngleSpelling.risePerFoot,
        ),
      );
    });
  });
}
