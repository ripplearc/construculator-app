import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = Tape(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );
  const formatter = QuantityFormatter();
  const rules = DeterministicRules();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    '÷' => tape.pressOperator(Operator.divide),
    'pill' => tape.cyclePitchSpelling(),
    'ft' => tape.pressUnit(Unit.foot, holdsLengthOnly: true),
    'in' => tape.pressUnit(Unit.inch, holdsLengthOnly: true),
    '×' => tape.pressOperator(Operator.multiply),
    '/' => tape.typeFraction(),
    '=' => tape.pressEquals(),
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

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final entry) => '${key ?? ''}${entry.text}',
        ResultChip(:final key, :final value) =>
          '$key ${formatter.format(value)}',
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  String lastResult(Tape tape) => texts(tape).last;

  List<String> strip(Tape tape) => [
    for (final answer in rules.answersFor(tape.namedValues))
      '${answer.key}: ${formatter.format(answer.value)}',
  ];

  group('Pitch and slope grammar (F3)', () {
    group('[Pitch] asks, then cycles (walkthrough 17.2)', () {
      test('S39: Rise 8ft over Run 6ft lands 16in/12in, and each press '
          'cycles without recomputing', () {
        var tape = press(const Tape(), '[Rise] 8 ft [Run] 6 ft');
        expect(strip(tape).first, 'Pitch-rise per 12in run: 16in/12in');
        tape = press(tape, '[Pitch]');
        expect(texts(tape), [
          'Rise8ft',
          'Run6ft',
          'Pitch-rise per 12in run 16in/12in',
        ]);
        expect(tape.active, isNull);
        tape = press(tape, 'pill');
        expect(lastResult(tape), 'Pitch-degrees 53.13°');
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-grade 133.33%');
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-rise per 12in run 16in/12in');
        expect(tape.chips, hasLength(3), reason: 'one ratio, three spellings');
      });

      test('row 255: a tap on another pitch reading on the strip rewrites the '
          'pitch answer, as Pitch does, and adds no chip (Section 8)', () {
        Answer offered(Tape tape, String key) => rules
            .answersFor(tape.namedValues)
            .firstWhere((answer) => answer.key == key);
        Tape landed(Tape tape, String key) {
          final answer = offered(tape, key);
          return changed(tape.landAnswer(answer.key, answer.value));
        }

        final answered = press(const Tape(), '[Rise] 8 ft [Run] 6 ft [Pitch]');
        var tape = landed(answered, DeterministicRules.pitchDegreesKey);
        expect(texts(tape), ['Rise8ft', 'Run6ft', 'Pitch-degrees 53.13°']);
        tape = landed(tape, DeterministicRules.pitchGradeKey);
        expect(texts(tape), ['Rise8ft', 'Run6ft', 'Pitch-grade 133.33%']);

        final diagonal = landed(tape, 'Diagonal');
        expect(
          texts(diagonal),
          ['Rise8ft', 'Run6ft', 'Pitch-grade 133.33%', 'Diagonal 10ft'],
          reason: 'only a pitch reading rewrites the pitch answer',
        );
        final afterAnArc = landed(
          landed(press(const Tape(), '[Rise] 8 ft [Run] 6 ft'), 'Arc angle'),
          DeterministicRules.pitchDegreesKey,
        );
        expect(texts(afterAnArc), [
          'Rise8ft',
          'Run6ft',
          'Arc angle 277.78°',
          'Pitch-degrees 53.13°',
        ], reason: 'an angle that is no pitch answer is kept');
      });

      test('S42: a slope entry gets the same ask-then-cycle duty', () {
        var tape = press(const Tape(), '[Slope] 7');
        expect(strip(tape), [
          'Pitch-rise per 12in run: 13/16in/12in',
          'Pitch-degrees: 4.00°',
        ]);
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-rise per 12in run 13/16in/12in');
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-degrees 4.00°');
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-grade 7%');
      });

      test('S84: a bare number into [Pitch] is degrees, and [Pitch] asks the '
          'trade form, then cycles back to what was typed', () {
        var tape = press(const Tape(), '[Pitch] 2 6 . 5 7');
        expect(strip(tape), [
          'Pitch-degrees: 26.57°',
          'Pitch-rise per 12in run: 6in/12in',
          'Pitch-grade: 50.01%',
        ]);
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-rise per 12in run 6in/12in');
        tape = press(tape, '[Pitch]');
        expect(lastResult(tape), 'Pitch-degrees 26.57°');
      });

      test('with nothing to ask, [Pitch] opens a chip as any key does', () {
        expect(texts(press(const Tape(), '[Pitch]')), ['Pitch']);
        expect(texts(press(const Tape(), '[Width] 8 ft [Pitch]')), [
          'Width8ft',
          'Pitch',
        ]);
        expect(
          texts(press(const Tape(), '3 8 SIN [Pitch]')),
          ['Sine38', 'Sine 0.615661', 'Pitch'],
          reason: 'a finished trig lookup holds no pitch to ask for',
        );
      });

      test('an angle answer that is not a pitch is neither cycled nor asked '
          'for', () {
        final roof = press(const Tape(), '1 2 ÷ 2 3 ATAN');
        expect(lastResult(roof), 'Arctangent 27.55°');
        expect(texts(press(roof, '[Pitch]')).last, 'Pitch');
        expect(
          roof.cyclePitchSpelling(),
          const TapeRefused(TapeRefusal.noPitchToCycle),
        );
        final polygon = press(const Tape(), '[Diameter] 1 2 ft [Sides] 6');
        expect(strip(polygon), contains('Corner angle: 120.00°'));
        expect(texts(press(polygon, '[Pitch]')), [
          'Diameter12ft',
          'Sides6',
          'Pitch',
        ]);
      });

      test('an unfinished value is refused before the pitch is asked', () {
        expect(
          press(const Tape(), '[Rise] 8 ft [Run] 6').pressFunctionKey(
            PlainNumberKeys.pitch,
            keyWantsUnit: false,
            readsDegrees: true,
          ),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });

      test('the pill is refused when the tape does not end on a pitch', () {
        expect(
          const Tape().cyclePitchSpelling(),
          const TapeRefused(TapeRefusal.noPitchToCycle),
        );
        expect(
          press(const Tape(), '3 8 SIN').cyclePitchSpelling(),
          const TapeRefused(TapeRefusal.noPitchToCycle),
        );
        expect(
          press(const Tape(), '[Rise] 8 ft [Run] 6 ft').cyclePitchSpelling(),
          const TapeRefused(TapeRefusal.noPitchToCycle),
        );
      });

      test('S117: [Rise] after a finished pitch recomputes that triangle', () {
        final pitch = press(const Tape(), '[Rise] 8 ft [Run] 6 ft [Pitch]');
        expect(lastResult(pitch), 'Pitch-rise per 12in run 16in/12in');
        final again = press(pitch, '[Rise] 4 ft');
        expect(strip(again).first, 'Pitch-rise per 12in run: 8in/12in');
        expect(strip(again)[1], 'Pitch-degrees: 33.69°');
      });
    });

    group('the rise per 12in of run is a fraction of an inch (Q31)', () {
      test('S157: 7% reads 13/16in/12in, 47.25% reads 5-11/16in/12in, a '
          'whole rise stays plain', () {
        expect(
          strip(press(const Tape(), '[Slope] 7')).first,
          'Pitch-rise per 12in run: 13/16in/12in',
        );
        expect(
          strip(press(const Tape(), '[Slope] 4 7 . 2 5')).first,
          'Pitch-rise per 12in run: 5-11/16in/12in',
        );
        expect(
          strip(press(const Tape(), '[Rise] 6 ft [Run] 1 2 ft')).first,
          'Pitch-rise per 12in run: 6in/12in',
        );
      });

      test('S157: at the 1/4 setting a 7% grade reads 3/4in/12in', () {
        const quarter = CalculatorPreferences(
          fractionResolution: FractionResolution.quarter,
        );
        final tape = press(const Tape(preferences: quarter), '[Slope] 7');
        expect(
          tape.formatter.format(rules.answersFor(tape.namedValues).first.value),
          '3/4in/12in',
        );
      });

      test('Section 6: a tie rounds half up, and a negative tie away from '
          'zero, so 4.875in reads 5in/12in at the 1/4 setting', () {
        const quarter = QuantityFormatter(
          preferences: CalculatorPreferences(
            fractionResolution: FractionResolution.quarter,
          ),
        );
        expect(quarter.format(Angle.ofRisePerFoot(4.875)), '5in/12in');
        expect(quarter.format(Angle.ofRisePerFoot(-4.875)), '-5in/12in');
        expect(quarter.format(Angle.ofRisePerFoot(4.625)), '4-3/4in/12in');
        expect(
          const QuantityFormatter().format(Angle.ofRisePerFoot(4.875)),
          '4-7/8in/12in',
          reason: 'no tie at the 1/16 setting',
        );
        final typed = press(
          const Tape(
            preferences: CalculatorPreferences(
              fractionResolution: FractionResolution.quarter,
            ),
          ),
          '[Pitch] 4 . 8 7 5 in',
        );
        expect(
          typed.formatter.format(rules.answersFor(typed.namedValues)[1].value),
          '5in/12in',
        );
      });

      test('S88: a bare 6 is a near-flat 1-1/4in/12in roof', () {
        expect(
          strip(press(metric, '[Pitch] 6'))[1],
          'Pitch-rise per 12in run: 1-1/4in/12in',
        );
      });
    });

    group('a fraction over 12 under Pitch is rise in 12 (rule 4.10)', () {
      test('[Pitch] 6/12 reads 6in/12in, 26.57°, with no unit key', () {
        final roof = press(const Tape(), '[Pitch] 6 / 1 2');
        expect(strip(roof), [
          'Pitch-degrees: 26.57°',
          'Pitch-rise per 12in run: 6in/12in',
          'Pitch-grade: 50%',
        ]);
        expect(
          roof.active!.value(const QuantityParser()),
          Angle.ofRisePerFoot(6),
        );
        expect(lastResult(press(roof, '× 2 =')), 'Calc 53.13°');
        expect(roof.active!.typedAngle, isNull, reason: 'not degrees');
        expect(roof.readAsOffer, isNull);
      });

      test('[Pitch] 6/12 then [Inch] is the same rise in 12, 6in/12in, never '
          '6/12in/12in or half an inch of rise (CA-1541)', () {
        final roof = press(const Tape(), '[Pitch] 6 / 1 2 in');
        expect(strip(roof), [
          'Pitch-degrees: 26.57°',
          'Pitch-rise per 12in run: 6in/12in',
          'Pitch-grade: 50%',
        ]);
        expect(
          roof.active!.value(const QuantityParser()),
          Angle.ofRisePerFoot(6),
        );
        expect(roof.active!.readsRiseInTwelve, isTrue);
        expect(roof.readAsOffer, isNull);
        expect(lastResult(press(roof, '× 2 =')), 'Calc 53.13°');
        expect(
          strip(press(const Tape(), '[Pitch] 1 8 / 1 2 in'))[1],
          'Pitch-rise per 12in run: 18in/12in',
          reason: 'a rise over 12in is still in 12',
        );
        final bare = press(const Tape(), '[Pitch] 6 / 1 2');
        expect(bare.active!.readsRiseInTwelve, isTrue);
        expect(
          press(const Tape(), '[Pitch] 1 / 4 in').active!.readsRiseInTwelve,
          isFalse,
          reason: 'a quarter inch is not a rise in 12',
        );
        expect(
          press(const Tape(), '[Pitch] 6 / 1 2 ft').active!.readsRiseInTwelve,
          isFalse,
          reason: 'half a foot of rise is a length, not a rise in 12',
        );
        expect(
          press(const Tape(), 'SIN 6 / 1 2').active!.readsRiseInTwelve,
          isFalse,
          reason: 'only Pitch reads a fraction over 12',
        );
      });

      test('[Pitch] 6/12 [Inch] then [Inch] again is refused as [Pitch] 6 '
          '[Inch] [Inch] is: Pitch keeps the length, never a silent no '
          '(Section 5, "at any time under Pitch"; row 456; CA-1541)', () {
        const keepsLength = TapeUnitRefused(
          UnitKeyRefused(UnitKeyRefusal.keepsLength),
        );
        final roof = press(const Tape(), '[Pitch] 6 / 1 2 in');
        expect(pressKey(roof, 'in'), keepsLength);
        expect(
          pressKey(press(const Tape(), '[Pitch] 6 in'), 'in'),
          keepsLength,
        );
        expect(
          pressKey(press(const Tape(), '[Pitch] 1 2 / 1 2 in'), 'in'),
          keepsLength,
        );
      });

      test('any other fraction keeps its usual reading and needs its unit', () {
        final sixteenths = press(const Tape(), '[Pitch] 7 / 1 6');
        expect(strip(sixteenths), isEmpty);
        expect(
          sixteenths.pressEquals(),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
        expect(
          strip(press(const Tape(), '[Pitch] 1 / 4 in'))[1],
          'Pitch-rise per 12in run: 1/4in/12in',
        );
        expect(
          strip(press(const Tape(), '[Pitch] 7 / 1 6 in'))[1],
          'Pitch-rise per 12in run: 7/16in/12in',
        );
        final sine = press(const Tape(), 'SIN 6 / 1 2');
        expect(sine.trigAnswer, isNull);
        expect(
          sine.pressEquals(),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
          reason: 'only Pitch reads a fraction over 12',
        );
      });
    });

    group('an out-of-range pitch says why (S89)', () {
      test('89° is steep but real; 899° cannot be a pitch', () {
        final steep = press(const Tape(), '[Pitch] 8 9');
        expect(strip(steep).first, 'Pitch-degrees: 89.00°');
        expect(rules.refusalFor(steep.namedValues), isNull);
        final wall = press(steep, '9');
        expect(strip(wall), isEmpty);
        expect(rules.refusalFor(wall.namedValues), RuleRefusal.pitchOutOfRange);
      });

      test('a flat pitch is real: alone it offers its spellings, with a Run '
          'or a Diag it answers Rise 0ft, with a Rise alone it has no run; '
          'below 0° it is out of range (Q57, 2026-10-15)', () {
        final flat = press(const Tape(), '[Pitch] 0');
        expect(rules.refusalFor(flat.namedValues), isNull);
        expect(strip(flat), [
          'Pitch-degrees: 0.00°',
          'Pitch-rise per 12in run: 0in/12in',
          'Pitch-grade: 0%',
        ]);
        final withRun = press(flat, '[Run] 1 0 ft');
        expect(rules.refusalFor(withRun.namedValues), isNull);
        expect(strip(withRun), ['Rise: 0ft', 'Diagonal: 10ft']);
        final withDiag = press(flat, '[Diag] 1 0 ft');
        expect(rules.refusalFor(withDiag.namedValues), isNull);
        expect(strip(withDiag), ['Rise: 0ft', 'Run: 10ft']);
        final withRise = press(flat, '[Rise] 1 0 ft');
        expect(
          rules.refusalFor(withRise.namedValues),
          RuleRefusal.flatPitchHasNoRun,
        );
        expect(strip(withRise), isEmpty);
        expect(
          rules.refusalFor(press(withRise, '[Run] 4 0 ft').namedValues),
          isNull,
          reason: 'Rise and Run solve the pitch themselves',
        );
        final withRiseAndDiag = press(withRise, '[Diag] 2 0 ft');
        expect(rules.refusalFor(withRiseAndDiag.namedValues), isNull);
        expect(strip(withRiseAndDiag), ['Rise: 0ft', 'Run: 20ft']);
        final steepWithRise = press(const Tape(), '[Pitch] 3 0 [Rise] 1 0 ft');
        expect(rules.refusalFor(steepWithRise.namedValues), isNull);
        expect(strip(steepWithRise).first, 'Run: 17.32ft');
        final flatSlope = press(const Tape(), '[Slope] 0');
        expect(
          rules.refusalFor(flatSlope.namedValues),
          RuleRefusal.slopeOutOfRange,
        );
        expect(strip(flatSlope), isEmpty, reason: 'a 0% grade is no pitch');
        expect(
          rules.refusalFor(
            press(const Tape(), '[Pitch] 0 in [Rise] 1 0 ft').namedValues,
          ),
          RuleRefusal.flatPitchHasNoRun,
        );
        expect(
          rules.refusalFor(press(const Tape(), '[Pitch] 0 in').namedValues),
          isNull,
        );
        expect(
          rules.refusalFor({'Pitch': const Angle(-1)}),
          RuleRefusal.pitchOutOfRange,
        );
        expect(
          rules.refusalFor({
            'Pitch': const Angle(-0.01),
            'Run': const Length(64, unit: Unit.inch),
          }),
          RuleRefusal.pitchOutOfRange,
        );
        expect(
          rules.refusalFor(press(const Tape(), '[Slope] 0').namedValues),
          RuleRefusal.slopeOutOfRange,
        );
        expect(
          rules.refusalFor(press(const Tape(), '[Slope] 7').namedValues),
          isNull,
        );
        expect(
          rules.refusalFor(press(const Tape(), '[Slope] 0 . 5').namedValues),
          isNull,
        );
        expect(rules.refusalFor(const {}), isNull);
      });

      test('row 339: a Sides count no regular polygon has is refused, a whole '
          'number of 3 or more is used (Section 1.8)', () {
        RuleRefusal? refusalOf(String keys) =>
            rules.refusalFor(press(const Tape(), keys).namedValues);

        expect(
          refusalOf('[Diameter] 1 2 ft [Sides] 6 . 5'),
          RuleRefusal.sidesNotWhole,
        );
        expect(
          refusalOf('[Diameter] 1 2 ft [Sides] 2'),
          RuleRefusal.sidesNotWhole,
        );
        expect(refusalOf('[Sides] 6 . 5'), RuleRefusal.sidesNotWhole);
        expect(refusalOf('[Diameter] 1 2 ft [Sides] 3'), isNull);
        expect(refusalOf('[Diameter] 1 2 ft [Sides] 6'), isNull);
        expect(refusalOf('[Diameter] 1 2 ft [Sides] 6 . 0'), isNull);
        expect(refusalOf('[Diameter] 1 2 ft [Sides]'), isNull);
      });

      test('the Sides refusal waits for the count to be finished: a 1 or a 2 '
          'still being typed is the start of 12 or 24, while a 0 or a '
          'decimal part is refused at once (Section 1.8, "Shown only once '
          'the entry is finished"; row 339)', () {
        RuleRefusal? whileTyped(String keys) => rules.refusalFor(
          press(const Tape(), keys).namedValues,
          sidesStillTyped: true,
        );

        expect(whileTyped('[Diameter] 1 2 ft [Sides] 1'), isNull);
        expect(whileTyped('[Diameter] 1 2 ft [Sides] 2'), isNull);
        expect(whileTyped('[Diameter] 1 2 ft [Sides] 1 2'), isNull);
        expect(
          whileTyped('[Diameter] 1 2 ft [Sides] 0'),
          RuleRefusal.sidesNotWhole,
        );
        expect(
          whileTyped('[Diameter] 1 2 ft [Sides] 6 . 5'),
          RuleRefusal.sidesNotWhole,
        );
        expect(
          whileTyped('[Diameter] 1 2 ft [Sides] 1 . 5'),
          RuleRefusal.sidesNotWhole,
        );
        expect(
          rules.refusalFor(
            press(const Tape(), '[Diameter] 1 2 ft [Sides] 1').namedValues,
          ),
          RuleRefusal.sidesNotWhole,
          reason: 'a count of 1 that is finished is refused',
        );
      });

      test('a second dimension on top of it does not bury the reason', () {
        final tape = press(const Tape(), '[Pitch] 9 5 [Diag] 2 2 ft');
        expect(strip(tape), isEmpty);
        expect(rules.refusalFor(tape.namedValues), RuleRefusal.pitchOutOfRange);
      });

      test('a pitch typed as a length is read before it is judged', () {
        final tape = press(const Tape(), '[Pitch] 9 5 in');
        expect(rules.refusalFor(tape.namedValues), isNull);
        expect(strip(tape).first, 'Pitch-degrees: 82.80°');
      });
    });

    group('one grammar for every bare number (S87, S117)', () {
      test('[Pitch] 30 × 2 is 60°, and an angle times a length is refused', () {
        expect(
          lastResult(press(const Tape(), '[Pitch] 3 0 × 2 =')),
          'Calc 60.00°',
        );
        expect(
          lastResult(press(const Tape(), '[Pitch] 3 0 × 2 ft =')),
          CalculationError.dimensionError.name,
        );
        expect(
          lastResult(press(const Tape(), '[Slope] 0 . 6 5 × 2 =')),
          'Calc 1.3',
          reason: '[Slope] is untouched: 0.65% is a grade, not an angle',
        );
      });

      test('a pitch is a ratio: it can never be raised to an area', () {
        final pitch = press(const Tape(), '[Pitch] 6 in');
        expect(
          pitch.pressUnit(Unit.inch, holdsLengthOnly: true),
          const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.keepsLength)),
        );
        expect(strip(pitch).first, 'Pitch-degrees: 26.57°');
      });

      test('a length into [Slope] is refused and the grade survives', () {
        final grade = press(const Tape(), '[Slope] 7');
        expect(
          grade.pressUnit(Unit.inch, takesAGrade: true),
          const TapeRefused(TapeRefusal.slopeTakesAGrade),
        );
        expect(strip(grade)[1], 'Pitch-degrees: 4.00°');
      });
    });
  });

  group('a pitch spelling past the limit reads Too large (CA-1201 B2)', () {
    const tooLarge = ErrorChip(CalculationError.outOfRange);

    test('the Pitch key lands Too large when the rise per 12in of run is '
        'past the limit, and every chip can still be written', () {
      final steep = press(
        const Tape(),
        '[Pitch] 8 9 . 9 9 9 9 9 9 9 9 9 9 9 9 [Pitch]',
      );
      expect(steep.chips.last, tooLarge);
      expect(texts(steep).last, CalculationError.outOfRange.name);
      expect(
        steep.pressFunctionKey(
          PlainNumberKeys.pitch,
          keyWantsUnit: false,
          readsDegrees: true,
        ),
        const TapeRefused(TapeRefusal.noPitchToCycle),
        reason: 'Pitch again stacks no second Too large chip; ⌫ is the way out',
      );
      final fromSides = press(
        const Tape(),
        '[Rise] 1 9 9 9 9 9 9 9 ft [Run] 1 in [Pitch]',
      );
      expect(fromSides.chips.last, tooLarge);
      expect(texts(fromSides).last, CalculationError.outOfRange.name);
      expect(
        lastResult(press(const Tape(), '[Pitch] 4 5 [Pitch]')),
        'Pitch-rise per 12in run 12in/12in',
        reason: 'a rise within the limit still lands',
      );
    });

    test('the pill lands Too large in place of a spelling past the limit, '
        'after the spellings within it have cycled', () {
      final rise = press(const Tape(), '[Pitch] 8 9 . 9 9 9 8 [Pitch]');
      expect(lastResult(rise), startsWith('Pitch-rise per 12in run '));
      final degrees = press(rise, 'pill');
      expect(lastResult(degrees), startsWith('Pitch-degrees '));
      final grade = press(degrees, 'pill');
      expect(grade.chips.last, tooLarge);
      expect(texts(grade).last, CalculationError.outOfRange.name);
      expect(
        grade.cyclePitchSpelling(),
        const TapeRefused(TapeRefusal.noPitchToCycle),
      );
      expect(
        lastResult(press(const Tape(), '[Pitch] 4 5 [Pitch] pill pill')),
        'Pitch-grade 100%',
        reason: 'a grade within the limit still lands',
      );
    });
  });

  group('CA-1643: a grade shows two decimals (number display rules, part '
      'N7)', () {
    test('rows 82, 86 and 87: a rise and a run read as a pitch, an angle and '
        'a grade', () {
      for (final (keys, texts) in const [
        (
          '[Rise] 3 ft [Run] 9 ft 1 0 in',
          [
            'Pitch-rise per 12in run: 3-11/16in/12in',
            'Pitch-degrees: 16.97°',
            'Pitch-grade: 30.51%',
          ],
        ),
        (
          '[Rise] 1 in [Run] 1 2 in',
          [
            'Pitch-rise per 12in run: 1in/12in',
            'Pitch-degrees: 4.76°',
            'Pitch-grade: 8.33%',
          ],
        ),
        (
          '[Rise] 1 / 8 in [Run] 1 ft',
          [
            'Pitch-rise per 12in run: 1/8in/12in',
            'Pitch-degrees: 0.60°',
            'Pitch-grade: 1.04%',
          ],
        ),
      ]) {
        expect(strip(press(const Tape(), keys)).take(3), texts, reason: keys);
      }
    });

    test('row 85: a slope of 6.25% reads 6.25% when the Pitch key comes to '
        'the grade', () {
      final tape = press(
        const Tape(),
        '[Slope] 6 . 2 5 [Pitch] [Pitch] [Pitch]',
      );
      expect(lastResult(tape), 'Pitch-grade 6.25%');
    });

    test('row 90: Pitch 9999999in is 89.9999°, not 90.00°', () {
      expect(
        strip(press(const Tape(), '[Pitch] 9 9 9 9 9 9 9 in')),
        contains('Pitch-degrees: 89.9999°'),
      );
    });
  });
}
