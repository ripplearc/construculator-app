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
        'acre' => current.pressUnit(Unit.acre),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '/' => current.typeFraction(),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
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

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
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

  Quantity? storedOf(Tape tape) =>
      (tape.chips.last as ValueChip).value(tape.parser);

  String textOf(Tape tape) => (tape.chips.last as ValueChip).entry.text;

  Tape inYards(Tape tape) => changed(tape.pressUnit(Unit.yard));

  Tape carryOnTimes(Tape tape, String factor) => press(tape, '× $factor =');

  group('Tape chain', () {
    group('CA-1638: no shown text is read back into a value (rule B3)', () {
      test('test row 124: 2ft³ written in yards, then × 27, is 2yd³ and not '
          'the 1.998yd³ of its shown 0.074', () {
        final shown = inYards(press(const Tape(), '2 ft × 1 ft × 1 ft ='));
        expect(lastResult(shown), 'Calc 0.074yd³');
        expect(lastResult(carryOnTimes(shown, '2 7')), 'Calc 2yd³');
        expect(
          lastResult(carryOnTimes(shown, '2 7 0')),
          'Calc 20yd³',
          reason: '0.074 × 270 would read 19.98yd³',
        );
      });

      test('test row 125: 12ft² written in yards as 1.33yd² and raised by '
          'the next Yards is 36ft³, never the 35.91ft³ of those digits', () {
        final raised = press(const Tape(), '1 2 ft ft yd yd × 1 =');
        expect(lastResult(raised), 'Calc 1.33yd³');
        expect(lastResult(changed(raised.pressUnit(Unit.foot))), 'Calc 36ft³');
      });

      test('test row 125 from the strip chip: 12ft² accepted as 1.33yd² and '
          'raised by [Yards] is 36ft³, never 1.33 × 27 = 35.91ft³', () {
        final typed = press(const Tape(), '1 2 ft ft');
        final accepted = changed(
          typed.acceptConversion(const Area(12.0 * 768 * 768, unit: Unit.yard)),
        );
        final raised = press(accepted, 'yd × 1 =');
        expect(lastResult(changed(raised.pressUnit(Unit.foot))), 'Calc 36ft³');
      });

      test('1ft written as 0.33yd and raised by [Yards] is 3ft², also ten '
          'times over', () {
        final raised = press(const Tape(), '1 ft yd yd × 1 0 =');
        expect(
          lastResult(changed(raised.pressUnit(Unit.foot))),
          'Calc 30ft²',
          reason: '0.33 × 9 × 10 would read 29.7ft²',
        );
      });

      test('⌫ on a raised chip takes the power off the stored value too: '
          '12ft² raised in yards to 36ft³ is 12ft² again, never the '
          '11.997ft² of 1.333yd²', () {
        final area = press(const Tape(), '1 2 ft ft yd');
        final volume = press(area, 'yd');
        final lowered = changed(volume.backspace());
        expect((storedOf(volume)! as Volume).cubicFeet, closeTo(36, 1e-9));
        expect((storedOf(lowered)! as Area).squareFeet, closeTo(12, 1e-9));
        expect(textOf(lowered), textOf(area));
        final raisedAgain = press(lowered, 'yd × 1 =');
        expect(
          lastResult(changed(raisedAgain.pressUnit(Unit.foot))),
          'Calc 36ft³',
          reason: 'the digits 1.333 would read 35.99ft³',
        );
      });

      test('⌫ on a raised length gives the length back: 1ft raised in yards '
          'to 3ft² is 1ft again, never the 0.999ft of 0.333yd', () {
        final raised = press(const Tape(), '1 ft yd yd');
        final lowered = changed(raised.backspace());
        expect(storedOf(lowered), const Length(768, unit: Unit.yard));
        expect(lastResult(press(lowered, '× 3 0 =')), 'Calc 10yd');
      });

      test('⌫ on a chip that was typed and not converted reads its digits, as '
          'before: 12ft³ is 12ft², 12ft and 12', () {
        final cubed = press(const Tape(), '1 2 ft ft ft');
        final squared = changed(cubed.backspace());
        expect((storedOf(squared)! as Area).squareFeet, closeTo(12, 1e-9));
        final feet = changed(squared.backspace());
        expect(storedOf(feet), const Length(12 * 768, unit: Unit.foot));
        expect(storedOf(changed(feet.backspace())), const Scalar(12));
      });

      test('⌫ on a typed chip keeps what was typed to the last part, though '
          'a raise stores its value: 0.1m, 3mm and 0.1in are no whole number '
          'of ticks', () {
        for (final (keys, amount) in [
          ('. 1 m m ⌫', '. 1 m'),
          ('3 mm mm ⌫', '3 mm'),
          ('. 1 in in ⌫', '. 1 in'),
          ('. 1 m m m ⌫ ⌫', '. 1 m'),
          ('. 0 0 0 0 0 1 mm mm mm ⌫ ⌫', '. 0 0 0 0 0 1 mm'),
          ('. 1 m m m ⌫', '. 1 m m'),
          ('4 cm cm cm ⌫ ⌫', '4 cm'),
        ]) {
          expect(
            storedOf(press(const Tape(), keys)),
            storedOf(press(const Tape(), amount)),
            reason: keys,
          );
        }
        final left = press(const Tape(), '. 1 m m ⌫ − . 1 m =');
        expect(
          left.chips.last,
          isA<ResultChip>().having(
            (result) => result.value,
            'value',
            isA<Length>().having((length) => length.preciseTicks, 'ticks', 0),
          ),
        );
      });

      test('a unit key pressed again after ⌫ puts back the power with the '
          'value it had: 12ft² in yards raises to 36ft³ after ⌫, and a typed '
          '0.1m² is 0.1m by 0.1m again', () {
        final converted = press(const Tape(), '1 2 ft ft yd ⌫ yd yd');
        expect((storedOf(converted)! as Volume).cubicFeet, closeTo(36, 1e-9));
        expect(
          storedOf(press(const Tape(), '. 1 m m ⌫ m')),
          storedOf(press(const Tape(), '. 1 m m')),
        );
      });

      test('⌫ on a converted chip lowered to a part of a tick keeps the part: '
          '0.1in² read in feet is about half a tick, not a whole one', () {
        final area = press(const Tape(), '. 1 in in ft');
        final lowered = press(area, '⌫');
        final stored = storedOf(lowered)! as Length;
        final expected = (storedOf(area)! as Area).squareTicks / 768;
        expect(stored.preciseTicks, closeTo(expected, 1 / 512));
        expect(stored.preciseTicks, isNot(stored.ticks));
      });

      test('⌫ that takes off a unit with no power reads the digits: 0.0003 '
          'of 12ft² in acres, 144 of 12ft³ in board feet', () {
        expect(
          storedOf(press(const Tape(), '1 2 ft ft acre ⌫')),
          const Scalar(0.0003),
        );
        expect(
          storedOf(press(const Tape(), '1 2 ft ft ft bf ⌫')),
          const Scalar(144),
        );
      });

      test('a chip reopened inside a chain is raised from its stored value '
          'too', () {
        final product = press(const Tape(), '1 ft yd × 8 ft =');
        final reopened = changed(product.tapChip(0));
        final raised = changed(reopened.pressUnit(Unit.yard));
        expect(
          lastResult(raised),
          'Calc 24ft³',
          reason: '0.33 × 9 × 8 would read 23.76ft³',
        );
      });
    });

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

      test('scalar × length: 78 × 56ft = 4,368ft 0in (S14)', () {
        final tape = press(const Tape(), '7 8 × 5 6 ft');
        expect(calc(tape), '4,368ft 0in');
        expect(lastResult(press(tape, '=')), 'Calc 4,368ft 0in');
      });

      test('length ÷ length: 36ft ÷ 12ft = 3 (S15)', () {
        expect(lastResult(press(const Tape(), '3 6 ft ÷ 1 2 ft =')), 'Calc 3');
      });

      test('the Calc is offered as soon as both sides have a value', () {
        final tape = press(const Tape(), '2 0 0 ft × 8 0');
        expect(calc(tape), '16,000ft 0in');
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
        expect(activeOf(tape).operator, Operator.multiply);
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

      test('2in² × 3 = lands Calc 0.042ft² (row 336)', () {
        final tape = press(const Tape(), '2 in in × 3');
        expect(calc(tape), '0.042ft²');
        expect(lastResult(press(tape, '=')), 'Calc 0.042ft²');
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

      test('0.5in² × 1 = reads Calc 0.0035ft² (row 336 writes a scaled in² '
          'area in ft²)', () {
        final tape = press(const Tape(), '0 . 5 in in × 1');
        expect(calc(tape), '0.0035ft²');
        expect(lastResult(press(tape, '=')), 'Calc 0.0035ft²');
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

      test('a number past 19,999,999.99 cannot be typed, and a length sum past '
          '19,999,999.99 lands an out-of-range error chip', () {
        String typed(String digits) => digits.split('').join(' ');
        expect(
          press(const Tape(), typed('9999999')).typeDigit('9'),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
        expect(
          press(const Tape(), '${typed('19999999')} ft + 1 ft =').chips.last,
          const ErrorChip(CalculationError.outOfRange),
        );
      });

      test('B6: the sixteenth typed digit is refused on the tape, under a key '
          'too, and a fifteen-digit difference still computes exactly', () {
        String typed(String digits) => digits.split('').join(' ');
        const tooMany = TapeEntryRefused(EntryRefusal.tooManyDigits);
        expect(
          press(const Tape(), typed('9999999.99999999')).typeDigit('9'),
          tooMany,
        );
        expect(
          press(const Tape(), typed('1.00000000000000')).typeDigit('1'),
          tooMany,
        );
        expect(
          press(
            const Tape(),
            '[Length] ${typed('1.00000000000000')}',
          ).typeDigit('1'),
          tooMany,
        );
        final difference = press(
          const Tape(),
          '${typed('9999999.99999999')} − ${typed('9999999.9999999')} =',
        );
        final tiny = (difference.chips.last as ResultChip).value as Scalar;
        expect(tiny.value, 9e-8);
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
        expect(activeOf(repaired).entry.text, '12');
        expect(calc(repaired), '6.5lbs');
        expect(lastResult(press(repaired, '=')), 'Calc 6.5lbs');
      });
    });
  });

  group('Tape very large and very small answers (CA-1236)', () {
    String landed(Tape tape) {
      if (tape.chips.last case ResultChip(:final value)) {
        return formatter.format(value);
      }
      throw StateError('the tape does not end on a result: ${tape.chips}');
    }

    test('9999999 × 9999999 = lands Too large, and ⌫ reopens the number', () {
      final typed = press(const Tape(), '9 9 9 9 9 9 9 × 9 9 9 9 9 9 9');
      expect(
        typed.runningTotal,
        ChainFailed(
          CalculationError.outOfRange,
          left: const Scalar(9999999),
          operator: Operator.multiply,
          right: const Scalar(9999999),
          leftChip: typed.chips.first as ValueChip,
          rightChip: typed.chips.last as ValueChip,
        ),
      );
      final landed = press(typed, '=');
      expect(landed.chips.last, const ErrorChip(CalculationError.outOfRange));
      final repaired = press(landed, '⌫');
      expect(repaired.chips, typed.chips);
      expect(activeOf(repaired).entry.text, '9999999');
    });

    test('a volume answer is judged in the cubic yards it lands in, and the '
        'chain goes on from it: 27,000,000ft³ is 1,000,000yd³ under Imperial '
        '(row 589 Case 4) and Too large in cubic feet under Metric', () {
      const keys = '1 0 0 0 ft × 1 0 0 0 ft × 2 7 ft =';
      final large = press(const Tape(), keys);
      expect(lastResult(large), 'Calc 1,000,000yd³');
      expect(lastResult(press(large, '× 2 =')), 'Calc 2,000,000yd³');
      expect(
        press(large, '× 2 0 =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
      const metric = Tape(
        preferences: CalculatorPreferences(system: MeasurementSystem.metric),
      );
      expect(
        press(metric, keys).chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
    });

    test('19,999,999.99 is shown, a cent more is Too large', () {
      final edge = press(const Tape(), '1 9 9 9 9 9 9 9 . 9 8 + 0 . 0 1');
      expect(calc(edge), '19,999,999.99');
      expect(
        press(const Tape(), '1 9 9 9 9 9 9 9 . 9 9 + 0 . 0 1 =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
    });

    test('the limit is the number the answer shows', () {
      String typed(String number) => number.split('').join(' ');
      expect(
        press(
          const Tape(),
          '${typed('19999999')} mm + 0 . 9 9 6 mm =',
        ).chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
      expect(
        landed(
          press(const Tape(), '0 − ${typed('19999999.99')} − 0 . 0 0 4 ='),
        ),
        '-19,999,999.99',
      );
    });

    test("a ton is read at the tape's ton for the limit", () {
      const keys = '1 9 0 0 0 0 0 0 ton + 0 ton =';
      expect(
        press(const Tape(), '1 9 9 9 9 9 9 9 ton + 1 ton =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
      expect(
        press(
          const Tape(
            preferences: CalculatorPreferences(
              tonDefinition: TonDefinition.longTon,
            ),
          ),
          keys,
        ).chips.last,
        isA<ResultChip>(),
      );
    });

    test('the limit is in the unit shown, which never changes by itself', () {
      expect(
        press(const Tape(), '1 0 0 0 0 0 0 0 ft × 2 =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
      expect(
        landed(press(const Tape(), '9 9 9 9 9 9 9 ft × 2 =')),
        '19,999,998ft 0in',
      );
      expect(
        press(const Tape(), '5 0 0 0 0 0 0 yd × 4 =').chips.last,
        const ErrorChip(CalculationError.outOfRange),
      );
    });

    test(
      'a length under the rounding reads in words, a true zero does not',
      () {
        expect(
          landed(press(const Tape(), '5 ft 1 / 6 4 in − 5 ft =')),
          'Under 1/16in',
        );
        expect(
          landed(press(const Tape(), '5 ft − 5 ft 1 / 6 4 in =')),
          'Below zero',
        );
        expect(landed(press(const Tape(), '5 ft − 5 ft =')), '0ft 0in');
      },
    );

    test(
      'Section 6: a true zero reads 0, not "Under": an area or a volume made '
      'from lengths less the same area typed is zero within float noise',
      () {
        expect(
          landed(press(const Tape(), '2 . 5 m × 2 . 5 m − 6 . 2 5 m m =')),
          '0m²',
        );
        expect(
          landed(press(const Tape(), '4 . 2 m × 3 . 1 m − 1 3 . 0 2 m m =')),
          '0m²',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 0 m × 1 0 0 0 m − 1 0 0 0 0 0 0 m m ='),
          ),
          '0m²',
        );
        expect(
          landed(press(const Tape(), '1 m × 1 m × 1 m − 1 m m m =')),
          '0m³',
        );
        expect(
          landed(
            press(const Tape(), '2 . 5 m × 2 . 5 m − 6 . 2 4 9 9 9 9 m m ='),
          ),
          'Under 0.0001m²',
          reason: 'a real tiny difference still reads in words',
        );
      },
    );

    test(
      'B14: a true zero reads 0 when the rounding error came from an earlier '
      'step of the chain, and a real small difference still reads in words',
      () {
        expect(
          landed(press(const Tape(), '3 m × 4 m − 1 1 . 9 m m − 0 . 1 m m =')),
          '0m²',
        );
        expect(
          landed(press(const Tape(), '1 0 0 m m − 9 9 . 9 m m − 0 . 1 m m =')),
          '0m²',
        );
        expect(
          landed(
            press(const Tape(), '1 0 yd yd − 9 . 9 yd yd − 0 . 1 yd yd ='),
          ),
          '0yd²',
        );
        expect(
          landed(
            press(
              const Tape(),
              '1 0 yd yd yd − 9 . 9 yd yd yd − 0 . 1 yd yd yd =',
            ),
          ),
          '0yd³',
        );
        expect(
          landed(press(const Tape(), '1 0 0 0 kg − 9 9 9 . 9 kg − 0 . 1 kg =')),
          '0kg',
        );
        expect(
          landed(press(const Tape(), '0 . 0 2 m × 0 . 0 2 m =')),
          '0.0004m²',
        );
        expect(
          landed(press(const Tape(), '1 0 0 0 kg − 9 9 9 . 9 9 9 kg =')),
          '0.001kg',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 0 kg − 9 9 9 . 9 kg − 0 . 0 5 kg ='),
          ),
          '0.05kg',
        );
        expect(
          landed(
            press(
              const Tape(),
              '1 0 0 0 kg − 9 9 9 . 9 kg − 0 . 0 9 9 9 9 kg =',
            ),
          ),
          'Under 0.0001kg',
          reason: '0.00001kg after a 1,000kg step is far above the noise',
        );
        expect(
          landed(press(const Tape(), '1 0 0 0 ft − 9 9 9 . 9 ft − 0 . 1 ft =')),
          '0ft 0in',
        );
        expect(
          landed(press(const Tape(), '1 0 0 0 − 9 9 9 . 9 − 0 . 1 =')),
          '0',
        );
      },
    );

    test(
      'B14: the totals inside a bracket and those of the chain a result '
      'ended count as values the chain has seen, so their residue reads 0',
      () {
        expect(
          landed(
            press(const Tape(), '0 . 1 m m − ( 1 0 0 m m − 9 9 . 9 m m ( ='),
          ),
          '0m²',
        );
        expect(
          landed(
            press(const Tape(), '( 1 0 0 m m − 9 9 . 9 m m ( − 0 . 1 m m ='),
          ),
          '0m²',
        );
        expect(
          landed(
            press(
              const Tape(),
              '0 . 2 m m − ( 1 0 0 m m − 9 9 . 9 m m ( − 0 . 1 m m =',
            ),
          ),
          '0m²',
          reason: 'the bracket\'s totals still count a step later',
        );
        expect(
          landed(
            press(const Tape(), '0 . 1 kg − ( 1 0 0 0 kg − 9 9 9 . 9 kg ( ='),
          ),
          '0kg',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 m m − 9 9 . 9 m m = − 0 . 1 m m ='),
          ),
          '0m²',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 0 kg − 9 9 9 . 9 kg = − 0 . 1 kg ='),
          ),
          '0kg',
        );
        expect(
          landed(press(const Tape(), '( 0 . 0 2 m × 0 . 0 2 m ( =')),
          '0.0004m²',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 0 kg − ( 9 9 9 . 9 kg + 0 . 0 5 kg ( ='),
          ),
          '0.05kg',
        );
        expect(
          landed(
            press(const Tape(), '1 0 0 0 kg − 9 9 9 . 9 kg = − 0 . 0 5 kg ='),
          ),
          '0.05kg',
        );
      },
    );

    test('a real value made tiny by a division is no rounding error, however '
        'large the number it was made from', () {
      const large = '9 9 9 9 9 9 9';
      const dividedAway = '÷ $large ÷ $large ÷ $large';
      const multipliedBack = '× $large × $large × $large =';
      for (final (keys, answer) in [
        ('1 $dividedAway + 0 $multipliedBack', '1'),
        ('1 $dividedAway − 0 $multipliedBack', '1'),
        ('( 1 $dividedAway + 0 ( $multipliedBack', '1'),
        ('1 $dividedAway + ( 1 $dividedAway ( $multipliedBack', '2'),
        ('1 lbs $dividedAway + 0 lbs $multipliedBack', '1lbs'),
        ('( 1 lbs $dividedAway ( − 0 lbs $multipliedBack', '1lbs'),
      ]) {
        expect(landed(press(const Tape(), keys)), answer, reason: keys);
      }
    });

    test('the rounding error of an earlier step still reads 0 after a '
        'product, a quotient, a bracket or a Calc', () {
      const residue = '9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg';
      for (final keys in [
        '$residue × 2 − 0 . 2 kg =',
        '$residue ÷ 2 − 0 . 0 5 kg =',
        '( $residue ( × 2 − 0 . 2 kg =',
        '$residue = × 2 − 0 . 2 kg =',
      ]) {
        expect(landed(press(const Tape(), keys)), '0kg', reason: keys);
      }
    });

    test('an answer a rule worked out does not carry the rounding error of '
        'the chain before it, as a Calc does', () {
      const evaluator = ChainEvaluator();
      const tenthOfAKilogram = Weight(22.0462262, unit: Unit.kilogram);
      final before = press(
        const Tape(),
        '9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg',
      ).chips;
      final after = press(
        const Tape(),
        '1 kg − 0 . 0 9 9 9 9 9 9 9 9 9 kg',
      ).chips.last;
      ChainOutcome lessNearlyAsMuch(String key) => evaluator.fold([
        ...before,
        ResultChip(key: key, value: tenthOfAKilogram),
        after,
      ]);
      expect(
        lessNearlyAsMuch(Tape.calcKey),
        const ChainValue(Weight(0, unit: Unit.kilogram), steps: 1),
      );
      expect(
        lessNearlyAsMuch('Weight'),
        isA<ChainValue>().having(
          (total) => (total.value as Weight).hundredthsOfPound,
          'hundredthsOfPound',
          greaterThan(0),
        ),
      );
      final recalled = evaluator.fold([
        ...before,
        ResultChip(
          key: Tape.calcKey,
          value: Weight(
            tenthOfAKilogram.hundredthsOfPound * 10000,
            unit: Unit.kilogram,
          ),
          operator: Operator.add,
        ),
        press(const Tape(), '1 kg − 1 0 0 0 . 0 9 9 9 kg').chips.last,
      ]);
      expect(
        recalled,
        isA<ChainValue>().having(
          (total) => (total.value as Weight).hundredthsOfPound,
          'a Calc joined as a step brings no error of the chain before it',
          greaterThan(0),
        ),
      );
    });

    test('a real difference after a total near the limit reads in words: '
        'typed areas and weights are exact, so no float-noise band swallows '
        'it (rows 340, 353)', () {
      expect(
        landed(
          press(
            const Tape(),
            '1 9 9 9 9 9 9 9 m m − 1 9 9 9 9 9 9 9 m m '
            '+ 0 . 0 0 0 0 0 0 0 1 m m =',
          ),
        ),
        'Under 0.0001m²',
      );
      expect(
        landed(
          press(
            const Tape(),
            '1 9 9 9 9 9 9 9 m m − 1 9 9 9 9 9 9 9 m m '
            '− 0 . 0 0 0 0 0 0 0 1 m m =',
          ),
        ),
        'Below zero',
      );
      expect(
        landed(
          press(
            const Tape(),
            '1 9 9 9 9 9 9 9 kg − 1 9 9 9 9 9 9 9 kg '
            '+ 0 . 0 0 0 0 0 0 0 1 kg =',
          ),
        ),
        'Under 0.0001kg',
      );
      expect(
        landed(
          press(
            const Tape(),
            '1 9 9 9 9 9 9 9 kg − 1 9 9 9 9 9 9 9 kg '
            '− 0 . 0 0 0 0 0 0 0 1 kg =',
          ),
        ),
        'Below zero',
      );
    });

    test(
      'a ratio of two typed areas is exact, so a true zero after it reads 0, '
      'never a number in scientific form (rows 124, 367)',
      () {
        expect(
          landed(
            press(const Tape(), '1 0 0 m m − 9 9 . 9 m m ÷ 0 . 1 m m − 1 ='),
          ),
          '0',
        );
        expect(
          landed(
            press(
              const Tape(),
              '1 0 0 m m − 9 9 . 9 m m ÷ 0 . 1 m m − 1 = × 1 0 0 0 =',
            ),
          ),
          '0',
        );
        expect(
          landed(press(const Tape(), '1 0 0 kg − 9 9 . 9 kg ÷ 0 . 1 kg − 1 =')),
          '0',
        );
      },
    );

    test('B15: an area ÷ a length, a volume ÷ an area and a volume ÷ a length '
        'keep the exact value, so a metric true zero reads 0 in its unit', () {
      expect(landed(press(const Tape(), '3 m × 4 m ÷ 4 m − 3 m =')), '0m');
      expect(landed(press(const Tape(), '1 2 m m ÷ 4 m − 3 m =')), '0m');
      expect(landed(press(const Tape(), '2 . 5 m m ÷ 0 . 5 m − 5 m =')), '0m');
      expect(landed(press(const Tape(), '1 m m m ÷ 1 m m − 1 m =')), '0m');
      expect(
        landed(press(const Tape(), '1 0 0 cm cm ÷ 1 0 cm − 1 0 cm =')),
        '0cm',
      );
      expect(
        landed(press(const Tape(), '1 0 0 cm × 3 cm ÷ 3 cm − 1 0 0 cm =')),
        '0cm',
      );
      expect(landed(press(const Tape(), '1 2 m m m ÷ 4 m − 3 m m =')), '0m²');
      expect(
        landed(press(const Tape(), '3 m × 4 m ÷ 4 m − 2 . 9 9 9 9 m =')),
        '0.0001m',
        reason: 'a real 0.1mm left over is a number',
      );
      expect(
        landed(press(const Tape(), '3 m × 4 m ÷ 4 m − 2 . 9 9 9 9 9 9 9 m =')),
        'Under 0.0001m',
      );
      expect(
        landed(press(const Tape(), '1 0 m × 1 − 9 . 9 9 9 9 9 9 9 m =')),
        'Under 0.0001m',
      );
      expect(
        landed(press(const Tape(), '3 m × 4 m ÷ 4 m − 3 . 0 0 0 1 m =')),
        '-0.0001m',
      );
      expect(
        landed(press(const Tape(), '3 m × 4 m ÷ 4 m − 3 . 0 0 0 0 1 m =')),
        'Below zero',
      );
    });

    test('B14: a weight too long to keep exactly is a double, and its residue '
        'still reads 0 against the totals the chain, a bracket or the chain '
        'before = reached', () {
      expect(
        landed(
          press(
            const Tape(),
            '9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg − 0 . 1 kg =',
          ),
        ),
        '0kg',
      );
      expect(
        landed(
          press(
            const Tape(),
            '0 . 1 kg − ( 9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg ( =',
          ),
        ),
        '0kg',
      );
      expect(
        landed(
          press(
            const Tape(),
            '( 9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg ( − 0 . 1 kg =',
          ),
        ),
        '0kg',
      );
      expect(
        landed(
          press(
            const Tape(),
            '9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg = − 0 . 1 kg =',
          ),
        ),
        '0kg',
      );
      expect(
        landed(
          press(
            const Tape(),
            '0 kg + 9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg − 0 . 1 kg =',
          ),
        ),
        '0kg',
        reason: 'a total a step reached counts at the steps after it',
      );
      expect(
        landed(
          press(
            const Tape(),
            '0 . 2 kg − ( 9 9 9 9 9 9 9 kg − 9 9 9 9 9 9 8 . 9 kg ( '
            '− 0 . 1 kg =',
          ),
        ),
        '0kg',
        reason: 'the bracket\'s totals still count a step later',
      );
    });

    test('an area under the rounding reads in words', () {
      expect(landed(press(const Tape(), '1 / 8 in × 1 / 8 in =')), '0.0001ft²');
    });

    test('rule 4.15: a typed difference is never rounded away: 9999999 − '
        '9999998.99999 is 0.00001, the same areas read Under, and a '
        'difference in the thirteenth or the fourteenth digit is kept', () {
      expect(
        landed(
          press(const Tape(), '9 9 9 9 9 9 9 − 9 9 9 9 9 9 8 . 9 9 9 9 9 ='),
        ),
        '0.00001',
      );
      expect(
        landed(
          press(
            const Tape(),
            '9 9 9 9 9 9 9 m m − 9 9 9 9 9 9 8 . 9 9 9 9 9 m m =',
          ),
        ),
        'Under 0.0001m²',
      );
      final thirteenth = press(
        const Tape(),
        '1 . 0 0 0 0 0 0 0 0 0 0 0 0 1 − 1 =',
      );
      expect(
        (thirteenth.chips.last as ResultChip).value,
        isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-13, 1e-15)),
      );
      final fourteenth = press(
        const Tape(),
        '9 9 9 9 9 9 9 − 9 9 9 9 9 9 8 . 9 9 9 9 9 9 9 =',
      );
      expect(
        (fourteenth.chips.last as ResultChip).value,
        isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-7, 1e-9)),
      );
      expect(
        landed(
          press(
            const Tape(),
            '9 9 9 9 9 9 9 m m − 9 9 9 9 9 9 8 . 9 9 9 9 9 9 9 m m =',
          ),
        ),
        'Under 0.0001m²',
      );
      final fifteenth = press(
        const Tape(),
        '1 . 0 0 0 0 0 0 0 0 0 0 0 0 0 1 − 1 =',
      );
      expect(
        (fifteenth.chips.last as ResultChip).value,
        isA<Scalar>().having((s) => s.value, 'value', closeTo(1e-14, 1e-16)),
      );
    });

    test('B4: a plain number is kept exactly, so a difference in the '
        'fifteenth or the sixteenth digit is never rounded away', () {
      Scalar result(String keys) =>
          (press(const Tape(), keys).chips.last as ResultChip).value as Scalar;
      String typed(String number) => number.split('').join(' ');
      expect(result('${typed('3.00000000000001')} − 3 =').value, 1e-14);
      expect(result('${typed('5.00000000000001')} − 5 =').value, 1e-14);
      expect(
        result(
          '${typed('9.99999999999999')} − ${typed('9.99999999999998')} =',
        ).value,
        1e-14,
      );
      expect(
        result(
          '${typed('9999999.99999999')} − ${typed('9999999.99999998')} =',
        ).value,
        1e-8,
      );
      expect(
        result(
          '${typed('19999999')} + ${typed('0.00000001')} − ${typed('19999999')} =',
        ).value,
        1e-8,
        reason: 'a difference in the sixteenth digit survives the chain',
      );
      expect(landed(press(const Tape(), '0 . 1 + 0 . 2 − 0 . 3 =')), '0');
      expect(
        landed(press(const Tape(), '0 . 1 × 3 − 0 . 3 =')),
        '0',
        reason: 'a product of exact numbers is exact too',
      );
    });

    test('B9: a ratio of two lengths is exact, so a typed difference after '
        'it is never rounded away, it scales a length back exactly, and it '
        'stays exact through +, −, × and ÷', () {
      String typed(String number) => number.split('').join(' ');
      Scalar last(Tape tape) => (tape.chips.last as ResultChip).value as Scalar;
      Matcher exactly(double number) => isA<Scalar>()
          .having((s) => s.value, 'value', number)
          .having((s) => s.exact, 'exact', isA<Rational>())
          .having((s) => s.exact.toString(), 'exact', isNot('null'));
      final ratio = press(const Tape(), '3 6 ft ÷ 1 2 ft =');
      expect(last(ratio), exactly(3));
      expect(
        last(press(ratio, '− ${typed('3.00000000000001')} =')).value,
        -1e-14,
      );
      expect(
        last(press(ratio, '+ ${typed('0.00000000000001')} =')).value,
        3.00000000000001,
      );
      expect(last(press(ratio, '× 1 =')), exactly(3));
      expect(last(press(ratio, '÷ 1 =')), exactly(3));
      expect(
        lastResult(press(const Tape(), '1 0 ft ÷ 3 ft × 3 ft =')),
        'Calc 10ft 0in',
      );
      expect(last(press(const Tape(), '1 0 ft ÷ 3 ft =')), exactly(10 / 3));
    });

    test('B5: a weight under the rounding reads in words, in tons "Under '
        '0.0001 ton", a true zero does not, and the band leaves the real '
        'difference alone', () {
      expect(
        landed(press(const Tape(), '5 lbs − 4 . 9 9 9 lbs =')),
        '0.001lbs',
      );
      expect(
        landed(press(const Tape(), '4 . 9 9 9 lbs − 5 lbs =')),
        '-0.001lbs',
      );
      for (final (unit, written) in [
        ('lbs', 'lbs'),
        ('kg', 'kg'),
        ('ton', ' ton'),
      ]) {
        expect(
          landed(press(const Tape(), '5 $unit − 4 . 9 9 9 9 9 $unit =')),
          'Under 0.0001$written',
        );
        expect(
          landed(press(const Tape(), '4 . 9 9 9 9 9 $unit − 5 $unit =')),
          'Below zero',
        );
      }
      expect(landed(press(const Tape(), '5 lbs − 5 lbs =')), '0lbs');
      expect(
        landed(press(const Tape(), '5 ton − 4 . 9 9 9 ton =')),
        '0.001 ton',
      );
      expect(landed(press(const Tape(), '5 kg − 4 . 9 9 9 kg =')), '0.001kg');
    });

    test('1 mm + 1 mm = is still 2mm', () {
      expect(landed(press(const Tape(), '1 mm + 1 mm =')), '2mm');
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
