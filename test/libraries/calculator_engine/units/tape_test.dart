import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = Tape(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );
  const parser = QuantityParser();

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
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'm' => current.pressUnit(Unit.metre),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '=' => current.pressEquals(),
        '/' => current.typeFraction(),
        '⌫' => current.backspace(),
        '(' => current.pressBracket(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: !PlainNumberKeys.all.contains(
            key.substring(1, key.length - 1),
          ),
          readsDegrees: key == '[${PlainNumberKeys.pitch}]',
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  Quantity activeValueOf(Tape tape) => switch (tape.active) {
    final chip? => switch (chip.value(tape.parser)) {
      final value? => value,
      null => throw StateError('the active chip holds no value'),
    },
    null => throw StateError('the tape has no active chip'),
  };

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final entry) => '${key ?? ''}${entry.text}',
        ResultChip(:final key) => key,
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  const longTon = CalculatorPreferences(tonDefinition: TonDefinition.longTon);

  group('Tape', () {
    group('the entry order: function key, digits, unit', () {
      test(
        '[Length] 22 [Feet] makes Length 22ft, active until the next key',
        () {
          final tape = press(const Tape(), '[Length] 2 2 ft');
          expect(texts(tape), ['Length22ft']);
          expect(tape.active, isNotNull);
          expect(
            tape.active!.value(parser),
            const Length(16896, unit: Unit.foot),
          );
        },
      );

      test('a bare 8ft on its own is an unnamed chip', () {
        final tape = press(const Tape(), '8 ft');
        expect(texts(tape), ['8ft']);
        expect(tape.active!.key, isNull);
      });

      test('a function key seals the active chip and opens the next', () {
        final tape = press(const Tape(), '[Length] 2 2 ft [Width] 1 8 ft 8 in');
        expect(texts(tape), ['Length22ft', 'Width18ft 8in']);
        final first = tape.chips.first as ValueChip;
        expect(first.isActive, isFalse);
        expect(tape.active!.key, 'Width');
      });

      test('a function key on an empty active chip renames it', () {
        final tape = press(const Tape(), '[Length] [Width]');
        expect(texts(tape), ['Width']);
      });

      test('a bare number seals as a value when a function key follows', () {
        final tape = press(const Tape(), '7 8 [Length]');
        expect(texts(tape), ['78', 'Length']);
        final bare = tape.chips.first as ValueChip;
        expect(bare.value(parser), const Scalar(78));
      });

      test('a number with no unit cannot be left: finish this value first', () {
        final tape = press(const Tape(), '[Length] 1 8 ft 8');
        expect(
          tape.pressFunctionKey('Width'),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(
          press(const Tape(), '7 / 1 6').pressFunctionKey('Width'),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
      });

      test('Length 18 then [Width] is refused the same way (Appendix D)', () {
        final tape = press(const Tape(), '[Length] 1 8');
        expect(
          tape.pressFunctionKey('Width'),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(tape.active!.isReadable, isFalse);
        expect(tape.active!.value(parser), isNull);
      });

      test(
        'a bare number under Pitch, Slope or Sides seals and has a value',
        () {
          const values = {
            PlainNumberKeys.pitch: Angle(6),
            PlainNumberKeys.slope: Scalar(6),
            PlainNumberKeys.sides: Scalar(6),
          };
          expect(values.keys.toSet(), PlainNumberKeys.all);
          for (final MapEntry(:key, value: expected) in values.entries) {
            final tape = press(metric, '[$key] 6');
            expect(tape.active!.isReadable, isTrue, reason: key);
            expect(tape.active!.value(parser), expected, reason: key);
            expect(texts(press(tape, '[Run]')), [
              '${key}6',
              'Run',
            ], reason: key);
            expect(tape.namedValues, {key: expected}, reason: key);
          }
          final grade = press(metric, '[Slope] 0 . 6 5');
          expect(grade.active!.value(parser), const Scalar(0.65));
          expect(texts(press(grade, '+')), ['Slope0.65', '']);
        },
      );

      test('a bare number under Pitch is degrees in a chain (rule 4.10)', () {
        final sum = press(const Tape(), '[Pitch] 3 0 + 1 5 =');
        expect(sum.chips.last, const ResultChip(key: 'Calc', value: Angle(45)));

        final product = press(const Tape(), '[Pitch] 3 0 × 2 ft =');
        expect(
          product.chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
      });

      test('an empty chip renamed to a plain-number key takes its rule', () {
        final tape = press(const Tape(), '[Length] [Sides] 6');
        expect(texts(tape), ['Sides6']);
        expect(tape.active!.value(parser), const Scalar(6));
        expect(press(tape, '[Diameter]').chips.length, 2);

        final pitch = press(metric, '[Length] [Pitch] 6');
        expect(pitch.active!.value(parser), const Angle(6));
        expect(
          press(const Tape(), '[Length] [Pitch] 8').active!.value(parser),
          Angle.ofRisePerFoot(8),
          reason: 'on an Imperial phone the renamed chip reads 8in/12in',
        );
      });

      test('a plain-number key still wants a finished fraction', () {
        final tape = press(const Tape(), '[Pitch] 7 / 1 6');
        expect(
          tape.pressFunctionKey('Run'),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
      });

      test('Slope takes a % grade, so every unit under it is '
          'refused, a weight and board feet included, and the number stays '
          'typed (rule 4.10; Section 5.4)', () {
        final slope = press(const Tape(), '[Slope] 6');
        for (final unit in [
          Unit.foot,
          Unit.inch,
          Unit.metre,
          Unit.pound,
          Unit.boardFoot,
        ]) {
          expect(
            slope.pressUnit(unit, takesAGrade: true),
            const TapeRefused(TapeRefusal.slopeTakesAGrade),
            reason: unit.name,
          );
        }
        expect(texts(changed(slope.pressUnit(Unit.foot))), ['Slope6ft']);
      });

      test('Pitch takes a length as rise per 12in of run, Sides a unit', () {
        final pitch = press(const Tape(), '[Pitch] 8');
        final inches = changed(pitch.pressUnit(Unit.inch));
        expect(texts(inches), ['Pitch8in']);
        expect(
          inches.active!.value(parser),
          const Length(8 * Length.ticksPerInch, unit: Unit.inch),
        );
        final feet = changed(pitch.pressUnit(Unit.foot));
        expect(texts(feet), ['Pitch8ft']);
        expect(
          feet.active!.value(parser),
          const Length(8 * 12 * Length.ticksPerInch, unit: Unit.foot),
        );

        expect(texts(press(const Tape(), '[Sides] 6 ft')), ['Sides6ft']);
      });

      test(
        'a digit after a value ⌫ reopened goes on with its compound, so '
        'the part wants the unit below (Section 6; decision tree row 101)',
        () {
          final tape = press(const Tape(), '[Length] 1 2 ft [Width] 1 0 ft');
          final sealed = changed(tape.pressFunctionKey('Height'));
          final reopened = press(changed(sealed.backspace()), '8');
          expect(texts(reopened), ['Length12ft', 'Width10ft 8']);
          expect(
            reopened.pressUnit(Unit.foot),
            const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
          );
          expect(texts(press(reopened, 'in')), ['Length12ft', 'Width10ft 8in']);
        },
      );

      test('a digit after a sealed last value goes on with it, as ⌫ '
          'reopens it (review of #879, 18 December)', () {
        const sealed = Tape(
          chips: [
            ValueChip(
              entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
              isActive: false,
            ),
          ],
        );
        expect(texts(press(sealed, '5')), ['22ft 5']);
      });
    });

    group('unit keys on the active chip', () {
      test('close the open number and convert the finished one', () {
        final tape = press(const Tape(), '[Length] 2 2 ft in');
        expect(texts(tape), ['Length264in']);
        expect(tape.active!.exactValue, const Length(16896, unit: Unit.inch));
      });

      test('walkthrough 14.3: 18ft 8in → in → ft → yd keeps the ticks', () {
        var tape = press(const Tape(), '[Width] 1 8 ft 8 in');
        final steps = <String>[];
        for (final unit in [Unit.inch, Unit.foot, Unit.yard]) {
          tape = changed(tape.pressUnit(unit));
          steps.add(tape.active!.entry.text);
          expect(
            tape.active!.value(parser),
            isA<Length>().having((l) => l.ticks, 'ticks', 14336),
          );
        }
        expect(steps, ['224in', '18ft 8in', '6.222yd']);
      });

      test('5.9999999 [Feet] [Feet] reads 6ft 0in, never 5ft 12in, and the '
          'chip is still worth 5.9999999ft (CA-1364)', () {
        final tape = press(const Tape(), '5 . 9 9 9 9 9 9 9 ft ft');
        expect(texts(tape), ['6ft 0in']);
        expect(
          tape.active!.value(parser),
          isA<Length>().having(
            (l) => l.inches,
            'inches',
            const Rational(719999988, 10000000),
          ),
        );
      });

      test('the same key again raises, and a fourth press is refused', () {
        var tape = press(const Tape(), '2 in in in');
        expect(tape.active!.entry.text, '2in³');
        expect(tape.active!.value(parser), isA<Volume>());
        final refused = tape.pressUnit(Unit.inch);
        expect(refused, isA<TapeUnitRefused>());
        expect(
          (refused as TapeUnitRefused).refusal.reason,
          UnitKeyRefusal.stopsAtCubic,
        );
        tape = changed(tape.backspace());
        expect(tape.active!.entry.text, '2in²');
      });

      test(
        'a cubic value never becomes a compound: 45in starts its own chip',
        () {
          final tape = press(const Tape(), '2 5 1 1 ft ft ft 4 5 in');
          expect(texts(tape), ['2511ft³', '45in']);
          expect((tape.chips.first as ValueChip).isActive, isFalse);
          expect(tape.active!.entry.text, '45in');
        },
      );

      test('a unit with nothing typed says type a number first', () {
        expect(
          const Tape().pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
        expect(
          press(const Tape(), '[Length]').pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
      });

      test('a unit on an empty chip says type a number first even with a '
          'result on the tape: the chip is open, so nothing is typed yet '
          '(Section 5.1; decision tree row 162)', () {
        final tape = const Tape()
            .append(const ResultChip(key: 'Calc', value: Scalar(1)))
            .append(const ValueChip(key: 'Width'));
        expect(
          tape.pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
        expect(
          press(const Tape(), '1 2 ft 5 ⌫ ⌫ ⌫ ⌫').pressUnit(Unit.inch),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
      });

      test('a unit straight after a result says units apply while typing', () {
        final tape = const Tape().append(
          const ResultChip(key: 'Calc', value: Scalar(156)),
        );
        expect(
          tape.pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.unitsApplyWhileTyping),
        );
      });

      test('a unit straight after a result with a unit converts it', () {
        const squareTicks = 72.0 * Length.ticksPerFoot * Length.ticksPerFoot;
        final tape = const Tape().append(
          const ResultChip(
            key: 'Calc',
            value: Area(squareTicks),
            operator: Operator.add,
          ),
        );
        final converted = changed(tape.pressUnit(Unit.yard));
        expect(
          converted.chips.single,
          const ResultChip(
            key: 'Calc',
            value: Area(squareTicks, unit: Unit.yard, firstMadeIn: Unit.foot),
            operator: Operator.add,
            isUnitTapped: true,
            readIn: Unit.yard,
          ),
        );
        expect(converted.active, isNull);
      });

      test(
        'a result keeps its dimension: Calc 10ft then [Feet] is refused',
        () {
          final tape = const Tape().append(
            const ResultChip(
              key: 'Calc',
              value: Length(7680, unit: Unit.foot),
            ),
          );
          expect(
            tape.pressUnit(Unit.foot),
            const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.keepsLength)),
          );
          expect(
            (tape.pressUnit(Unit.kilogram) as TapeUnitRefused).refusal.reason,
            UnitKeyRefusal.cannotConvert,
          );
        },
      );

      group('CA-1365: a unit key never carries a value above the limit', () {
        const tooLarge = TapeEntryRefused(EntryRefusal.tooLarge);

        test('converting a finished value up past 19,999,999.99 is refused '
            'and the value keeps its unit', () {
          final feet = press(const Tape(), '15000000 ft');
          expect(feet.pressUnit(Unit.inch), tooLarge);
          expect(texts(feet), ['15000000ft']);
          expect(
            press(const Tape(), '15000000 yd').pressUnit(Unit.foot),
            tooLarge,
          );
          expect(
            press(const Tape(), '19999999 yd').pressUnit(Unit.foot),
            tooLarge,
          );
          expect(texts(press(const Tape(), '6666666 yd ft')), ['19999998ft']);
          expect(
            press(const Tape(), '6666667 yd').pressUnit(Unit.foot),
            tooLarge,
          );
          expect(texts(press(const Tape(), '19999999 ft yd')), [
            '6666666.333yd',
          ]);
        });

        test('raising the dimension keeps the number, so it is never refused '
            'for its size', () {
          expect(texts(press(const Tape(), '15000000 ft ft ft')), [
            '15000000ft³',
          ]);
        });

        test('a named value and a cubed value converted up past the limit '
            'are refused the same way, and one within it converts', () {
          final named = press(const Tape(), '[Length] 15000000 ft');
          expect(named.pressUnit(Unit.inch), tooLarge);
          expect(texts(named), ['Length15000000ft']);
          final cubed = press(const Tape(), '12000 ft ft ft');
          expect(cubed.pressUnit(Unit.inch), tooLarge);
          expect(texts(cubed), ['12000ft³']);
          expect(texts(press(const Tape(), '11574 ft ft ft in')), [
            '19999872in³',
          ]);
          final justOver = press(const Tape(), '11575 ft ft ft');
          expect(justOver.pressUnit(Unit.inch), tooLarge);
          expect(texts(justOver), ['11575ft³']);
        });

        test('a carry on the unit key that would pass the limit is refused '
            'and the compound stays as typed', () {
          final open = press(const Tape(), '19999999 ft 13');
          expect(open.pressUnit(Unit.inch), tooLarge);
          expect(texts(open), ['19999999ft 13']);
          expect(texts(press(const Tape(), '19999999 ft 11 in')), [
            '19999999ft 11in',
          ]);
          expect(texts(press(const Tape(), '19999998 ft 13 in')), [
            '19999999ft 1in',
          ]);
        });

        test('inside a bracket the same unit key is refused the same way', () {
          final inner = press(const Tape(), '( 15000000 ft');
          expect(inner.pressUnit(Unit.inch), tooLarge);
          expect(inner.openBracket, isNotNull);
        });
      });

      test('a refusal from the number being typed is passed through', () {
        expect(
          press(const Tape(), '7 /').pressUnit(Unit.inch),
          const TapeEntryRefused(EntryRefusal.finishTheFraction),
        );
        expect(
          press(const Tape(), '5').pressUnit(Unit.pound, holdsLengthOnly: true),
          const TapeEntryRefused(EntryRefusal.needsLength),
        );
      });

      test('Width 18ft 8 [Lbs] is refused and the 8 stays typed (CA-1234)', () {
        final tail = press(const Tape(), '[Width] 1 8 ft 8');
        expect(
          tail.pressUnit(Unit.pound, holdsLengthOnly: true),
          const TapeEntryRefused(EntryRefusal.tailNeedsLength),
        );
        final finished = changed(
          tail.pressUnit(Unit.inch, holdsLengthOnly: true),
        );
        expect(texts(finished), ['Width18ft 8in']);
      });

      test('a unit key whose carry would push the '
          'number above the limit is refused, and the tape stays as typed', () {
        final typed = press(const Tape(), '1 9 9 9 9 9 9 9 ft 1 2');
        expect(
          typed.pressUnit(Unit.inch),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
        expect(texts(typed), ['19999999ft 12']);
        expect(
          press(const Tape(), '1 9 9 9 9 9 9 9 ft 2 4').pressUnit(Unit.inch),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
        expect(texts(press(const Tape(), '1 9 9 9 9 9 9 9 ft 1 1 in')), [
          '19999999ft 11in',
        ]);
        expect(texts(press(const Tape(), '1 9 9 9 9 9 9 8 ft 1 2 in')), [
          '19999999ft 0in',
        ]);
      });

      test('a first value that writes above the limit stays Too large '
          'through every step after it, and = lands the error chip', () {
        const tooLarge = ErrorChip(CalculationError.outOfRange);
        for (final keys in [
          '1 9 9 9 9 9 9 9 . 6 mm + 1 mm + 1 mm',
          '1 9 9 9 9 9 9 9 ft 1 1 . 9 9 in + 1 in + 1 in',
          '1 9 9 9 9 9 9 9 . 5 ft 1 2 in + 1 in',
        ]) {
          final chain = press(const Tape(), keys);
          expect(chain.runningTotal, isA<ChainFailed>(), reason: keys);
          expect(press(chain, '=').chips.last, tooLarge, reason: keys);
        }
      });

      test('a number typed at the limit is a value, not Too large, while '
          'the number it writes is under the limit, and a step that writes '
          'above it is Too large', () {
        final typed = press(const Tape(), '1 9 9 9 9 9 9 9 . 9 9 ft');
        expect(typed.runningTotal, isA<ChainValue>());
        expect(typed.pressEquals(), isA<TapeRefused>());
        final stepUp = press(const Tape(), '1 9 9 9 9 9 9 9 . 9 9 ft + 1 ft');
        expect(
          press(stepUp, '=').chips.last,
          const ErrorChip(CalculationError.outOfRange),
        );
      });

      test('R9 (review of 18 Nov, B13): Too large is decided by the number '
          'the screen writes (Section 5.3, doc edit #83): 19999999ft '
          '11.95in writes 19999999ft 11-15/16in and computes, while '
          '19999999.6mm and 19999999.99mm write 20,000,000mm, and '
          '19999999.99in writes 20,000,000in at 1/16in', () {
        const formatter = QuantityFormatter();
        final compound = press(const Tape(), '1 9 9 9 9 9 9 9 ft 1 1 . 9 5 in');
        expect(compound.runningTotal, isA<ChainValue>());
        final sum = press(compound, '+ 0 ft =');
        expect(sum.chips.last, isA<ResultChip>());
        final times = press(compound, '× 1 =');
        expect(
          formatter.format((times.chips.last as ResultChip).value),
          '19999999ft 11-15/16in',
        );
        for (final keys in [
          '1 9 9 9 9 9 9 9 . 6 mm',
          '1 9 9 9 9 9 9 9 . 9 9 mm',
          '1 9 9 9 9 9 9 9 . 9 9 in',
        ]) {
          expect(
            press(const Tape(), keys).runningTotal,
            isA<ChainFailed>().having(
              (failed) => failed.error,
              'error',
              CalculationError.outOfRange,
            ),
            reason: keys,
          );
        }
      });

      test('a carried compound part comes with a notice (CA-1234)', () {
        final tail = press(const Tape(), '[Width] 1 8 ft 1 3');
        final outcome = tail.pressUnit(Unit.inch, holdsLengthOnly: true);
        expect(outcome, isA<TapeChanged>());
        final carried = outcome as TapeChanged;
        expect(carried.notice, TapeNotice.carriedOver);
        expect(texts(carried.tape), ['Width19ft 1in']);
        expect(
          carried.tape.active!.value(parser),
          const Length(
            19 * Length.ticksPerFoot + Length.ticksPerInch,
            unit: Unit.footInch,
          ),
        );
      });

      test('under a key that takes a count every unit is '
          'refused, a weight and an area-raising second press included, '
          'and the number stays typed; inside a bracket too', () {
        final sides = press(const Tape(), '[Sides] 6');
        for (final unit in [Unit.foot, Unit.inch, Unit.pound, Unit.metre]) {
          expect(
            sides.pressUnit(unit, takesACount: true),
            const TapeRefused(TapeRefusal.sidesTakesACount),
            reason: unit.name,
          );
        }
        expect(
          press(const Tape(), '6').pressUnit(Unit.foot),
          isA<TapeChanged>(),
          reason: 'a bare number with no flag still takes the unit',
        );
        final inBracket = press(changed(const Tape().pressBracket()), '6');
        expect(
          inBracket.pressUnit(Unit.foot, takesACount: true),
          const TapeRefused(TapeRefusal.sidesTakesACount),
        );
      });

      test('a length-only key refuses the raise on its finished value', () {
        final tape = press(const Tape(), '[Width] 2 2 ft');
        final refused = tape.pressUnit(Unit.foot, holdsLengthOnly: true);
        expect(
          (refused as TapeUnitRefused).refusal.reason,
          UnitKeyRefusal.keepsLength,
        );
      });

      test('an entry the parser cannot read cannot be converted', () {
        const mixed = Tape(
          chips: [
            ValueChip(
              entry: EntryBuffer([
                Token(digits: '5', unit: Unit.pound),
                Token(digits: '3', unit: Unit.foot),
              ]),
            ),
          ],
        );
        expect(
          mixed.pressUnit(Unit.inch),
          const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.cannotConvert)),
        );
      });

      test('reads and re-spells a ton by the tape\'s one definition', () {
        final tape = press(const Tape(preferences: longTon), '2 2 4 0 lbs');
        expect(changed(tape.pressUnit(Unit.ton)).active!.entry.text, '1ton');
      });

      test('a ft-in conversion accepted from the strip reads as the strip '
          'chip wrote it and keeps the exact value (X33; rule 4.15)', () {
        Length footInchOffer(Tape tape) => const UnitConverter()
            .offersFor(activeValueOf(tape), system: tape.preferences.system)
            .whereType<Length>()
            .firstWhere((length) => length.unit == Unit.footInch);
        final metre = press(const Tape(), '1 m');
        final shown = footInchOffer(metre);
        expect(metre.formatter.format(shown), '3ft 3-3/8in');
        final accepted = changed(metre.acceptConversion(shown));
        expect(accepted.active!.entry.text, '3ft 3-3/8in');
        expect(
          (accepted.active!.value(accepted.parser)! as Length).inches,
          (metre.active!.value(metre.parser)! as Length).inches,
        );
        expect(
          changed(metre.pressUnit(Unit.footInch)).active!.entry.text,
          '3ft 3.37in',
          reason: 'the unit key alone keeps the speller\'s decimals',
        );
        final yards = press(const Tape(), '2 yd');
        expect(
          changed(
            yards.acceptConversion(footInchOffer(yards)),
          ).active!.entry.text,
          '6ft 0in',
        );
        final inches = press(const Tape(), '3 0 in');
        expect(
          changed(
            inches.acceptConversion(footInchOffer(inches)),
          ).active!.entry.text,
          '2ft 6in',
        );
      });

      test('every conversion accepted from the strip reads as the strip chip '
          'wrote it, a zero whole inch before a fraction included (decision '
          'tree row 201; walkthrough 21.2 step 18)', () {
        Quantity offerIn(Tape tape, Unit unit) => const UnitConverter()
            .offersFor(activeValueOf(tape), system: tape.preferences.system)
            .firstWhere(
              (offer) =>
                  switch (offer) {
                    Length(:final unit) ||
                    Area(:final unit) ||
                    Volume(:final unit) ||
                    Weight(:final unit) => unit,
                    Scalar() || Angle() || Money() => null,
                  } ==
                  unit,
            );
        Object amountOf(Quantity value) => switch (value) {
          Length(:final inches) => inches,
          Area(:final squareTicks) => squareTicks,
          Volume(:final cubicFeet) => cubicFeet,
          Weight(:final hundredthsOfPound) => hundredthsOfPound,
          Scalar() || Angle() || Money() => value,
        };
        String accepted(String keys, Unit unit) {
          final tape = press(const Tape(), keys);
          final shown = offerIn(tape, unit);
          final landed = changed(tape.acceptConversion(shown));
          expect(
            amountOf(landed.active!.value(landed.parser)!),
            amountOf(tape.active!.value(tape.parser)!),
            reason: 'the exact value stays beside the reading',
          );
          return '${tape.formatter.format(shown)} → '
              '${landed.active!.entry.text}';
        }

        expect(accepted('1 m', Unit.inch), '39-3/8in → 39-3/8in');
        expect(accepted('2 m', Unit.inch), '78-3/4in → 78-3/4in');
        expect(
          accepted('5 ft 7 in 1 / 2 in', Unit.inch),
          '67-1/2in → 67-1/2in',
        );
        expect(
          accepted('1 ft 1 1 in 6 3 / 6 4 in', Unit.inch),
          '24in → 24in',
          reason: 'a fraction that rounds to a whole inch carries up',
        );
        expect(
          accepted('[Width] 7 / 1 6 in', Unit.footInch),
          '0ft 0-7/16in → 0ft 0-7/16in',
        );
        expect(accepted('1 0 bf', Unit.foot), '0.83ft³ → 0.83ft³');
        expect(
          accepted('5 lbs', Unit.ton),
          'Under 0.01 tons → 0 ton',
          reason:
              'the tapped chip does not keep the words yet; CA-1639 brings '
              'them (rule 4.15, never a zero)',
        );
        expect(accepted('5 0 0 0 lbs', Unit.ton), '2.5 ton → 2.5 ton');
        expect(
          changed(
            press(const Tape(), '1 m').pressUnit(Unit.inch),
          ).active!.entry.text,
          '39.37in',
          reason: 'the unit key alone keeps the speller\'s decimals',
        );
      });
    });

    group('digits and fractions', () {
      group('R3 (review of 18 Nov)', () {
        Tape bracket(Tape tape) => changed(tape.pressBracket());

        test('B3: = leaves an inch part of 12 or more as typed and is '
            'refused; Inch then carries it (rows 77, 79)', () {
          final fiftyFive = press(const Tape(), '1 2 ft 5 5');
          expect(
            fiftyFive.pressEquals(),
            const TapeRefused(TapeRefusal.partTooLargeToClose),
          );
          expect(texts(fiftyFive), ['12ft 55']);
          final carried = fiftyFive.pressUnit(Unit.inch);
          expect(
            carried,
            isA<TapeChanged>()
                .having((outcome) => texts(outcome.tape), 'texts', ['16ft 7in'])
                .having(
                  (outcome) => outcome.notice,
                  'notice',
                  TapeNotice.carriedOver,
                ),
          );
          expect(
            press(const Tape(), '1 2 ft 1 2').pressEquals(),
            const TapeRefused(TapeRefusal.partTooLargeToClose),
          );
          final typo = press(const Tape(), '1 2 ft 5');
          expect(typo.pressOperator(Operator.add), isA<TapeRefused>());
          final joined = press(typo, '1');
          expect(texts(joined), ['12ft 51']);
          expect(
            joined.pressEquals(),
            const TapeRefused(TapeRefusal.partTooLargeToClose),
            reason: '12ft 5 + 1 = never lands Calc 16ft 3in',
          );
        });

        test('B4: inside an open bracket = is refused and the inch part '
            'stays as typed (row 28)', () {
          final grouped = press(bracket(const Tape()), '1 2 ft 5');
          expect(grouped.pressEquals(), isA<TapeRefused>());
          final added = press(
            bracket(press(const Tape(), '2 ft +')),
            '1 2 ft 5',
          );
          expect(added.pressEquals(), isA<TapeRefused>());
          expect(
            texts(press(changed(grouped.pressUnit(Unit.inch)), '=')),
            ['(12ft 5in)', 'Calc'],
            reason: 'Inch closes the part, and then = lands',
          );
        });

        test('B5: inside a bracket a digit after a closed inch fraction is '
            'refused, so 2 + ( 3/4in 5 ) = never drops the 3/4in', () {
          final fraction = press(
            bracket(press(const Tape(), '2 +')),
            '3 / 4 in',
          );
          expect(
            fraction.typeDigit('5'),
            const TapeRefused(TapeRefusal.addAnOperatorFirst),
          );
          expect(
            texts(press(fraction, '+ 5')),
            texts(press(bracket(press(const Tape(), '2 +')), '3 / 4 in + 5')),
            reason: 'an operator first, and then the digit goes in',
          );
          expect(
            texts(press(const Tape(), '3 / 4 in 5')),
            ['3/4in', '5'],
            reason: 'outside a bracket the digit starts a chip (row 84)',
          );
        });

        test('B6: a closed bracket lands Calc only on its own; with values '
            'before it = keeps Nothing to compute yet (rows 66, 107)', () {
          final times = bracket(
            press(bracket(press(const Tape(), '1 2 ft × 2')), '3'),
          );
          expect(
            times.pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
          );
          final named = bracket(
            press(bracket(press(const Tape(), '[Width] 5 ft')), '2'),
          );
          expect(
            named.pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
          );
          expect(
            texts(press(bracket(press(bracket(const Tape()), '1 2')), '=')),
            ['(12)', 'Calc'],
          );
          expect(
            texts(
              press(
                bracket(press(bracket(press(const Tape(), '5 +')), '2')),
                '=',
              ),
            ),
            ['5', '+(2)', 'Calc'],
            reason: '5 + ( 2 ) = still lands Calc 7 through the chain',
          );
        });
      });

      group('R4 (review of 3 Dec)', () {
        const formatter = QuantityFormatter();
        Tape bracket(Tape tape) => changed(tape.pressBracket());
        String calc(Tape tape) =>
            'Calc ${formatter.format((tape.chips.last as ResultChip).value)}';
        Tape closed(Tape before, String inside) =>
            bracket(press(bracket(before), inside));

        test('after a result a lone closed bracket or compound starts a new '
            'chain, so = lands its Calc (rule 4.9; Section 7)', () {
          final eight = press(const Tape(), '5 + 3 =');
          final twelve = press(closed(eight, '1 2'), '=');
          expect(texts(twelve), ['5', '3', 'Calc', '(12)', 'Calc']);
          expect(calc(twelve), 'Calc 12');
          final compound = press(eight, '1 2 ft 5').pressEquals();
          expect(
            compound,
            isA<TapeChanged>().having(
              (outcome) => outcome.notice,
              'notice',
              isNull,
            ),
          );
          final landed = (compound as TapeChanged).tape;
          expect(texts(landed), ['5', '3', 'Calc', '12ft 5in', 'Calc']);
          expect(calc(landed), 'Calc 12ft 5in');
          expect(
            closed(closed(eight, '2'), '3').pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
            reason: '( 2 ) ( 3 ) after a result is still two values',
          );
          expect(
            closed(press(eight, '1 2 ft × 2'), '3').pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
            reason: '12ft × 2 ( 3 ) after a result keeps rows 66, 107',
          );
        });

        test('after an error chip a lone closed bracket or compound starts '
            'a new chain, so = lands its Calc, and after ÷ 0 the bracket is '
            'the divisor the error reopened (rule 4.9; Section 7)', () {
          final failed = press(const Tape(), '7 lbs ÷ 1 2 ft =');
          expect(failed.chips.last, isA<ErrorChip>());
          final twelve = press(closed(failed, '1 2'), '=');
          expect(calc(twelve), 'Calc 12');
          final compound = press(failed, '1 2 ft 5').pressEquals();
          expect(
            compound,
            isA<TapeChanged>().having(
              (outcome) => outcome.notice,
              'notice',
              isNull,
            ),
          );
          expect(calc((compound as TapeChanged).tape), 'Calc 12ft 5in');
          final byZero = press(const Tape(), '5 ÷ 0 =');
          expect(
            calc(press(closed(byZero, '1 2'), '=')),
            'Calc 0.42',
            reason: '5 ÷ ( 12 ): the bracket fills the reopened divisor',
          );
        });

        test('a lone closed bracket lands a length in feet and inches, as '
            'every length answer does (Section 7)', () {
          expect(
            calc(press(closed(const Tape(), '1 8 in'), '=')),
            'Calc 1ft 6in',
          );
          expect(
            calc(press(closed(const Tape(), '1 8 in + 0 in'), '=')),
            'Calc 1ft 6in',
            reason: 'the same as ( 18 in + 0 in ) =',
          );
          expect(
            calc(press(closed(const Tape(), '1 2 ft'), '=')),
            'Calc 12ft 0in',
          );
          expect(
            calc(press(closed(const Tape(), '2 cm'), '=')),
            'Calc 2cm',
            reason: 'a metric length stays metric, as 2cm + 0cm = does',
          );
          expect(calc(press(closed(const Tape(), '2'), '=')), 'Calc 2');
        });
      });

      test('= closes the inch part of a compound still being typed and lands '
          'it as Calc: 12 [Feet] 5 = is Calc 12ft 5in (Section 6; decision '
          'tree row 79)', () {
        const formatter = QuantityFormatter();
        String calc(Tape tape) =>
            'Calc ${formatter.format((tape.chips.last as ResultChip).value)}';
        final landed = press(const Tape(), '1 2 ft 5 =');
        expect(texts(landed), ['12ft 5in', 'Calc']);
        expect(calc(landed), 'Calc 12ft 5in');
        final thirteen = press(const Tape(), '1 9 ft 1 3');
        expect(
          thirteen.pressEquals(),
          const TapeRefused(TapeRefusal.partTooLargeToClose),
          reason: 'R3 (B3): an inch part of 12 or more is not closed by =',
        );
        final named = press(const Tape(), '[Length] 1 2 ft 5').pressEquals();
        expect(
          named,
          isA<TapeChanged>().having(
            (outcome) => outcome.notice,
            'notice',
            TapeNotice.entryClosedNothingToCompute,
          ),
          reason: 'a named value closes its inch part and is read as one',
        );
        expect(texts((named as TapeChanged).tape), ['Length12ft 5in']);
        final two = press(
          const Tape(),
          '[Length] 1 2 ft [Width] 1 0 ft 8',
        ).pressEquals();
        expect(
          two,
          isA<TapeChanged>().having(
            (outcome) => outcome.notice,
            'notice',
            TapeNotice.entryClosedNothingToCompute,
          ),
          reason: 'Length is never left out of what = reads',
        );
        expect(texts((two as TapeChanged).tape), [
          'Length12ft',
          'Width10ft 8in',
        ]);
        expect(
          press(const Tape(), '[Width] 1 2 ft 5').pressEquals(),
          isA<TapeChanged>().having((outcome) => texts(outcome.tape), 'texts', [
            'Width12ft 5in',
          ]),
        );
        final trailing = press(
          const Tape(),
          '[Length] 2 2 ft 8 in 1 0 ft 8',
        ).pressEquals();
        expect(
          trailing,
          isA<TapeChanged>().having(
            (outcome) => outcome.notice,
            'notice',
            TapeNotice.entryClosedNothingToCompute,
          ),
          reason: 'an unnamed compound after a named value is not alone',
        );
        expect(texts((trailing as TapeChanged).tape), [
          'Length22ft 8in',
          '10ft 8in',
        ]);
        final opened = changed(const Tape().pressBracket());
        expect(
          press(opened, '1 2 ft 5').pressEquals(),
          isA<TapeRefused>(),
          reason: 'R3 (B4): inside an open bracket = stays refused (row 28)',
        );
        expect(
          press(opened, '1 2 ft 5').pressBracket(),
          isA<TapeRefused>(),
          reason: 'only = closes the inch part; ) leaves it to the user',
        );
        expect(
          press(const Tape(), '1 2 ft 5 in').pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
          reason: 'a finished bare value keeps its Nothing to compute yet',
        );
        expect(
          press(const Tape(), '1 2 ft 5 /').pressEquals(),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
          reason: 'a fraction under way is not an inch part',
        );
      });

      test('a digit after a fraction the Inch key closed starts its own chip '
          '(rule 4.5; decision tree row 84), while one after whole inches '
          'goes on with the compound', () {
        expect(texts(press(const Tape(), '3 / 4 in 5')), ['3/4in', '5']);
        expect(texts(press(const Tape(), '5 ft 7 in 1 / 2 3')), [
          '5ft 7in 1/23',
        ]);
        expect(texts(press(const Tape(), '7 in 1 / 2')), ['7in 1/2']);
      });

      test('a function key closes a fraction after whole inches first', () {
        final named = press(const Tape(), '5 ft 7 in 1 / 2 [Width]');
        expect(texts(named), ['5ft 7-1/2in', 'Width']);
      });

      test('closing a bracket closes a fraction after whole inches', () {
        final opened = changed(press(const Tape(), '4 ft ×').pressBracket());
        final closed = changed(press(opened, '7 in 1 / 2').pressBracket());
        expect(closed.chips.last, isA<BracketChip>());
        expect((closed.chips.last as BracketChip).expression, '×(7-1/2in)');
      });

      test('only [Inch] closes a fraction after whole inches as inches', () {
        expect(texts(press(const Tape(), '7 in 1 / 2 ft')), ['7in', '1/2ft']);
        expect(texts(press(const Tape(), '7 in 1 / 2 in')), ['7-1/2in']);
      });

      test(
        '= closes a fraction after whole inches, then has nothing to compute',
        () {
          final outcome = press(const Tape(), '7 in 1 / 2').pressEquals();
          expect(outcome, isA<TapeChanged>());
          final closed = outcome as TapeChanged;
          expect(closed.notice, TapeNotice.entryClosedNothingToCompute);
          expect(texts(closed.tape), ['7-1/2in']);
          expect(
            press(const Tape(), '7 in').pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
          );
        },
      );

      test('editing a converted value reads the digits again', () {
        final converted = press(const Tape(), '2 2 ft in');
        expect(converted.active!.exactValue, isNotNull);
        final edited = press(converted, '⌫ 5');
        expect(edited.active!.entry.text, '2645');
        expect(edited.active!.exactValue, isNull);
        expect(edited.active!.value(parser), const Scalar(2645));
      });

      test('a digit typed and deleted leaves the exact quantity in place', () {
        final converted = press(const Tape(), '[Width] 1 8 ft 8 in yd');
        expect(converted.active!.entry.text, '6.222yd');
        final restored = press(converted, '5 ⌫');
        expect(restored.active!.entry.text, '6.222yd');
        expect(
          restored.active!.value(parser),
          const Length(14336, unit: Unit.yard),
        );
      });

      test('a converted chip emptied by ⌫ is the digits again', () {
        var cleared = press(const Tape(), '[Width] 1 8 ft 8 in yd');
        while (!cleared.active!.entry.isEmpty) {
          cleared = press(cleared, '⌫');
        }
        expect(cleared.active!.exact, isNull);
        final retyped = press(cleared, '6 . 2 2 2 yd');
        expect(
          retyped.active!.value(parser),
          const Length.exact(Rational(27999, 125), unit: Unit.yard),
        );
        expect(
          retyped.active,
          equals(press(const Tape(), '[Width] 6 . 2 2 2 yd').active),
        );
      });

      test('rule 4.15: the next value typed never changes a converted one', () {
        final tape = press(
          const Tape(),
          '[Length] 1 8 ft 8 in yd [Width] 3 cm',
        );
        expect(texts(tape), ['Length6.222yd', 'Width3cm']);
        final converted = tape.chips.first as ValueChip;
        expect(converted.isActive, isFalse);
        expect(converted.value(parser), const Length(14336, unit: Unit.yard));
      });

      test('⌫ on a bracket whose only chip ⌫ emptied removes the bracket, as '
          'on one with nothing typed in it, and the operator before it waits '
          'again (2 + ( 3 ⌫ ⌫)', () {
        const formatter = QuantityFormatter();
        final opened = changed(press(const Tape(), '2 +').pressBracket());
        final emptied = press(opened, '3 ⌫');
        expect(emptied.openBracket, isNotNull);
        final removed = changed(emptied.backspace());
        expect(removed.openBracket, isNull);
        expect(
          removed.active,
          isA<ValueChip>()
              .having((chip) => chip.operator, 'operator', Operator.add)
              .having((chip) => chip.entry.isEmpty, 'empty', isTrue),
        );
        expect(
          formatter.format(
            (press(removed, '3 =').chips.last as ResultChip).value,
          ),
          '5',
        );
        expect(changed(opened.backspace()), removed);
      });

      test('⌫ inside a bracket that holds other values steps back one value '
          'at a time and the bracket stays open (2 + ( 3 × 4 ⌫ ⌫ leaves '
          '( 3 open)', () {
        const formatter = QuantityFormatter();
        final opened = changed(press(const Tape(), '2 +').pressBracket());
        final removed = press(opened, '3 × 4 ⌫ ⌫');
        expect(removed.openBracket, isNotNull);
        expect(
          removed.openBracket!.inner.single,
          isA<ValueChip>()
              .having((chip) => chip.entry.text, 'text', '3')
              .having((chip) => chip.operator, 'operator', isNull),
        );
        final closed = changed(removed.pressBracket());
        expect(
          formatter.format((press(closed, '=').chips.last as ResultChip).value),
          '5',
        );
      });

      test('a trig key or the D:M:S key on a Sides count is refused with the '
          'Sides message and the count stays typed (Section 5.4, "Sides is a '
          'count, not an angle")', () {
        const refused = TapeRefused(TapeRefusal.sidesIsNotAnAngle);
        final sides = press(const Tape(), '[Sides] 1 2');
        for (final function in TrigFunction.values) {
          expect(sides.pressTrigKey(function), refused, reason: function.key);
        }
        expect(sides.pressDmsKey(), refused);
        final reopened = press(const Tape(), '[Sides] 6 + ⌫');
        expect(texts(reopened), ['Sides6']);
        expect(reopened.pressTrigKey(TrigFunction.sine), refused);
        expect(reopened.pressTrigKey(TrigFunction.arctangent), refused);
      });

      test('the Sides check reads only a Sides count: an empty Sides chip is '
          'renamed by a trig key, and a bare 12 or Pitch 30 keeps its own '
          'answer', () {
        final renamed = changed(
          press(const Tape(), '[Sides]').pressTrigKey(TrigFunction.sine),
        );
        expect(texts(renamed), [TrigFunction.sine.key]);
        expect(
          press(const Tape(), '1 2').pressTrigKey(TrigFunction.arctangent),
          isA<TapeChanged>(),
        );
        expect(
          press(const Tape(), '[Pitch] 3 0').pressTrigKey(TrigFunction.arcsine),
          const TapeRefused(TapeRefusal.ratioOutOfRange),
        );
        expect(
          press(const Tape(), '[Sides]').pressDmsKey(),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
        expect(press(const Tape(), '3 8').pressDmsKey(), isA<TapeChanged>());
      });

      test('LengthOnlyKeys names every key that takes a length and nothing '
          'else, none of which takes a plain number', () {
        expect(LengthOnlyKeys.all, {
          'Width',
          'Length',
          'Height',
          'Run',
          'Rise',
          'Diag',
          'Diameter',
          'Radius',
          'Chord',
          'Qty@OC',
        });
        expect(LengthOnlyKeys.all.intersection(PlainNumberKeys.all), isEmpty);
      });

      test('[/] with nothing being typed is refused', () {
        expect(
          const Tape().typeFraction(),
          const TapeRefused(TapeRefusal.nothingBeingTyped),
        );
        expect(
          press(const Tape(), '7 .').typeFraction(),
          const TapeEntryRefused(EntryRefusal.decimalCannotTakeFraction),
        );
      });

      test('a second decimal point is refused under a key that takes a '
          'length', () {
        expect(
          press(const Tape(), '[Width] 3 0 . 4').typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });
    });

    group('the chip being typed', () {
      test('is read inside an open bracket too, where the tape itself ends '
          'on the bracket', () {
        final typed = press(const Tape(), '2 2 ft + 1 8');
        expect(typed.beingTyped, typed.active);
        final opened = changed(press(const Tape(), '2 +').pressBracket());
        expect(opened.beingTyped, isNull);
        final inside = press(opened, '3 × 4');
        expect(inside.active, isNull);
        expect(
          inside.beingTyped,
          isA<ValueChip>().having((chip) => chip.entry.text, 'text', '4'),
        );
        expect(changed(inside.pressBracket()).beingTyped, isNull);
      });
    });

    group('backspace', () {
      test(
        'walkthrough 21.2: removes the error chip and reopens the value before it',
        () {
          final tape = const Tape()
              .append(
                const ValueChip(
                  entry: EntryBuffer([Token(digits: '78', unit: Unit.pound)]),
                  isActive: false,
                ),
              )
              .append(
                const ValueChip(
                  operator: Operator.divide,
                  entry: EntryBuffer([Token(digits: '12', unit: Unit.foot)]),
                  isActive: false,
                ),
              )
              .append(const ErrorChip(CalculationError.dimensionError));
          expect(tape.active, isNull);
          final reopened = changed(tape.backspace());
          expect(texts(reopened), ['78lbs', '12ft']);
          expect(reopened.active!.entry.text, '12ft');
          expect(reopened.active!.operator, Operator.divide);
          final repaired = changed(reopened.backspace());
          expect(repaired.active!.entry.text, '12');
          expect(repaired.active!.value(parser), const Scalar(12));
        },
      );

      test('append seals the active chip, so only the last chip is active', () {
        final tape = press(
          const Tape(),
          '[Length] 2 2 ft',
        ).append(const ResultChip(key: 'Calc', value: Scalar(1)));
        expect((tape.chips.first as ValueChip).isActive, isFalse);
        expect(tape.active, isNull);
      });

      test('removes a result chip and reactivates the input before it', () {
        final tape = press(
          const Tape(),
          '[Length] 2 2 ft',
        ).append(const ResultChip(key: 'Calc', value: Scalar(1)));
        final reopened = changed(tape.backspace());
        expect(texts(reopened), ['Length22ft']);
        expect(reopened.active, isNotNull);
      });

      test('empties the active chip before removing it', () {
        var tape = press(const Tape(), '[Length] 2 2 ft [Width] 8');
        tape = changed(tape.backspace());
        expect(texts(tape), ['Length22ft', 'Width']);
        expect(tape.active!.entry.isEmpty, isTrue);
        tape = changed(tape.backspace());
        expect(texts(tape), ['Length22ft']);
        expect(tape.active!.entry.text, '22ft');
      });

      test('removes an error that follows a result and leaves the result', () {
        final tape = const Tape()
            .append(const ResultChip(key: 'Calc', value: Scalar(14)))
            .append(const ErrorChip(CalculationError.dimensionError));
        expect(texts(changed(tape.backspace())), ['Calc']);
      });

      test('an error at the head of the tape leaves it empty', () {
        final tape = const Tape().append(
          const ErrorChip(CalculationError.divisionByZero),
        );
        expect(changed(tape.backspace()).isEmpty, isTrue);
      });

      test('has nothing to delete on an empty tape', () {
        expect(
          const Tape().backspace(),
          const TapeRefused(TapeRefusal.nothingToDelete),
        );
      });
    });

    group('settings', () {
      const weight = ResultChip(
        key: 'Weight',
        value: Weight(44550 * 100, unit: Unit.ton),
      );
      const diagonal = ResultChip(
        key: 'Diagonal',
        value: Length(13153, unit: Unit.metre),
      );

      test('S59: a new ton definition re-renders a result, not its value', () {
        const tape = Tape(chips: [weight]);
        expect(tape.formatter.format(weight.value), '22.28 ton');
        final reread = tape.withPreferences(longTon);
        expect(reread.chips, tape.chips);
        expect(reread.formatter.format(weight.value), '19.89 ton');
      });

      test('S60: Diagonal 5.22m reads 5.2m once the metre display is 0.0', () {
        const tape = Tape(chips: [diagonal]);
        expect(tape.formatter.format(diagonal.value), '5.22m');
        final reread = tape.withPreferences(
          const CalculatorPreferences(metreDisplay: MetreDisplay.oneDecimal),
        );
        expect(reread.chips, tape.chips);
        expect(reread.formatter.format(diagonal.value), '5.2m');
      });

      test('a ton a split starts keeps the definition it was typed under', () {
        final tape = press(const Tape(), '7 8 ton 5 ton');
        final started = tape.active!;
        expect(started.entry.text, '5ton');
        expect(started.poundsPerTon, 2000);
        final reread = tape.withPreferences(longTon);
        expect(
          reread.active!.value(reread.parser),
          const Weight(5 * 2000 * 100, unit: Unit.ton),
        );
        expect(
          (reread.chips.first as ValueChip).value(reread.parser),
          const Weight(78 * 2000 * 100, unit: Unit.ton),
        );
      });

      test('a ton converted from pounds stays that conversion through ⌫', () {
        final converted = press(const Tape(), '2 0 0 0 lbs ton');
        final retyped = press(converted.withPreferences(longTon), '⌫ ton');
        expect(retyped.active!.entry.text, '1ton');
        expect(
          retyped.active!.value(retyped.parser),
          const Weight(2000 * 100, unit: Unit.ton),
        );
      });

      test('a typed ton keeps its text and its weight under a new ton', () {
        const shortTons78 = Weight(78 * 2000 * 100, unit: Unit.ton);
        final tape = press(const Tape(), '7 8 ton');
        expect(tape.active!.value(tape.parser), shortTons78);
        final reread = tape.withPreferences(longTon);
        expect(reread.poundsPerTon, 2240);
        expect(reread.active!.entry.text, '78ton');
        expect(reread.active!.value(reread.parser), shortTons78);
        expect(reread.formatter.format(shortTons78), '69.64 ton');
      });

      test('a chain typed before the change keeps its sum, and = again', () {
        final tape = press(const Tape(), '7 8 ton + 1 ton =');
        expect(texts(tape), ['78ton', '1ton', 'Calc']);
        final sum = (tape.chips.last as ResultChip).value as Weight;
        expect(sum.hundredthsOfPound, 79 * 2000 * 100);
        expect(tape.formatter.format(sum), '79 ton');

        final reread = tape.withPreferences(longTon);
        expect(texts(reread), texts(tape));
        expect((reread.chips.last as ResultChip).value, sum);
        expect(reread.formatter.format(sum), '70.54 ton');

        final again = press(reread, '⌫ =');
        expect(texts(again), texts(tape));
        expect((again.chips.last as ResultChip).value, sum);
      });

      test('a converted ton keeps its pounds beside a typed one', () {
        final tape = press(const Tape(), '2 0 0 0 lbs ton + 1 ton');
        expect(texts(tape), ['1ton', '1ton']);
        final reread = tape.withPreferences(longTon);
        for (final chip in reread.chips.cast<ValueChip>()) {
          expect(
            chip.value(reread.parser),
            isA<Weight>().having(
              (weight) => weight.hundredthsOfPound,
              'pounds',
              2000 * 100,
            ),
          );
        }
      });

      test('going back to the first setting gives the first tape', () {
        final tape = press(const Tape(), '7 8 ton + 1 ton = + 5 0 lbs');
        final back = tape
            .withPreferences(longTon)
            .withPreferences(CalculatorPreferences.defaults);
        expect(back, tape);
      });

      test('a ton retyped after the change reads the new definition', () {
        final tape = press(const Tape(), '7 8 ton').withPreferences(longTon);
        final shorter = press(tape, '⌫ ⌫ ton');
        expect(shorter.active!.entry.text, '7ton');
        expect(
          shorter.active!.value(shorter.parser),
          const Weight(7 * 2240 * 100, unit: Unit.ton),
        );
        final sameText = press(tape, '⌫ ⌫ 8 ton');
        expect(sameText.active!.entry.text, '78ton');
        expect(
          sameText.active!.value(sameText.parser),
          const Weight(78 * 2240 * 100, unit: Unit.ton),
        );
      });

      test('a typed ton with a digit open after it keeps its weight', () {
        final tape = press(const Tape(), '7 8 ton 5').withPreferences(longTon);
        final closed = press(tape, '⌫');
        expect(closed.active!.entry.text, '78ton');
        expect(
          closed.active!.value(closed.parser),
          const Weight(78 * 2000 * 100, unit: Unit.ton),
        );
      });

      test('a converted ton, a bare number and an open entry round trip', () {
        for (final keys in ['2 0 0 0 lbs ton', '7 8', '7 8 ton + 2']) {
          final tape = press(const Tape(), keys);
          final back = tape
              .withPreferences(longTon)
              .withPreferences(CalculatorPreferences.defaults);
          expect(back, tape, reason: keys);
        }
      });

      test('a mixed chain follows the System of units setting (CA-1233)', () {
        const metric = CalculatorPreferences(system: MeasurementSystem.metric);
        final imperial = press(const Tape(), '1 2 ft + 1 m =');
        final metres = press(const Tape(preferences: metric), '1 2 ft + 1 m =');
        String calc(Tape tape) =>
            tape.formatter.format((tape.chips.last as ResultChip).value);
        expect(calc(imperial), '15ft 3-3/8in');
        expect(calc(metres), '4.66m');
      });

      group('a new System of units re-renders a mixed result (rule 4.14; '
          'Section 6)', () {
        const metric = CalculatorPreferences(system: MeasurementSystem.metric);
        const imperial = CalculatorPreferences();
        List<String> calcs(Tape tape) => [
          for (final chip in tape.chips)
            if (chip case ResultChip(:final value))
              tape.formatter.format(value),
        ];

        test('12 ft + 1 m = reads 15ft 3-3/8in, then 4.66m once Metric '
            'arrives, with its value unchanged', () {
          final tape = press(const Tape(), '1 2 ft + 1 m =');
          final reread = tape.withPreferences(metric);
          expect(calcs(tape), ['15ft 3-3/8in']);
          expect(calcs(reread), ['4.66m']);
          expect(
            reread.chips.last,
            isA<ResultChip>().having(
              (result) => result.value,
              'value',
              isA<Length>()
                  .having((length) => length.unit, 'unit', Unit.metre)
                  .having(
                    (length) => length.inches,
                    'inches',
                    ((tape.chips.last as ResultChip).value as Length).inches,
                  ),
            ),
          );
        });

        test('12 ft² + 1 m² = reads 22.76ft², then 2.11m² once Metric '
            'arrives', () {
          final tape = press(const Tape(), '1 2 ft ft + 1 m m =');
          expect(calcs(tape), ['22.76ft²']);
          expect(calcs(tape.withPreferences(metric)), ['2.11m²']);
        });

        test('a mixed area and a mixed volume come back as they were: 12 ft² '
            '+ 1 m² = reads 22.76ft², 2.11m², then 22.76ft² again, and 2 m × '
            '3 ft × 1 ft = 19.69ft³, 0.56m³, then 19.69ft³ again', () {
          for (final (keys, underImperial, underMetric) in [
            ('1 2 ft ft + 1 m m =', '22.76ft²', '2.11m²'),
            ('2 m × 3 ft × 1 ft =', '19.69ft³', '0.56m³'),
          ]) {
            final tape = press(const Tape(), keys);
            final reread = tape.withPreferences(metric);
            expect(calcs(tape), [underImperial]);
            expect(calcs(reread), [underMetric]);
            expect(calcs(reread.withPreferences(imperial)), [underImperial]);
            expect(
              calcs(reread.withPreferences(imperial).withPreferences(metric)),
              [underMetric],
            );
          }
        });

        test('12 ft + 1 m = under Metric reads 4.66m, then 15ft 3-3/8in once '
            'Imperial arrives', () {
          final tape = press(const Tape(preferences: metric), '1 2 ft + 1 m =');
          expect(calcs(tape), ['4.66m']);
          expect(calcs(tape.withPreferences(imperial)), ['15ft 3-3/8in']);
        });

        test('a mixed volume follows too: 2 m × 3 ft × 1 ft = reads ft³, '
            'then m³', () {
          final tape = press(const Tape(), '2 m × 3 ft × 1 ft =');
          expect(
            (tape.chips.last as ResultChip).value,
            isA<Volume>().having((volume) => volume.unit, 'unit', Unit.foot),
          );
          expect(
            (tape.withPreferences(metric).chips.last as ResultChip).value,
            isA<Volume>().having((volume) => volume.unit, 'unit', Unit.metre),
          );
        });

        test('a chain that continues from the result follows the setting '
            'as well: + 2 ft = after it reads metres', () {
          final tape = press(const Tape(), '1 2 ft + 1 m = + 2 ft =');
          expect(calcs(tape), ['15ft 3-3/8in', '17ft 3-3/8in']);
          expect(calcs(tape.withPreferences(metric)), ['4.66m', '5.27m']);
        });

        test('a result whose unit the entries decided keeps it: 12 ft + 6 in '
            '= and 1 m + 50 cm =', () {
          final feet = press(const Tape(), '1 2 ft + 6 in =');
          final centimetres = press(
            const Tape(preferences: metric),
            '1 m + 5 0 cm =',
          );
          expect(calcs(feet.withPreferences(metric)), calcs(feet));
          expect(
            calcs(centimetres.withPreferences(imperial)),
            calcs(centimetres),
          );
        });

        test('a result a unit tap wrote in another unit keeps that unit: a '
            'length in inches, an area in yd²', () {
          final inches = press(const Tape(), '1 2 ft + 1 m = in');
          final squareYards = press(const Tape(), '1 2 ft ft + 1 m m = yd');
          expect(calcs(inches).single, endsWith('in'));
          expect(calcs(squareYards).single, endsWith('yd²'));
          expect(calcs(inches.withPreferences(metric)), calcs(inches));
          expect(
            calcs(squareYards.withPreferences(metric)),
            calcs(squareYards),
          );
        });

        test('a result in another unit than its chain keeps that unit, also '
            'when the unit tap that wrote it is not remembered, as on a '
            'tape read back from history', () {
          for (final (keys, reads) in [
            ('1 2 ft ft + 1 m m = yd', '2.53yd²'),
            ('1 2 ft ft ft + 1 cm cm cm = yd', '0.44yd³'),
          ]) {
            final tapped = press(const Tape(), keys);
            final readBack = Tape(
              chips: [
                ...tapped.chips.take(tapped.chips.length - 1),
                if (tapped.chips.last case ResultChip(:final key, :final value))
                  ResultChip(key: key, value: value),
              ],
            );
            expect(calcs(readBack), [reads]);
            expect(calcs(readBack.withPreferences(metric)), [reads]);
          }
        });

        test('a result a unit tap wrote keeps it through a round trip', () {
          final tape = press(const Tape(), '1 2 ft + 1 m = m');
          expect(
            calcs(tape.withPreferences(metric).withPreferences(imperial)),
            ['4.66m'],
          );
        });

        test('the same under Metric first', () {
          final tape = press(
            const Tape(preferences: metric),
            '1 2 ft + 1 m = ft',
          );
          expect(
            calcs(tape.withPreferences(imperial).withPreferences(metric)),
            ['15ft 3-3/8in'],
          );
        });

        test('a result a unit tap wrote is not the same chip as the answer '
            'the setting wrote, though both read 4.66m', () {
          final tapped = press(const Tape(), '1 2 ft + 1 m = m');
          final followed = press(
            const Tape(),
            '1 2 ft + 1 m =',
          ).withPreferences(metric);
          expect(calcs(tapped), calcs(followed));
          expect(tapped.chips.last, isNot(followed.chips.last));
        });

        test('a weight that mixes kg and lbs follows the System of units', () {
          const metric = CalculatorPreferences(
            system: MeasurementSystem.metric,
          );
          for (final keys in ['1 kg + 1 lbs =', '1 lbs + 1 kg =']) {
            expect(calcs(press(const Tape(), keys)), ['3.2lbs']);
            expect(calcs(press(const Tape(preferences: metric), keys)), [
              '1.45kg',
            ]);
            // A new System of units re-renders the result too.
            expect(calcs(press(const Tape(), keys).withPreferences(metric)), [
              '1.45kg',
            ]);
          }
        });

        test('a weight summed in one system keeps its first unit under either '
            'setting: 2 kg + 3 kg = and 1 lbs + 1 ton =', () {
          final kilograms = press(const Tape(), '2 kg + 3 kg =');
          final pounds = press(
            const Tape(preferences: metric),
            '1 lbs + 1 ton =',
          );
          expect(calcs(kilograms), ['5kg']);
          expect(calcs(kilograms.withPreferences(metric)), ['5kg']);
          expect(calcs(pounds).single, endsWith('lbs'));
          expect(calcs(pounds.withPreferences(imperial)), calcs(pounds));
        });

        test('a mixed weight a unit tap wrote keeps its unit: 1 kg + 1 lbs = '
            'kg reads 1.45kg under either setting', () {
          final tape = press(const Tape(), '1 kg + 1 lbs = kg');
          expect(calcs(tape), ['1.45kg']);
          expect(calcs(tape.withPreferences(metric)), ['1.45kg']);
          expect(
            calcs(tape.withPreferences(metric).withPreferences(imperial)),
            ['1.45kg'],
          );
        });

        test(
          'going back to the first System of units gives the first tape',
          () {
            final tape = press(const Tape(), '1 2 ft + 1 m = + 2 ft =');
            expect(
              tape.withPreferences(metric).withPreferences(imperial),
              tape,
            );
          },
        );
      });

      test('keeps the settings through every key', () {
        final tape = press(
          const Tape(preferences: longTon),
          '[Length] 2 2 ft 8 in ⌫',
        );
        expect(tape.preferences, longTon);
      });

      test('two tapes with the same chips differ by their settings', () {
        expect(const Tape(), isNot(const Tape(preferences: longTon)));
        expect(
          const Tape().withPreferences(longTon),
          const Tape(preferences: longTon),
        );
      });
    });

    test('knows when it ends on a result', () {
      expect(const Tape().endsWithResult, isFalse);
      expect(
        const Tape()
            .append(const ResultChip(key: 'Calc', value: Scalar(1)))
            .endsWithResult,
        isTrue,
      );
    });

    test('knows when it ends on an error, which also ends the session', () {
      expect(const Tape().endsWithError, isFalse);
      final failed = const Tape().append(
        const ErrorChip(CalculationError.dimensionError),
      );
      expect(failed.endsWithError, isTrue);
      expect(failed.endsWithResult, isFalse);
    });

    test('outcomes compare by what they carry', () {
      final digit = int.parse('5').toString();
      expect(
        const Tape().typeDigit(digit),
        const TapeChanged(
          Tape(
            chips: [
              ValueChip(entry: EntryBuffer([Token(digits: '5')])),
            ],
          ),
        ),
      );
      // ignore: prefer_const_constructors
      final refused = TapeRefused(TapeRefusal.typeANumberFirst);
      expect(refused, const TapeRefused(TapeRefusal.typeANumberFirst));
      // ignore: prefer_const_constructors
      final entryRefused = TapeEntryRefused(
        EntryRefusal.fractionNeedsNumerator,
      );
      expect(
        entryRefused,
        const TapeEntryRefused(EntryRefusal.fractionNeedsNumerator),
      );
      // ignore: prefer_const_constructors
      final unitRefused = TapeUnitRefused(
        // ignore: prefer_const_constructors
        UnitKeyRefused(UnitKeyRefusal.stopsAtCubic),
      );
      expect(
        unitRefused,
        const TapeUnitRefused(UnitKeyRefused(UnitKeyRefusal.stopsAtCubic)),
      );
    });
  });

  group('Tape.trigAnswerContinuesAChain', () {
    test('is true for a trig chip on the right of an operator, false alone, '
        'with nothing offered, or across the ÷ of its own ratio', () {
      expect(
        press(
          changed(press(const Tape(), '5 ×').pressTrigKey(TrigFunction.sine)),
          '3 0',
        ).trigAnswerContinuesAChain,
        isTrue,
      );
      expect(
        press(
          changed(
            press(const Tape(), '5 +').pressTrigKey(TrigFunction.arctangent),
          ),
          '1 6 ÷ 1 2',
        ).trigAnswerContinuesAChain,
        isTrue,
      );
      expect(
        press(
          changed(const Tape().pressTrigKey(TrigFunction.sine)),
          '3 0',
        ).trigAnswerContinuesAChain,
        isFalse,
      );
      expect(
        press(
          changed(const Tape().pressTrigKey(TrigFunction.arctangent)),
          '1 6 ÷ 1 2',
        ).trigAnswerContinuesAChain,
        isFalse,
      );
      expect(press(const Tape(), '5 × 3').trigAnswerContinuesAChain, isFalse);
      expect(const Tape().trigAnswerContinuesAChain, isFalse);
    });
  });

  group('= after a result, and on an operator waiting for its number', () {
    test('a second = after a result is refused as the result already shown, '
        'and the tape keeps its one result', () {
      final landed = press(const Tape(), '2 ft × 3 =');
      expect(landed.endsWithResult, isTrue);
      expect(
        landed.pressEquals(),
        const TapeRefused(TapeRefusal.resultAlreadyShown),
      );
      expect(
        press(landed, '× 4').pressEquals(),
        isA<TapeChanged>(),
        reason: 'a chain continued from the result lands again',
      );
    });

    test('= on a trailing operator asks for its number and keeps the '
        'operator; a chip with a number is not waiting', () {
      final waiting = press(const Tape(), '2 0 ft +');
      expect(waiting.endsWithOperator, isTrue);
      expect(
        waiting.pressEquals(),
        const TapeRefused(TapeRefusal.operatorNeedsANumber),
      );
      expect(texts(waiting), ['20ft', '']);
      expect(press(const Tape(), '2 0 ft + 3').endsWithOperator, isFalse);
      expect(press(const Tape(), '2 0 ft').endsWithOperator, isFalse);
      expect(const Tape().endsWithOperator, isFalse);
      expect(
        press(const Tape(), '5 ÷ 0 =').pressEquals(),
        const TapeRefused(TapeRefusal.operatorNeedsANumber),
        reason: 'the divisor reopened after ÷ 0 waits for its number too',
      );
    });
  });

  group('a result converts to acres and back (walkthrough 14.5)', () {
    test('[Acre] on Calc 16,000ft² reads 0.3673acre, [Feet] brings the '
        'square feet back, and the result keeps its key', () {
      final lot = press(const Tape(), '2 0 0 ft × 8 0 ft =');
      final acres = changed(lot.pressUnit(Unit.acre));
      expect(acres.chips.last, isA<ResultChip>());
      expect(
        (acres.chips.last as ResultChip).value,
        const Area(
          16000.0 * 64 * 64 * 144,
          unit: Unit.acre,
          firstMadeIn: Unit.foot,
        ),
      );
      expect((acres.chips.last as ResultChip).key, Tape.calcKey);
      expect(
        (changed(acres.pressUnit(Unit.foot)).chips.last as ResultChip).value,
        const Area(16000.0 * 64 * 64 * 144, unit: Unit.foot),
      );
    });
  });

  group('Tape.landAnswer', () {
    const area = Area(16896.0 * 9216.0, unit: Unit.foot);

    Tape named(String key, String keys) => press(
      changed(
        const Tape().pressFunctionKey(
          key,
          keyWantsUnit: true,
          readsDegrees: false,
        ),
      ),
      keys,
    );

    group('a box\'s Volume of 27ft³ or more lands in yd³ under Imperial '
        '(CA-1073, product decision of 6 December 2026, item 2)', () {
      const formatter = QuantityFormatter();
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);

      Quantity landed(Tape tape, String key, Quantity value) =>
          switch (changed(tape.landAnswer(key, value)).chips.last) {
            ResultChip(:final value) => value,
            final chip => throw StateError('$chip landed no result'),
          };

      final box = named('Width', '3 0 ft [Length] 4 ft [Height] 4 in');

      test('Width 30ft, Length 4ft, Height 4in: 40ft³ lands as 1.48yd³ and '
          'keeps feet as the unit it was made in, as a tap on yd³ writes '
          'it (S383)', () {
        final volume = landed(
          box,
          DeterministicRules.volumeKey,
          const Volume(40),
        );

        expect(formatter.format(volume), '1.48yd³');
        expect(
          volume,
          isA<Volume>()
              .having((v) => v.cubicFeet, 'cubicFeet', 40)
              .having((v) => v.unit, 'unit', Unit.yard)
              .having((v) => v.firstMadeIn, 'firstMadeIn', Unit.foot),
        );
      });

      test('the full value is compared: exactly 27ft³ is 1yd³, while '
          '26.999ft³, shown as 27ft³, zero and a negative volume stay in '
          'feet', () {
        expect(
          formatter.format(
            landed(box, DeterministicRules.volumeKey, const Volume(27)),
          ),
          '1yd³',
        );
        for (final (cubicFeet, text) in const [
          (26.999, '27ft³'),
          (0.0, '0ft³'),
          (-40.0, '-40ft³'),
        ]) {
          expect(
            formatter.format(
              landed(box, DeterministicRules.volumeKey, Volume(cubicFeet)),
            ),
            text,
          );
        }
      });

      test('every volume answer the strip lands follows the rule, not the box '
          'alone: a Column of 31.42ft³ lands 1.16yd³, a Cone of 10.47ft³ '
          'stays in feet (6 December 2026, item 2; prototype #56)', () {
        final column = named('Height', '1 0 ft [Radius] 1 ft');
        final offers = {
          for (final answer in const DeterministicRules().answersFor(
            column.namedValues,
          ))
            answer.key: answer.value,
        };
        expect(
          [
            for (final key in [
              DeterministicRules.columnKey,
              DeterministicRules.coneKey,
            ])
              formatter.format(landed(column, key, offers[key] as Volume)),
          ],
          ['1.16yd³', '10.47ft³'],
        );
      });

      test('a side reopened under the landed volume makes it again by the '
          'same rule: Width 90ft lands 4.44yd³, Width 3ft 4ft³, and a '
          'volume a unit tap wrote in feet stays in feet (rule 4.8)', () {
        final landedBox = changed(
          box.landAnswer(DeterministicRules.volumeKey, const Volume(40)),
        );
        Quantity afterEdit(Tape tape, String keys) =>
            (press(changed(tape.tapChip(0)), keys).chips.last as ResultChip)
                .value;

        expect(
          formatter.format(afterEdit(landedBox, '⌫ ⌫ ⌫ 9 0 ft =')),
          '4.44yd³',
        );
        expect(formatter.format(afterEdit(landedBox, '⌫ ⌫ ⌫ 3 ft =')), '4ft³');
        final tappedToFeet = changed(
          landedBox.acceptConversion(
            const Volume(40),
            holdsLengthOnly: false,
            takesAGrade: false,
          ),
        );
        expect(
          formatter.format(afterEdit(tappedToFeet, '⌫ ⌫ ⌫ 9 0 ft =')),
          '120ft³',
        );
      });

      test('a box past the largest number the screen shows lands in yd³ '
          'too: 300ft on every side is 27,000,000ft³, landed as '
          '1,000,000yd³', () {
        expect(
          formatter.format(
            landed(
              named('Width', '3 0 0 ft [Length] 3 0 0 ft [Height] 3 0 0 ft'),
              DeterministicRules.volumeKey,
              const Volume(27000000),
            ),
          ),
          '1,000,000yd³',
        );
      });

      test('Metric and a box in metres keep the unit they were made in', () {
        expect(
          formatter.format(
            landed(
              const Tape(preferences: metric),
              DeterministicRules.volumeKey,
              const Volume(40),
            ),
          ),
          '40ft³',
        );
        expect(
          landed(
            box,
            DeterministicRules.volumeKey,
            const Volume(40, unit: Unit.metre),
          ),
          const Volume(40, unit: Unit.metre),
        );
      });
    });

    group('a Calc volume of 27ft³ or more lands in yd³ under Imperial '
        '(decision tree row 589 Case 4, updated 11 December 2026; CA-1073, '
        'product decision of 6 December 2026, item 2)', () {
      const formatter = QuantityFormatter();
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);

      Quantity calcOf(Tape tape) => switch (tape.chips.last) {
        ResultChip(key: Tape.calcKey, :final value) => value,
        final chip => throw StateError('$chip is not a Calc'),
      };

      test('50 Feet Feet × 9 Feet = is Calc 450ft³ shown as 16.67yd³, made '
          'in feet', () {
        expect(
          calcOf(press(const Tape(), '5 0 ft ft × 9 ft =')),
          isA<Volume>()
              .having((v) => v.cubicFeet, 'cubicFeet', 450)
              .having((v) => v.unit, 'unit', Unit.yard)
              .having((v) => v.firstMadeIn, 'firstMadeIn', Unit.foot),
        );
        expect(
          formatter.format(calcOf(press(const Tape(), '9 ft × 5 0 ft ft ='))),
          '16.67yd³',
        );
      });

      test('3 Feet Feet × 9 Feet = is exactly 27ft³ and reads 1yd³, while 2 '
          'Feet Feet × 13 Feet = stays 26ft³', () {
        expect(
          [
            for (final keys in ['3 ft ft × 9 ft =', '2 ft ft × 1 3 ft ='])
              formatter.format(calcOf(press(const Tape(), keys))),
          ],
          ['1yd³', '26ft³'],
        );
      });

      test('a Calc that continues from a yd³ Calc made in feet works in feet '
          'again, so a small volume is never 0yd³: 50 Feet Feet × 9 Feet = '
          '÷ 4500 = is Calc 0.1ft³ (rule 4.15; R2, review of 16 December)', () {
        expect(
          formatter.format(
            calcOf(press(const Tape(), '5 0 ft ft × 9 ft = ÷ 4 5 0 0 =')),
          ),
          '0.1ft³',
        );
      });

      test('a Calc that continues from it follows the 27ft³ rule anew: − 449 '
          'Feet Feet Feet = is 1ft³, ÷ 20 = is 22.5ft³, and ÷ 2 = is still '
          '8.33yd³ (R2, review of 16 December)', () {
        expect(
          [
            for (final rest in ['− 4 4 9 ft ft ft =', '÷ 2 0 =', '÷ 2 ='])
              formatter.format(
                calcOf(press(const Tape(), '5 0 ft ft × 9 ft = $rest')),
              ),
          ],
          ['1ft³', '22.5ft³', '8.33yd³'],
        );
      });

      test('a Calc made in yards stays in yards when the next Calc continues '
          'from it: 2 Yard Yard Yard ÷ 4 = is Calc 0.5yd³, then ÷ 2 = is '
          'Calc 0.25yd³ (Section 6: "Entries keep their typed unit")', () {
        expect(
          [
            for (final keys in ['2 yd yd yd ÷ 4 =', '2 yd yd yd ÷ 4 = ÷ 2 ='])
              formatter.format(calcOf(press(const Tape(), keys))),
          ],
          ['0.5yd³', '0.25yd³'],
        );
      });

      test('Metric keeps 450ft³, and a Calc in metres stays in metres: 1 '
          'Meter Meter × 1 Meter = is 1m³, though 35.31ft³', () {
        expect(
          formatter.format(
            calcOf(
              press(const Tape(preferences: metric), '5 0 ft ft × 9 ft ='),
            ),
          ),
          '450ft³',
        );
        expect(
          formatter.format(calcOf(press(const Tape(), '1 m m × 1 m ='))),
          '1m³',
        );
      });

      test('a side reopened under the Calc makes it again by the same rule: '
          '2ft² × 9ft = stays 18ft³, and 9ft retyped as 20ft makes 1.48yd³; '
          'a Calc a unit tap wrote in feet stays in feet (rule 4.8)', () {
        final small = press(const Tape(), '2 ft ft × 9 ft =');
        expect(formatter.format(calcOf(small)), '18ft³');
        Tape reopened(Tape tape, String keys) =>
            press(changed(tape.tapChip(1)), keys);

        expect(
          formatter.format(calcOf(reopened(small, '⌫ ⌫ 2 0 ft ='))),
          '1.48yd³',
        );
        final large = press(const Tape(), '5 0 ft ft × 9 ft =');
        final tappedToFeet = changed(
          large.acceptConversion(
            const Volume(450),
            holdsLengthOnly: false,
            takesAGrade: false,
          ),
        );
        expect(
          formatter.format(calcOf(reopened(tappedToFeet, '⌫ ⌫ 2 0 ft ='))),
          '1,000ft³',
        );
      });

      Tape pressedWithBrackets(String keys) {
        var tape = const Tape();
        for (final key in keys.split(' ')) {
          tape = switch (key) {
            '(' => changed(tape.pressBracket()),
            _ when key.startsWith('tap:') => changed(
              tape.tapChip(int.parse(key.substring(4))),
            ),
            _ => press(tape, key),
          };
        }
        return tape;
      }

      test('a lone closed bracket holding a typed volume keeps its unit on = '
          'and after a remake, while a bracket holding × lands in yd³ both '
          'ways (Section 6: "Entries keep their typed unit")', () {
        expect(
          [
            for (final keys in [
              '( 5 0 ft ft ft ( =',
              '( 2 + 3 ( = tap:0 ⌫ ⌫ ⌫ 5 0 ft ft ft (',
              '( 5 0 ft ft × 9 ft ( =',
              '( 2 + 3 ( = tap:0 ⌫ ⌫ ⌫ 5 0 ft ft × 9 ft (',
            ])
              formatter.format(calcOf(pressedWithBrackets(keys))),
          ],
          ['50ft³', '50ft³', '16.67yd³', '16.67yd³'],
        );
      });

      test('a ÷ 0 mended by editing its divisor lands the Calc by the same '
          'rule: 50ft² × 9ft ÷ 0 = 1 =, then the divisor retyped as 2, is '
          '225ft³ shown as 8.33yd³', () {
        final divided = press(const Tape(), '5 0 ft ft × 9 ft ÷ 0 = 1 =');
        expect(divided.chips.whereType<ErrorChip>(), hasLength(1));

        final retyped = press(changed(divided.tapChip(3)), '⌫ 2');
        final mended = changed(retyped.tapChip(3));

        expect(mended.chips.whereType<ErrorChip>(), isEmpty);
        expect(formatter.format(calcOf(mended)), '8.33yd³');
      });
    });

    test('a tap while an operator waits for its number is refused as = is, '
        'and the operator stays (walkthrough 21.3; product decision of 13 '
        'November 2026)', () {
      final waiting = press(named('Length', '1 2 ft [Width] 1 0 ft'), '×');
      expect(waiting.endsWithOperator, isTrue);
      expect(
        waiting.landAnswer('Area', area),
        const TapeRefused(TapeRefusal.answerNeedsANumber),
      );
      expect(texts(waiting), ['Length12ft', 'Width10ft', '']);
    });

    test('lands the answer after a finished chip, sealed', () {
      final tape = changed(named('Length', '2 2 ft').landAnswer('Area', area));
      expect(tape.chips, hasLength(2));
      expect(tape.active, isNull);
      expect(tape.chips.last, const ResultChip(key: 'Area', value: area));
    });

    test('closes what the chip left open, as = does: a fraction after whole '
        'inches is read as inches', () {
      final tape = changed(
        press(const Tape(), '7 in 1 / 2').landAnswer('Area', area),
      );
      expect((tape.chips.first as ValueChip).entry.text, '7-1/2in');
      expect(tape.chips.last, const ResultChip(key: 'Area', value: area));
    });

    test('drops a chip nothing was typed into, since its key asked for the '
        'answer', () {
      final tape = changed(
        changed(
          named(
            'Length',
            '2 2 ft',
          ).pressFunctionKey('Height', keyWantsUnit: true, readsDegrees: false),
        ).landAnswer('Area', area),
      );
      expect(
        [
          for (final chip in tape.chips)
            chip is ValueChip ? chip.key : 'result',
        ],
        ['Length', 'result'],
      );
    });

    test(
      'keeps the answer out of an unfinished chip with the reason = gives',
      () {
        expect(
          named('Length', '1 8 ft 8').landAnswer('Area', area),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(
          press(const Tape(), '7 / 1 6').landAnswer('Area', area),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
        expect(
          press(
            changed(const Tape().pressTrigKey(TrigFunction.tangent)),
            '9 0',
          ).landAnswer('Area', area),
          const TapeRefused(TapeRefusal.trigCannotAnswer),
        );
      },
    );

    test('is refused while a bracket is open', () {
      expect(
        changed(
          press(const Tape(), '2 +').pressBracket(),
        ).landAnswer('Area', area),
        const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic),
      );
    });
  });

  group('Chip', () {
    test('an input chip copies with fields cleared or kept', () {
      const chip = ValueChip(
        key: 'Length',
        operator: Operator.add,
        entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
        exact: (
          value: Length(16896, unit: Unit.foot),
          spelled: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
        ),
      );
      final cleared = chip.copyWith(
        key: () => null,
        operator: () => null,
        exact: () => null,
        isActive: false,
      );
      expect(
        cleared,
        const ValueChip(
          entry: EntryBuffer([Token(digits: '22', unit: Unit.foot)]),
          isActive: false,
        ),
      );
      expect(chip.copyWith(), chip);
    });

    test('two chips typed under different ton definitions are not equal', () {
      const entry = EntryBuffer([Token(digits: '78', unit: Unit.ton)]);
      const shortTon = ValueChip(entry: entry, poundsPerTon: 2000);
      const longTon = ValueChip(entry: entry, poundsPerTon: 2240);
      expect(shortTon, isNot(equals(longTon)));
      expect(shortTon, const ValueChip(entry: entry, poundsPerTon: 2000));
    });

    test('a result chip and an error chip compare by what they carry', () {
      final key = 'Calc${int.parse('0') == 0 ? '' : 'x'}';
      expect(
        ResultChip(key: key, value: const Scalar(14), operator: Operator.add),
        const ResultChip(
          key: 'Calc',
          value: Scalar(14),
          operator: Operator.add,
        ),
      );
      // ignore: prefer_const_constructors
      final error = ErrorChip(CalculationError.divisionByZero);
      expect(error, const ErrorChip(CalculationError.divisionByZero));
    });

    test('operators spell the four glyphs', () {
      expect(Operator.values.map((o) => o.symbol), ['×', '÷', '+', '−']);
    });
  });
}
