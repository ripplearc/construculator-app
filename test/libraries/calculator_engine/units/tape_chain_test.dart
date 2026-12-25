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
        'cm' => current.pressUnit(Unit.centimetre),
        'm' => current.pressUnit(Unit.metre),
        'mm' => current.pressUnit(Unit.millimetre),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '/' => current.typeFraction(),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '⌫' => current.backspace(),
        '(' => current.pressBracket(),
        'ATAN' => current.pressTrigKey(TrigFunction.arctangent),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String calc(Tape tape) {
    if (tape.runningTotal case ChainValue(:final value, isCalculation: true)) {
      return formatter.format(value);
    }
    throw StateError('no Calc on offer: ${tape.runningTotal}');
  }

  String lastResult(Tape tape) {
    if (tape.chips.last case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('the tape does not end on a result: ${tape.chips}');
  }

  group('Tape chain', () {
    group('left to right, no precedence', () {
      test('2 + 3 × 4 = 20 (S99)', () {
        final tape = press(const Tape(), '2 + 3 × 4');
        expect(calc(tape), '20');
        expect(lastResult(press(tape, '=')), 'Calc 20');
      });

      test('2 + 3 + 4 answers 9, not 7, and 3ft × 4ft × 2 answers 24ft²', () {
        expect(lastResult(press(const Tape(), '2 + 3 + 4 =')), 'Calc 9');
        expect(
          lastResult(press(const Tape(), '3 ft × 4 ft × 2 =')),
          'Calc 24ft²',
        );
      });

      test('scalar × scalar: 78 × 56 = 4,368 (S13)', () {
        expect(lastResult(press(const Tape(), '7 8 × 5 6 =')), 'Calc 4,368');
      });

      test('scalar × length: 78 × 56ft = 4368ft 0in (S14)', () {
        final tape = press(const Tape(), '7 8 × 5 6 ft');
        expect(calc(tape), '4368ft 0in');
        expect(lastResult(press(tape, '=')), 'Calc 4368ft 0in');
      });

      test('length ÷ length: 36ft ÷ 12ft = 3 (S15)', () {
        expect(lastResult(press(const Tape(), '3 6 ft ÷ 1 2 ft =')), 'Calc 3');
      });

      test('the Calc is offered as soon as both sides have a value', () {
        final tape = press(const Tape(), '2 0 0 ft × 8 0');
        expect(calc(tape), '16000ft 0in');
        expect(calc(press(tape, 'ft')), '16,000ft²');
      });

      test(
        'a tape with one value or two values and no operator offers no Calc',
        () {
          expect(
            press(const Tape(), '1 8 ft').runningTotal,
            isA<ChainValue>().having(
              (c) => c.isCalculation,
              'isCalculation',
              isFalse,
            ),
          );
          final parked = press(const Tape(), '[Length] 3 in [Width] 2 in in');
          expect(
            parked.runningTotal,
            isA<ChainValue>().having(
              (c) => c.isCalculation,
              'isCalculation',
              isFalse,
            ),
          );
        },
      );
    });

    group('continuing from a result', () {
      test('12ft × 5ft = 60ft², then × 4in = 20ft³ (S16)', () {
        final area = press(const Tape(), '1 2 ft × 5 ft =');
        expect(lastResult(area), 'Calc 60ft²');
        final volume = press(area, '× 4 in =');
        expect(lastResult(volume), 'Calc 20ft³');
        expect(volume.chips.length, 5);
      });

      test('36ft ÷ 12ft = 3, then × 89 = 267 (S17)', () {
        final tape = press(const Tape(), '3 6 ft ÷ 1 2 ft = × 8 9');
        expect(calc(tape), '267');
        expect(lastResult(press(tape, '=')), 'Calc 267');
      });

      test('an operator picks up a sealed bare number too', () {
        // The prototype refused this ("Type a value first"); rule 4.5 lets
        // a sealed value of any kind be the left-hand side.
        const sealed = Tape(
          chips: [
            ValueChip(
              entry: EntryBuffer([Token(digits: '78')]),
              isActive: false,
            ),
          ],
        );
        expect(lastResult(press(sealed, '× 2 =')), 'Calc 156');
      });

      test('an operator picks up a sealed value as its left-hand side', () {
        const sealed = Tape(
          chips: [
            ValueChip(
              entry: EntryBuffer([Token(digits: '18', unit: Unit.foot)]),
              isActive: false,
            ),
          ],
        );
        expect(lastResult(press(sealed, '× 2 =')), 'Calc 36ft 0in');
      });
    });

    group('board feet and small ratios', () {
      test('board-feet math answers in board feet (S76)', () {
        final tape = press(const Tape(), '8 bf × 2 0 =');
        expect(lastResult(tape), 'Calc 160bf');
        expect(lastResult(press(tape, '÷ 4 =')), 'Calc 40bf');
        expect(
          lastResult(press(const Tape(), '5 0 0 bf + 1 yd yd yd =')),
          'Calc 824bf',
        );
        expect(
          lastResult(press(const Tape(), '5 0 0 bf ÷ 8 bf =')),
          'Calc 62.5',
        );
      });

      test('a tiny ratio never displays as zero (S74, S83)', () {
        expect(lastResult(press(const Tape(), '1 ÷ 7 8 =')), 'Calc 0.013');
      });

      test('10in ÷ 3 lands 0ft 3-5/16in (S52)', () {
        expect(
          lastResult(press(const Tape(), '1 0 in ÷ 3 =')),
          'Calc 0ft 3-5/16in',
        );
      });
    });

    group('operators', () {
      test('change a pending operator instead of stacking two', () {
        final tape = press(const Tape(), '2 + ×');
        expect(tape.chips.length, 2);
        expect(tape.active!.operator, Operator.multiply);
      });

      test('with nothing before them say type a value first', () {
        expect(
          const Tape().pressOperator(Operator.multiply),
          const TapeRefused(TapeRefusal.typeAValueFirst),
        );
        expect(
          press(const Tape(), '[Length]').pressOperator(Operator.multiply),
          const TapeRefused(TapeRefusal.typeAValueFirst),
        );
        final error = const Tape().append(
          const ErrorChip(CalculationError.dimensionError),
        );
        expect(
          error.pressOperator(Operator.add),
          const TapeRefused(TapeRefusal.typeAValueFirst),
        );
      });

      test('cannot leave a number with no unit', () {
        expect(
          press(const Tape(), '[Length] 1 8 ft 8').pressOperator(Operator.add),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });
    });

    group('equals', () {
      test('on a value with no operator says nothing to compute', () {
        expect(
          press(const Tape(), '1 8 ft').pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
        );
        expect(
          const Tape().pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
        );
      });

      test('on an operator waiting for its number asks for the number and '
          'keeps the operator', () {
        final waiting = press(const Tape(), '1 8 ft ×');
        expect(
          waiting.pressEquals(),
          const TapeRefused(TapeRefusal.operatorNeedsANumber),
        );
        expect(waiting.chips, hasLength(2));
      });

      test('after a result says the result is already shown', () {
        expect(
          press(const Tape(), '2 + 3 =').pressEquals(),
          const TapeRefused(TapeRefusal.resultAlreadyShown),
        );
      });

      test('closes the inch part of a compound and lands (decision tree row '
          '79), but cannot finish a fraction under way', () {
        expect(
          lastResult(press(const Tape(), '2 ft + 1 8 ft 8 =')),
          'Calc 20ft 8in',
        );
        expect(
          press(const Tape(), '2 ft + 1 8 ft 8 /').pressEquals(),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });

      test('seals the active chip when it lands', () {
        final tape = press(const Tape(), '2 + 3 =');
        expect(tape.active, isNull);
        expect((tape.chips[1] as ValueChip).isActive, isFalse);
      });
    });

    group('CA-1237: a length times an area is a volume in either order', () {
      test('4ft × 3ft² = and 3ft² × 4ft = both land Calc 12ft³ (owner '
          'decision of 4 October 2026, Section 7)', () {
        expect(
          lastResult(press(const Tape(), '4 ft × 3 ft ft =')),
          'Calc 12ft³',
        );
        expect(
          lastResult(press(const Tape(), '3 ft ft × 4 ft =')),
          'Calc 12ft³',
        );
      });

      test('and in metric: 2m × 3m² = lands Calc 6m³', () {
        expect(lastResult(press(const Tape(), '2 m × 3 m m =')), 'Calc 6m³');
      });

      test('and a weight over a length is still a Dimension Error', () {
        expect(
          press(const Tape(), '1 2 lbs ÷ 4 ft =').chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
      });
    });

    group('CA-1551: the failed step behind the error chip ending the tape, '
        'with the chips the red Alert writes (Section 5.3; decision tree rows '
        '298 and 598)', () {
      ChainFailed failedStepOf(String keys) {
        if (press(const Tape(), keys).failedStep case final failed?) {
          return failed;
        }
        throw StateError('no failed step behind $keys');
      }

      String? textOf(TapeChip? chip) => switch (chip) {
        ValueChip(:final entry) => entry.text,
        BracketChip(:final inner) => '(${inner.length} chips)',
        ResultChip() || ErrorChip() || null => null,
      };

      test('78lbs ÷ 12ft = names the weight it started from and the length it '
          'tried to join, each with the chip it was typed in; 12ft ÷ 78lbs = '
          'names them the other way round', () {
        final failed = failedStepOf('7 8 lbs ÷ 1 2 ft =');
        expect(failed.error, CalculationError.dimensionError);
        expect(failed.left, const Weight(7800, unit: Unit.pound));
        expect(
          failed.right,
          const Length(12 * Length.ticksPerFoot, unit: Unit.foot),
        );
        expect(textOf(failed.leftChip), '78lbs');
        expect(textOf(failed.rightChip), '12ft');

        final reversed = failedStepOf('1 2 ft ÷ 7 8 lbs =');
        expect(textOf(reversed.leftChip), '12ft');
        expect(textOf(reversed.rightChip), '78lbs');
      });

      test('a running result worked out by a step, or by a result on the '
          'tape, has no chip of its own: 6ft + 2ft + 2lbs = and 6ft + 2ft = '
          'then + 2lbs = both start from 8ft with no chip (row 598)', () {
        for (final keys in [
          '6 ft + 2 ft + 2 lbs =',
          '6 ft + 2 ft = + 2 lbs =',
        ]) {
          final failed = failedStepOf(keys);
          expect(
            failed.left,
            const Length(8 * Length.ticksPerFoot, unit: Unit.footInch),
            reason: keys,
          );
          expect(failed.leftChip, isNull, reason: keys);
          expect(textOf(failed.rightChip), '2lbs', reason: keys);
        }
      });

      test('the step that failed is named, not the last value: 78lbs ÷ 12ft '
          '+ 3 = still asks to change 12ft', () {
        final failed = failedStepOf('7 8 lbs ÷ 1 2 ft + 3 =');
        expect(textOf(failed.leftChip), '78lbs');
        expect(textOf(failed.rightChip), '12ft');
        expect(failed.operator, Operator.divide);
      });

      test('an Arctangent worked out across its ÷ has no one chip to change: '
          '5lbs + ATAN 16 ÷ 12 = joins 53.13° with no chip', () {
        final failed = failedStepOf('5 lbs + ATAN 1 6 ÷ 1 2 =');
        expect(failed.right, isA<Angle>());
        expect(failed.rightChip, isNull);
        expect(textOf(failed.leftChip), '5lbs');
      });

      test('a percent that is not a plain number fails on the chip it was '
          'typed in, after the value chip the chain started from', () {
        final typed = press(const Tape(), '1 0 0 0 + 1 0 ft');
        final percent = (typed.chips.last as ValueChip).copyWith(
          isPercent: true,
        );
        final failed = const ChainEvaluator().fold([
          typed.chips.first,
          percent,
        ]);
        expect(
          failed,
          isA<ChainFailed>()
              .having((step) => step.leftChip, 'leftChip', typed.chips.first)
              .having((step) => step.rightChip, 'rightChip', percent),
        );
      });

      test('a closed bracket joined to a length is the chip to change, and a '
          'bracket the chain starts from is worked out', () {
        final joined = failedStepOf('1 2 ft + ( 2 lbs + 3 lbs ( =');
        expect(joined.right, const Weight(500, unit: Unit.pound));
        expect(joined.rightChip, isA<BracketChip>());
        expect(textOf(joined.leftChip), '12ft');

        final started = failedStepOf('( 2 lbs ( + 3 ft =');
        expect(started.left, const Weight(200, unit: Unit.pound));
        expect(started.leftChip, isNull);
      });

      test('an area plus a length, a volume plus a weight and a number plus '
          'a length each name both sides; zero and a typed half foot keep the '
          'chip they were typed in', () {
        final area = failedStepOf('3 ft × 4 ft + 2 ft =');
        expect(area.left, isA<Area>());
        expect(area.leftChip, isNull);
        expect(
          area.right,
          const Length(2 * Length.ticksPerFoot, unit: Unit.foot),
        );

        final volume = failedStepOf('1 ft ft ft + 2 lbs =');
        expect(volume.left, isA<Volume>());
        expect(volume.right, const Weight(200, unit: Unit.pound));

        final number = failedStepOf('7 8 + 1 2 ft =');
        expect(number.left, const Scalar(78));
        expect(textOf(number.leftChip), '78');

        expect(textOf(failedStepOf('0 ft + 2 lbs =').leftChip), '0ft');
        expect(textOf(failedStepOf('2 . 5 ft + 2 lbs =').leftChip), '2.5ft');
      });

      test('a tape that ends on a value, on an answer, on the reopened '
          'divisor of a ÷ 0, or on an error chip whose chain holds no step '
          'names no failed step', () {
        expect(press(const Tape(), '7 8 lbs ÷ 1 2 ft').failedStep, isNull);
        expect(press(const Tape(), '2 + 3 =').failedStep, isNull);
        expect(press(const Tape(), '5 ÷ 0 =').failedStep, isNull);
        expect(
          const Tape(
            chips: [ErrorChip(CalculationError.dimensionError)],
          ).failedStep,
          isNull,
        );
        final before = press(const Tape(), '7 8 lbs ÷ 1 2 ft');
        final valueLast = Tape(
          chips: [
            ...before.chips,
            const ValueChip(entry: EntryBuffer()),
          ],
        );
        expect(
          valueLast.failedStep,
          isNull,
          reason:
              'only the chip that ends the tape is read, never the '
              'chips before a value',
        );
      });

      test('a division by zero that lands as an error chip is a failed step '
          'too, with its own error', () {
        final failed = failedStepOf('5 ÷ ( 2 − 2 ( =');
        expect(failed.error, CalculationError.divisionByZero);
      });
    });

    group('CA-1444: yards alone answer in yards (product manager decision of '
        '6 November 2026)', () {
      test('3 yd + 2 yd = lands Calc 5yd, and 3 yd × 2 = lands Calc 6yd', () {
        expect(lastResult(press(const Tape(), '3 yd + 2 yd =')), 'Calc 5yd');
        expect(lastResult(press(const Tape(), '3 yd × 2 =')), 'Calc 6yd');
      });

      test('a yard chain that lands on zero, below zero, or goes on from a '
          'Calc carried forward still answers in yards', () {
        expect(
          lastResult(press(const Tape(), '3 yd + 2 yd − 5 yd =')),
          'Calc 0yd',
        );
        expect(lastResult(press(const Tape(), '3 yd − 5 yd =')), 'Calc -2yd');
        expect(
          lastResult(press(const Tape(), '3 yd + 2 yd = + 1 yd =')),
          'Calc 6yd',
        );
        expect(
          lastResult(press(const Tape(), '3 yd + 2 yd = + 1 ft =')),
          'Calc 16ft 0in',
        );
        expect(lastResult(press(const Tape(), '6 yd ÷ 2 yd =')), 'Calc 3');
      });

      test('3 yd + 2 ft = lands Calc 11ft 0in, as before', () {
        expect(
          lastResult(press(const Tape(), '3 yd + 2 ft =')),
          'Calc 11ft 0in',
        );
      });

      test('3 yd × 2 yd = lands Calc 6yd², and a third yard makes Calc '
          '6yd³ (Q54)', () {
        expect(lastResult(press(const Tape(), '3 yd × 2 yd =')), 'Calc 6yd²');
        expect(
          lastResult(press(const Tape(), '3 yd × 2 yd × 1 yd =')),
          'Calc 6yd³',
        );
        expect(
          lastResult(press(const Tape(), '3 yd yd × 2 yd =')),
          'Calc 6yd³',
        );
      });

      test('a sum of areas or volumes keeps the unit of its first one, a '
          'product of yards as well as a typed 6yd²: 3 yd × 2 yd + 2ft² = '
          'lands Calc 6.22yd²', () {
        for (final (keys, reads) in [
          ('3 yd × 2 yd + 2 ft ft =', '6.22yd²'),
          ('6 yd yd + 2 ft ft =', '6.22yd²'),
          ('2 ft ft + 6 yd yd =', '56ft²'),
          ('3 yd × 2 yd × 1 yd + 2 7 ft ft ft =', '7yd³'),
        ]) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc $reads',
            reason: keys,
          );
        }
      });

      test('a yard area carried forward from its Calc stays in yards, and a '
          'foot after it leaves the yards: 18ft³ stays in feet', () {
        expect(
          lastResult(press(const Tape(), '3 yd × 2 yd = × 2 yd =')),
          'Calc 12yd³',
        );
        expect(
          lastResult(press(const Tape(), '3 yd × 2 yd = ÷ 2 yd =')),
          'Calc 3yd',
        );
        expect(
          lastResult(press(const Tape(), '1 yd × 2 yd = × 1 ft =')),
          'Calc 18ft³',
        );
      });

      test('3 yd × 2 ft = lands Calc 18ft², in either order', () {
        expect(lastResult(press(const Tape(), '3 yd × 2 ft =')), 'Calc 18ft²');
        expect(lastResult(press(const Tape(), '2 ft × 3 yd =')), 'Calc 18ft²');
      });

      test('19999999 yd × 1 = reads its number in yards', () {
        expect(
          lastResult(press(const Tape(), '1 9 9 9 9 9 9 9 yd × 1 =')),
          'Calc 19,999,999yd',
        );
      });
    });

    group('decision tree rows 589 and 336: inch areas on the tape', () {
      test('50in² × 9in = and 9in × 50in² = both land Calc 450in³', () {
        for (final keys in ['5 0 in in × 9 in =', '9 in × 5 0 in in =']) {
          final tape = press(const Tape(), keys);
          expect(lastResult(tape), 'Calc 450in³', reason: keys);
        }
      });

      test('a length of inches and a fraction is in inches too: 50in² × '
          '9-1/2in = lands Calc 475in³ and 50in² × 1/2in = Calc 25in³, in '
          'either order, while 1ft 2in is not', () {
        for (final (keys, answer) in [
          ('5 0 in in × 9 in 1 / 2 in =', 'Calc 475in³'),
          ('9 in 1 / 2 in × 5 0 in in =', 'Calc 475in³'),
          ('5 0 in in × 1 / 2 in =', 'Calc 25in³'),
          ('5 0 in in × 1 ft 2 in =', 'Calc 0.41ft³'),
          ('1 ft 2 in × 5 0 in in =', 'Calc 0.41ft³'),
          ('5 0 in in × 9 ft =', 'Calc 3.13ft³'),
          ('5 0 ft ft × 9 in =', 'Calc 1.39yd³'),
        ]) {
          expect(lastResult(press(const Tape(), keys)), answer, reason: keys);
        }
      });

      test('feet do not change: 50ft² × 9ft = lands Calc 16.67yd³, as a '
          'volume of 27ft³ or more does (CA-1073)', () {
        expect(
          lastResult(press(const Tape(), '5 0 ft ft × 9 ft =')),
          'Calc 16.67yd³',
        );
      });

      test('2in² × 3 = lands Calc 0.04ft² (row 336)', () {
        final tape = press(const Tape(), '2 in in × 3');
        expect(calc(tape), '0.04ft²');
        expect(lastResult(press(tape, '=')), 'Calc 0.04ft²');
      });

      test('an in² area worked out before × answers in ft³: 50in² + 10in² '
          '= × 9in = and 50in² + 10in² × 9in = land Calc 0.31ft³, and so '
          'does a closed bracket, which is a calculation', () {
        for (final keys in [
          '5 0 in in + 1 0 in in = × 9 in =',
          '5 0 in in + 1 0 in in × 9 in =',
        ]) {
          expect(lastResult(press(const Tape(), keys)), 'Calc 0.31ft³');
        }
        final bracketFirst = press(
          changed(const Tape().pressBracket()),
          '5 0 in in',
        );
        final closed = changed(bracketFirst.pressBracket());
        expect(lastResult(press(closed, '× 9 in =')), 'Calc 0.26ft³');
        final bracketLast = press(
          changed(press(const Tape(), '9 in ×').pressBracket()),
          '5 0 in in',
        );
        final closedLast = changed(bracketLast.pressBracket());
        expect(lastResult(press(closedLast, '=')), 'Calc 0.26ft³');
      });

      test('a chip reopened into a typed in² area or a typed inch length '
          'lands in³ again: 60in² × 9in, 50in² from 50ft², 9in from 9ft', () {
        Tape edited(String keys, int chip, String edit) {
          final reopened = changed(press(const Tape(), keys).tapChip(chip));
          return changed(press(reopened, edit).tapChip(chip));
        }

        expect(
          lastResult(edited('5 0 in in × 9 in =', 0, '⌫ ⌫ ⌫ ⌫ 6 0 in in')),
          'Calc 540in³',
        );
        expect(
          lastResult(edited('5 0 ft ft × 9 in =', 0, '⌫ ⌫ in in')),
          'Calc 450in³',
        );
        expect(
          lastResult(edited('5 0 in in × 9 ft =', 1, '⌫ in')),
          'Calc 450in³',
        );
      });

      test('0.5in² × 1 = reads Calc 0ft² until CA-1236 brings the words '
          '"Under 0.01ft²" (row 336 writes a scaled in² area in ft²)', () {
        final tape = press(const Tape(), '0 . 5 in in × 1');
        expect(calc(tape), '0ft²');
        expect(lastResult(press(tape, '=')), 'Calc 0ft²');
      });
    });

    group('millimetres on the tape: the comma only on a result (row 344; '
        'answer Q53)', () {
      test('1m + 1mm = and 1mm + 1m = both land Calc 1,001mm (row 344)', () {
        for (final keys in ['1 m + 1 mm =', '1 mm + 1 m =']) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc 1,001mm',
            reason: keys,
          );
        }
      });

      test('a typed 1001mm keeps no comma on the tape, while its result '
          'has one', () {
        final tape = press(const Tape(), '1 0 0 1 mm + 0 mm =');
        expect((tape.chips.first as ValueChip).entry.text, '1001mm');
        expect(lastResult(tape), 'Calc 1,001mm');
      });
    });

    group('errors', () {
      test('78lbs ÷ 12ft = lands a Dimension Error chip (S18)', () {
        final tape = press(const Tape(), '7 8 lbs ÷ 1 2 ft');
        expect(tape.runningTotal, isA<ChainFailed>());
        final failed = tape.runningTotal as ChainFailed;
        expect(failed.error, CalculationError.dimensionError);
        expect(failed.left, const Weight(7800, unit: Unit.pound));
        expect(failed.operator, Operator.divide);
        expect(
          failed.right,
          const Length(12 * Length.ticksPerFoot, unit: Unit.foot),
        );
        final landed = press(tape, '=');
        expect(
          landed.chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
        expect((landed.chips[1] as ValueChip).isActive, isFalse);
        expect(landed.active, isNull);
        expect(landed.runningTotal, const ChainEmpty());
        expect(
          landed.pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
        );
      });

      test('a failed chain does not break the chain typed after it', () {
        final tape = press(const Tape(), '5 lbs + 1 2 ft [Width] 5 ft × 3');
        expect(calc(tape), '15ft 0in');
        expect(lastResult(press(tape, '=')), 'Calc 15ft 0in');
      });

      test('rule 4.12: = works again after an error chip', () {
        final divided = press(const Tape(), '5 ÷ 0 =');
        expect(lastResult(press(divided, '4 =')), 'Calc 1.25');
        final mismatched = press(const Tape(), '7 8 lbs ÷ 1 2 ft =');
        expect(lastResult(press(mismatched, '3 ft × 4 ft =')), 'Calc 12ft²');
      });

      test(
        'a fraction after whole inches closes as inches by itself (CA-1235)',
        () {
          final sum = press(const Tape(), '5 ft 7 in 1 / 2 + 1 8 ft 8 in =');
          expect((sum.chips.first as ValueChip).entry.text, '5ft 7-1/2in');
          expect(lastResult(sum), 'Calc 24ft 3-1/2in');
          final withInch = press(
            const Tape(),
            '5 ft 7 in 1 / 2 in + 1 8 ft 8 in =',
          );
          expect((withInch.chips.first as ValueChip).entry.text, '5ft 7-1/2in');
          expect(lastResult(withInch), 'Calc 24ft 3-1/2in');
          expect(
            lastResult(press(const Tape(), '4 ft × 0 . 7 5 =')),
            'Calc 3ft 0in',
          );
        },
      );

      test('a fraction with no unit key cannot be left (CA-1235)', () {
        const refused = TapeEntryRefused(EntryRefusal.fractionNeedsUnit);
        final alone = press(const Tape(), '4 ft × 1 / 2');
        expect(alone.pressOperator(Operator.add), refused);
        expect(alone.pressEquals(), refused);
        expect(alone.pressFunctionKey('Width'), refused);
        expect(alone.pressBracket(), refused);
        for (final keys in ['1 / 2', '5 ft 1 / 2', '7 . 5 in 1 / 2']) {
          expect(
            press(const Tape(), keys).pressOperator(Operator.add),
            refused,
            reason: keys,
          );
        }
      });

      test('a mixed chain follows the System of units setting (CA-1233)', () {
        expect(
          lastResult(press(const Tape(), '1 2 ft + 1 m =')),
          'Calc 15ft 3-3/8in',
        );
        const metric = CalculatorPreferences(system: MeasurementSystem.metric);
        expect(
          lastResult(press(const Tape(preferences: metric), '1 m + 1 2 ft =')),
          'Calc 4.66m',
        );
      });

      test('12lbs ÷ 0ft is a Dimension Error, not a division by zero', () {
        final landed = press(const Tape(), '1 2 lbs ÷ 0 ft =');
        expect(
          landed.chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
      });

      test('a metric chain answers in the unit it was typed in', () {
        // 2cm × 3cm is exactly 6cm² (CA-1190), in centimetres rather than
        // 0m².
        final landed = press(const Tape(), '2 cm × 3 cm =');
        expect(lastResult(landed), 'Calc 6cm²');
        expect(
          (landed.chips.last as ResultChip).value,
          isA<Area>().having((area) => area.unit, 'unit', Unit.centimetre),
        );
      });

      test('the mismatch is not just division: 78 + 12ft (S73)', () {
        final landed = press(const Tape(), '7 8 + 1 2 ft =');
        expect(
          landed.chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
      });

      test('a length past the tick limit lands an out-of-range error chip, '
          'in a sum and in a product', () {
        String typed(String digits) => digits.split('').join(' ');
        final summed = press(
          const Tape(),
          '${typed('99999999999999')} ft + 1 ft =',
        );
        expect(summed.chips.last, const ErrorChip(CalculationError.outOfRange));
        final multiplied = press(
          const Tape(),
          '${typed('1844674407370955')} in × 1 =',
        );
        expect(
          multiplied.chips.last,
          const ErrorChip(CalculationError.outOfRange),
        );
      });

      test('÷ 0 lands its own error and reopens the divisor empty', () {
        final landed = press(const Tape(), '5 ÷ 0 =');
        expect(landed.chips, const [
          ValueChip(entry: EntryBuffer([Token(digits: '5')]), isActive: false),
          ErrorChip(CalculationError.divisionByZero),
          ValueChip(operator: Operator.divide),
        ]);
        expect(landed.endsWithError, isFalse);
        expect(landed.runningTotal, const ChainEmpty());
        expect(
          landed.pressEquals(),
          const TapeRefused(TapeRefusal.operatorNeedsANumber),
        );
      });

      test('the next number is the new divisor: 5 ÷ 0 = 2 = is Calc 2.5', () {
        final retyped = press(const Tape(), '5 ÷ 0 = 2');
        expect(calc(retyped), '2.5');
        expect(lastResult(press(retyped, '=')), 'Calc 2.5');
        expect(lastResult(press(const Tape(), '5 ÷ 0 = + 3 =')), 'Calc 8');
      });

      test('a named divisor keeps its name when it is reopened', () {
        final landed = press(const Tape(), '5 ft ÷ [Width] 0 ft =');
        expect(
          landed.active,
          const ValueChip(key: 'Width', operator: Operator.divide),
        );
      });

      test('⌫ after ÷ 0 drops the error chip and keeps the divisor open', () {
        final repaired = press(const Tape(), '5 ÷ 0 = ⌫');
        expect(repaired.chips, const [
          ValueChip(entry: EntryBuffer([Token(digits: '5')]), isActive: false),
          ValueChip(operator: Operator.divide),
        ]);
        expect(repaired.endsWithError, isFalse);
        expect(lastResult(press(repaired, '2 =')), 'Calc 2.5');
        final dividend = press(repaired, '⌫');
        expect(dividend.active!.entry.text, '5');
        expect(lastResult(press(dividend, '× 2 =')), 'Calc 10');
      });

      test('⌫ on a bare chip typed after an error chip keeps the error', () {
        final emptied = press(const Tape(), '5 ÷ 0 + 3 = 2 ⌫ ⌫');
        expect(
          emptied.chips.last,
          const ErrorChip(CalculationError.divisionByZero),
        );
      });

      test('a second 0 under the reopened divisor keeps one error chip', () {
        final again = press(const Tape(), '5 ÷ 0 = 0 =');
        expect(again.chips, const [
          ValueChip(entry: EntryBuffer([Token(digits: '5')]), isActive: false),
          ErrorChip(CalculationError.divisionByZero),
          ValueChip(operator: Operator.divide),
        ]);
        expect(lastResult(press(again, '2 =')), 'Calc 2.5');
      });

      test('an operator on the reopened divisor drops the error chip', () {
        final changedOperator = press(const Tape(), '5 ÷ 0 = ×');
        expect(changedOperator.chips, const [
          ValueChip(entry: EntryBuffer([Token(digits: '5')]), isActive: false),
          ValueChip(operator: Operator.multiply),
        ]);
        expect(lastResult(press(changedOperator, '2 =')), 'Calc 10');
      });

      test(
        'a ÷ 0 that is not the last step lands the error chip at the end',
        () {
          for (final keys in ['5 ÷ 0 + 3 =', '5 ÷ 0 ÷ 0 =']) {
            final landed = press(const Tape(), keys);
            expect(
              landed.chips.last,
              const ErrorChip(CalculationError.divisionByZero),
              reason: keys,
            );
            expect(landed.active, isNull, reason: keys);
          }
        },
      );

      test('an operator after a Dimension Error is refused', () {
        final mismatched = press(const Tape(), '7 8 lbs ÷ 1 2 ft =');
        expect(
          mismatched.pressOperator(Operator.multiply),
          const TapeRefused(TapeRefusal.typeAValueFirst),
        );
      });

      test('the repair is only for ÷ 0 and only through its own ÷', () {
        const five = ValueChip(
          entry: EntryBuffer([Token(digits: '5')]),
          isActive: false,
        );
        const afterDimensionError = Tape(
          chips: [
            five,
            ErrorChip(CalculationError.dimensionError),
            ValueChip(operator: Operator.divide),
          ],
        );
        expect(
          afterDimensionError.backspace(),
          const TapeChanged(
            Tape(chips: [five, ErrorChip(CalculationError.dimensionError)]),
          ),
        );
        expect(
          afterDimensionError.pressOperator(Operator.multiply),
          const TapeChanged(
            Tape(
              chips: [
                five,
                ErrorChip(CalculationError.dimensionError),
                ValueChip(operator: Operator.multiply),
              ],
            ),
          ),
        );
        const addedAfterDivisionByZero = Tape(
          chips: [
            five,
            ErrorChip(CalculationError.divisionByZero),
            ValueChip(operator: Operator.add),
          ],
        );
        expect(
          addedAfterDivisionByZero.backspace(),
          const TapeChanged(
            Tape(chips: [five, ErrorChip(CalculationError.divisionByZero)]),
          ),
        );
      });

      test('a bracket worth zero is not reopened', () {
        var tape = press(const Tape(), '5 ÷');
        tape = (tape.pressBracket() as TapeChanged).tape;
        tape = press(tape, '0');
        tape = (tape.pressBracket() as TapeChanged).tape;
        final landed = press(tape, '=');
        expect(
          landed.chips.last,
          const ErrorChip(CalculationError.divisionByZero),
        );
        expect(landed.chips[1], isA<BracketChip>());
      });

      test('backspace performs surgery on the error and = answers (S72)', () {
        final repaired = press(const Tape(), '7 8 lbs ÷ 1 2 ft = ⌫ ⌫');
        expect(repaired.active!.entry.text, '12');
        expect(calc(repaired), '6.5lbs');
        expect(lastResult(press(repaired, '=')), 'Calc 6.5lbs');
      });
    });
  });

  group('ChainEvaluator', () {
    const evaluator = ChainEvaluator();

    test('folds nothing on an empty tape', () {
      final empty = evaluator.fold(<TapeChip>[]);
      expect(empty, const ChainEmpty());
      expect(empty.hashCode, const ChainEmpty().hashCode);
    });

    test('stops at a value that cannot be read yet', () {
      const chips = [
        ValueChip(
          entry: EntryBuffer([Token(digits: '2', unit: Unit.foot)]),
          isActive: false,
        ),
        ValueChip(
          operator: Operator.add,
          entry: EntryBuffer([
            Token(digits: '18', unit: Unit.foot),
            Token(digits: '8'),
          ]),
        ),
      ];
      expect(evaluator.fold(chips), const ChainEmpty());
    });

    test('a number typed after a Calc starts its own chain with no steps, '
        'so = on it alone computes nothing', () {
      final typed = press(const Tape(), '2 + 3 = 7');
      expect(typed.runningTotal, const ChainValue(Scalar(7), steps: 0));
      expect(typed.pressEquals(), isA<TapeRefused>());
    });

    test('a result restarts the count of steps', () {
      const chips = [
        ResultChip(key: 'Calc', value: Scalar(3)),
        ValueChip(
          operator: Operator.multiply,
          entry: EntryBuffer([Token(digits: '89')]),
        ),
      ];
      expect(evaluator.fold(chips), const ChainValue(Scalar(267), steps: 1));
    });

    test('a result chip carrying an operator continues the chain', () {
      const chips = [
        ValueChip(entry: EntryBuffer([Token(digits: '2')]), isActive: false),
        ResultChip(key: 'Area', value: Scalar(3), operator: Operator.add),
      ];
      expect(evaluator.fold(chips), const ChainValue(Scalar(5), steps: 1));
    });

    test('only ÷ 0 continues the chain, and only through its own ÷; any '
        'other chip with an operator after an error chip folds to nothing', () {
      const five = ValueChip(
        entry: EntryBuffer([Token(digits: '5')]),
        isActive: false,
      );
      const twoDividing = ValueChip(
        operator: Operator.divide,
        entry: EntryBuffer([Token(digits: '2')]),
      );
      const twoAdded = ValueChip(
        operator: Operator.add,
        entry: EntryBuffer([Token(digits: '2')]),
      );
      expect(
        evaluator.fold(const [
          five,
          ErrorChip(CalculationError.dimensionError),
          twoDividing,
        ]),
        const ChainEmpty(),
      );
      expect(
        evaluator.fold(const [
          five,
          ErrorChip(CalculationError.divisionByZero),
          twoAdded,
        ]),
        const ChainEmpty(),
      );
      expect(
        evaluator.fold(const [
          five,
          ErrorChip(CalculationError.divisionByZero, replacesAResult: true),
          twoDividing,
        ]),
        const ChainEmpty(),
        reason: 'an error an edit left in place of a result reopens no divisor',
      );
      expect(
        evaluator.fold(const [
          five,
          ErrorChip(CalculationError.divisionByZero),
          twoDividing,
        ]),
        const ChainValue(Scalar(2.5), steps: 1),
      );
    });

    test('a result with no operator after an error chip starts a new chain, '
        'and one that carries an operator folds to nothing', () {
      const five = ValueChip(
        entry: EntryBuffer([Token(digits: '5')]),
        isActive: false,
      );
      const error = ErrorChip(CalculationError.divisionByZero);
      expect(
        evaluator.fold(const [
          five,
          error,
          ResultChip(key: 'Area', value: Scalar(3)),
        ]),
        const ChainValue(Scalar(3), steps: 0),
      );
      expect(
        evaluator.fold(const [
          five,
          error,
          ResultChip(key: 'Area', value: Scalar(3), operator: Operator.add),
        ]),
        const ChainEmpty(),
      );
    });

    test('a failed step is the fold until a chip with no operator', () {
      const pounds = ValueChip(
        entry: EntryBuffer([Token(digits: '5', unit: Unit.pound)]),
        isActive: false,
      );
      const feet = ValueChip(
        operator: Operator.add,
        entry: EntryBuffer([Token(digits: '12', unit: Unit.foot)]),
        isActive: false,
      );
      const three = ValueChip(
        operator: Operator.multiply,
        entry: EntryBuffer([Token(digits: '3')]),
      );
      expect(evaluator.fold(const [pounds, feet, three]), isA<ChainFailed>());
      expect(
        evaluator.fold(const [pounds, feet, pounds, three]),
        const ChainValue(Weight(1500, unit: Unit.pound), steps: 1),
      );
    });

    test('outcomes compare by what they carry', () {
      final steps = int.parse('1');
      expect(
        ChainValue(const Scalar(20), steps: steps),
        const ChainValue(Scalar(20), steps: 1),
      );
      // ignore: prefer_const_constructors
      final failed = ChainFailed(
        CalculationError.dimensionError,
        left: const Scalar(1),
        operator: Operator.add,
        right: const Scalar(2),
      );
      expect(
        failed,
        const ChainFailed(
          CalculationError.dimensionError,
          left: Scalar(1),
          operator: Operator.add,
          right: Scalar(2),
        ),
      );
      expect(
        ChainEvaluator(parser: QuantityParser(poundsPerTon: int.parse('2000'))),
        evaluator,
      );
    });
  });
}
