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
        'yd' => current.pressUnit(Unit.yard),
        'm' => current.pressUnit(Unit.metre),
        'in' => current.pressUnit(Unit.inch),
        'cm' => current.pressUnit(Unit.centimetre),
        'lbs' => current.pressUnit(Unit.pound),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '(' => current.pressBracket(),
        '/' => current.typeFraction(),
        '=' => current.pressEquals(),
        '⌫' => current.backspace(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String lastResult(Tape tape) {
    if (tape.chips.last case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('the tape does not end on a result: ${tape.chips}');
  }

  String bracketText(Tape tape) {
    for (final chip in tape.chips.reversed) {
      if (chip case final BracketChip bracket) return bracket.expression;
    }
    throw StateError('no bracket on the tape');
  }

  group('Tape brackets', () {
    group('set the priority', () {
      test('2 + (3 × 4) = 14 where 2 + 3 × 4 = 20 (12.6)', () {
        expect(lastResult(press(const Tape(), '2 + ( 3 × 4 ( =')), 'Calc 14');
        expect(lastResult(press(const Tape(), '2 + 3 × 4 =')), 'Calc 20');
      });

      test('the inside runs left to right too: 2 × (1 + 2 × 3) = 18', () {
        expect(
          lastResult(press(const Tape(), '2 × ( 1 + 2 × 3 ( =')),
          'Calc 18',
        );
      });

      test('a bracket in a chain with a unit: 4ft × (3 + 2) = 20ft (12.7)', () {
        expect(
          lastResult(press(const Tape(), '4 ft × ( 3 + 2 ( =')),
          'Calc 20ft 0in',
        );
      });

      test('a bracket closes to a value of any dimension', () {
        expect(
          lastResult(press(const Tape(), '( 3 ft + 2 ft ( × 4 ft =')),
          'Calc 20ft²',
        );
        expect(
          lastResult(
            press(const Tape(), '( 8 ft + 4 ft ( × 9 ft ÷ 3 2 ft ft ='),
          ),
          'Calc 3.38',
        );
      });

      test('a chain can hold several brackets: (1 + 2) × (3 + 4) = 21', () {
        expect(
          lastResult(press(const Tape(), '( 1 + 2 ( × ( 3 + 4 ( =')),
          'Calc 21',
        );
      });

      test('a bracket that starts a chain: (2 + 3) × 4 = 20', () {
        final tape = press(const Tape(), '( 2 + 3 (');
        expect(bracketText(tape), '(2+3)');
        expect(lastResult(press(tape, '× 4 =')), 'Calc 20');
      });

      test('a bracket that holds the whole calculation: ( 2 + 3 =', () {
        expect(lastResult(press(const Tape(), '( 2 + 3 =')), 'Calc 5');
        expect(lastResult(press(const Tape(), '( 2 + 3 ( =')), 'Calc 5');
        expect(
          lastResult(press(const Tape(), '( 1 + 2 ( ( 3 + 4 ( =')),
          'Calc 7',
        );
      });

      test('= closes the bracket and lands the group as Calc, since a closed '
          'group on its own is a calculation (Section 7)', () {
        final outcome = press(const Tape(), '( 3').pressEquals();
        final closed = outcome as TapeChanged;
        expect(closed.notice, isNull);
        expect(closed.tape.openBracket, isNull);
        expect(bracketText(closed.tape), '(3)');
        expect(lastResult(closed.tape), 'Calc 3');
      });

      test('a bracket keeps its exact value: (1 ÷ 3) × 3,000,000', () {
        expect(
          lastResult(press(const Tape(), '( 1 ÷ 3 ( × 3 0 0 0 0 0 0 =')),
          'Calc 1,000,000',
        );
      });

      test(
        'an operator after a closed bracket carries on: 2 + (3 × 4) × 5 = 70',
        () {
          expect(
            lastResult(press(const Tape(), '2 + ( 3 × 4 ( × 5 =')),
            'Calc 70',
          );
        },
      );
    });

    group('the bracket chip', () {
      test('a closed bracket on its own is a calculation: = lands its value as '
          'Calc (Section 7; decision tree rows 66 and 107)', () {
        expect(lastResult(press(const Tape(), '( 1 2 ( =')), 'Calc 12');
        expect(lastResult(press(const Tape(), '( 1 2 =')), 'Calc 12');
        expect(
          lastResult(press(const Tape(), '( 1 / 2 in ( =')),
          'Calc 0ft 0-1/2in',
          reason:
              'a result keeps its whole inches, even when they are 0 '
              '(rule 4.15: "2ft 0-3/4in", never "2ft 3/4in"; walkthrough 18: '
              '"0ft 0-7/16in")',
        );
        expect(
          lastResult(press(const Tape(), '( 1 / 2 in + 0 in ( =')),
          'Calc 0ft 0-1/2in',
          reason: 'a lone bracket reads as every length answer does',
        );
        expect(
          lastResult(press(const Tape(), '2 ft + 3 / 4 in =')),
          'Calc 2ft 0-3/4in',
          reason: 'rule 4.15\'s own example',
        );
        expect(lastResult(press(const Tape(), '( 1 / 3 cm =')), 'Calc 0.33cm');
        expect(
          lastResult(press(const Tape(), '( 1 / 3 cm ( =')),
          'Calc 0.33cm',
        );
        expect(
          lastResult(press(const Tape(), '( 2 ft + 3 in ( =')),
          'Calc 2ft 3in',
        );
        expect(
          press(const Tape(), '1 2').pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
          reason: 'a bare value keeps its Nothing to compute yet',
        );
      });

      test('grows from "+(" to "+(3×4" and closes to "+(3×4)"', () {
        var tape = press(const Tape(), '2 + (');
        expect(bracketText(tape), '+(');
        expect(tape.openBracket, isNotNull);
        tape = press(tape, '3 × 4');
        expect(bracketText(tape), '+(3×4');
        tape = press(tape, '(');
        expect(bracketText(tape), '+(3×4)');
        expect(tape.openBracket, isNull);
        expect(tape.chips.length, 2);
      });

      test('offers no Calc while open and Calc 14 once closed', () {
        final open = press(const Tape(), '2 + ( 3 × 4');
        expect(open.runningTotal, const ChainEmpty());
        final closed = press(open, '(');
        expect(closed.runningTotal, const ChainValue(Scalar(14), steps: 2));
      });

      test('= with a bracket open closes it first and lands the Calc', () {
        expect(lastResult(press(const Tape(), '2 + ( 3 × 4 =')), 'Calc 14');
      });
    });

    group('what a bracket refuses (12.9)', () {
      test('an operator left without its number at the end of a bracket is '
          'never dropped: [( )] and = are refused, each with its own reason, '
          'and the × stays (Section 7; decision tree rows 108, 154, 158)', () {
        const refused = TapeRefused(TapeRefusal.operatorNeedsANumber);
        const bracketRefused = TapeRefused(TapeRefusal.bracketNeedsANumber);
        final alone = press(const Tape(), '( 1 2 ×');
        expect(alone.pressBracket(), bracketRefused);
        expect(alone.pressEquals(), refused);
        expect(bracketText(alone), '(12×');
        final chained = press(const Tape(), '2 + ( 3 ×');
        expect(chained.pressBracket(), bracketRefused);
        expect(chained.pressEquals(), refused);
        expect(bracketText(chained), '+(3×');
        expect(lastResult(press(chained, '4 ( =')), 'Calc 14');
      });

      test('empty brackets are removed and the operator waits again', () {
        final outcome = press(const Tape(), '2 + (').pressBracket();
        expect(outcome, isA<TapeChanged>());
        final removed = outcome as TapeChanged;
        expect(removed.notice, TapeNotice.emptyBracketsRemoved);
        expect(removed.tape.active!.operator, Operator.add);
        expect(removed.tape.active!.entry.isEmpty, isTrue);
        expect(lastResult(press(removed.tape, '3 =')), 'Calc 5');
      });

      test('= on an empty open bracket removes it and says why', () {
        final outcome = press(const Tape(), '2 + (').pressEquals();
        expect(
          (outcome as TapeChanged).notice,
          TapeNotice.emptyBracketsRemoved,
        );
        expect(outcome.tape.chips.length, 2);
      });

      test('an empty bracket after a value gives the value back, active', () {
        final closed = press(const Tape(), '2 ( (');
        expect(closed.active!.entry.text, '2');
        final continued = press(closed, '5');
        expect(continued.chips, hasLength(1));
        expect(continued.active!.entry.text, '25');
        final backspaced = press(const Tape(), '2 ( ⌫ 5');
        expect(backspaced.chips, hasLength(1));
        expect(backspaced.active!.entry.text, '25');
      });

      test('an empty bracket that started the tape leaves it empty', () {
        final outcome = press(const Tape(), '(').pressBracket();
        expect((outcome as TapeChanged).tape.isEmpty, isTrue);
      });

      test('the key closes, never nests: 2 + ( 3 ( gives 2 + (3)', () {
        final tape = press(const Tape(), '2 + ( 3 (');
        expect(bracketText(tape), '+(3)');
        expect(tape.openBracket, isNull);
      });

      test('B2 (decision tree row 108): = on a bracket whose operator waits '
          'for its number is refused with "Type a number first" and the '
          'operator stays', () {
        for (final keys in ['( 1 2 ×', '( 1 2 +', '2 + ( 3 ÷']) {
          final tape = press(const Tape(), keys);
          expect(
            tape.pressEquals(),
            const TapeRefused(TapeRefusal.operatorNeedsANumber),
            reason: keys,
          );
          expect(tape.openBracket, isNotNull, reason: '$keys stays open');
        }
        final landed = press(const Tape(), '( 1 2 × 2 =');
        expect(bracketText(landed), '(12×2)');
        expect(landed.chips.last, isA<ResultChip>());
      });

      test('( by another path while one is open is one bracket at a time', () {
        expect(
          press(const Tape(), '2 + ( 3').openNewBracket(),
          const TapeRefused(TapeRefusal.oneBracketAtATime),
        );
      });

      test(
        'a digit straight after a closed bracket needs an operator first',
        () {
          expect(
            press(const Tape(), '2 + ( 3 × 4 (').typeDigit('5'),
            const TapeRefused(TapeRefusal.addAnOperatorFirst),
          );
        },
      );

      test('CA-1340: a trig key on a group whose value failed lands the '
          "group's error and opens no trig chip (rule 4.12; decision tree "
          'row 24)', () {
        final divided = press(const Tape(), '5 ÷ ( 2 − 2 (');
        expect(
          changed(divided.pressTrigKey(TrigFunction.arctangent)).chips.last,
          const ErrorChip(CalculationError.divisionByZero),
        );
        final mixed = press(const Tape(), '2 lbs + ( 3 ft (');
        expect(
          changed(mixed.pressTrigKey(TrigFunction.sine)).chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
        expect(
          changed(mixed.pressTrigKey(TrigFunction.sine)).chips.length,
          mixed.chips.length + 1,
          reason: 'the group stays on the tape before its error',
        );
      });

      test('CA-1340: a trig key straight after a closed bracket that starts '
          'the tape works on the value of the bracket: a group worth a Calc '
          'lands it and then the answer, a group worth one value answers '
          'with no Calc', () {
        final ratio = changed(
          press(
            const Tape(),
            '( 1 2 ÷ 2 3 (',
          ).pressTrigKey(TrigFunction.arctangent),
        );
        expect(lastResult(ratio), 'Arctangent 27.55°');
        expect(
          ratio.chips[ratio.chips.length - 2],
          isA<ResultChip>()
              .having((chip) => chip.key, 'key', Tape.calcKey)
              .having((chip) => formatter.format(chip.value), 'text', '0.52'),
        );
        expect(bracketText(ratio), '(12÷23)');
        final sum = changed(
          press(const Tape(), '( 5 + 3 (').pressTrigKey(TrigFunction.sine),
        );
        expect(lastResult(sum), 'Sine 0.139173');
        expect(
          press(
            const Tape(),
            '( 3 ft + 2 ft (',
          ).pressTrigKey(TrigFunction.sine),
          const TapeRefused(TapeRefusal.trigNeedsAPlainAngle),
        );
        expect(
          changed(
            press(const Tape(), '1 ft + ( 2 (').pressTrigKey(TrigFunction.sine),
          ).chips.last,
          const ErrorChip(CalculationError.dimensionError),
          reason: 'a group the chain cannot take lands the chain\'s error',
        );
        final single = changed(
          press(const Tape(), '( 5 (').pressTrigKey(TrigFunction.sine),
        );
        expect(lastResult(single), 'Sine 0.087156');
        expect(
          single.chips,
          hasLength(2),
          reason: 'a group worth one value answers with no Calc before it',
        );
      });

      test('CA-1340: a trig key on a bracket that follows an operator is '
          'refused with "Press = first" and the tape stays as it was; = first '
          'lands the Calc the key then works on (walkthrough 12.9; product '
          'manager, 15 November 2026)', () {
        for (final (keys, function) in [
          ('2 + ( 3 (', TrigFunction.arctangent),
          ('2 + ( 3 × 4 (', TrigFunction.sine),
          ('1 + ( 1 2 ÷ 2 3 (', TrigFunction.arctangent),
          ('5 − ( 3 (', TrigFunction.arccosine),
        ]) {
          final tape = press(const Tape(), keys);
          expect(
            tape.pressTrigKey(function),
            const TapeRefused(TapeRefusal.pressEqualsFirst),
            reason: keys,
          );
          expect(bracketText(tape), isNotEmpty, reason: '$keys stays');
        }
        final landed = press(const Tape(), '2 + ( 3 ( =');
        expect(lastResult(landed), 'Calc 5');
        expect(
          lastResult(changed(landed.pressTrigKey(TrigFunction.arctangent))),
          'Arctangent 78.69°',
        );
      });

      test('CA-1340: with an operator the trig key continues the chain: '
          '(5 + 3) + [ATAN] 16 ÷ 12 = is 61.13°', () {
        const formatter = QuantityFormatter();
        final opened = changed(
          press(
            const Tape(),
            '( 5 + 3 ( +',
          ).pressTrigKey(TrigFunction.arctangent),
        );
        final tape = press(opened, '1 6 ÷ 1 2 =');
        expect(
          tape.chips.last,
          isA<ResultChip>().having(
            (chip) => formatter.format(chip.value),
            'text',
            '61.13°',
          ),
        );
      });

      test('a unit straight after a closed bracket is refused', () {
        expect(
          press(const Tape(), '2 + ( 3 × 4 (').pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.groupCannotTakeUnit),
        );
      });

      test('a refusal inside a bracket passes through unchanged', () {
        expect(
          press(const Tape(), '( 7 / 1 6').typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.decimalInDenominator),
        );
      });

      test('a fraction types inside a bracket like anywhere else', () {
        final tape = changed(press(const Tape(), '( 7').typeFraction());
        expect(bracketText(press(tape, '1 6 in (')), '(7/16in)');
      });

      test('a function key inside a bracket is refused', () {
        expect(
          press(const Tape(), '2 + ( 3').pressFunctionKey('Length'),
          const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic),
        );
      });

      test('closing with nothing open is nothing to close', () {
        expect(
          const Tape().closeBracket(),
          const TapeRefused(TapeRefusal.noBracketToClose),
        );
      });

      test('[( )] under a name is refused: a bracket cannot take a name', () {
        expect(
          press(const Tape(), '[Length]').pressBracket(),
          const TapeRefused(TapeRefusal.bracketCannotTakeName),
        );
        expect(
          press(const Tape(), '2 + [Area]').pressBracket(),
          const TapeRefused(TapeRefusal.bracketCannotTakeName),
        );
      });

      test('a bracket cannot open on a number with no unit', () {
        expect(
          press(const Tape(), '1 8 ft 8').pressBracket(),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });

      test('a bracket cannot close on a number with no unit', () {
        expect(
          press(const Tape(), '( 1 8 ft 8').pressBracket(),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });

      test('an inside that cannot be read is treated as unfinished', () {
        const mixed = Tape(
          chips: [
            BracketChip(
              inner: [
                ValueChip(
                  entry: EntryBuffer([
                    Token(digits: '5', unit: Unit.pound),
                    Token(digits: '3', unit: Unit.foot),
                  ]),
                ),
              ],
            ),
          ],
        );
        expect(
          mixed.closeBracket(),
          const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
      });
    });

    group('CA-1237: a length times a bracketed area is a volume', () {
      test('4ft × (3ft × 2ft) = lands Calc 24ft³ (Q13)', () {
        expect(
          lastResult(press(const Tape(), '4 ft × ( 3 ft × 2 ft ( =')),
          'Calc 24ft³',
        );
      });
    });

    group('an error inside a bracket (Section 5.3)', () {
      test('keeps the bracket open with everything typed and ⌫ repairs it', () {
        final open = press(const Tape(), '1 ft + ( 1 ft + 2');
        final outcome = open.pressBracket();
        expect(outcome, isA<TapeBracketFailed>());
        final failed = (outcome as TapeBracketFailed).failure;
        expect(failed.error, CalculationError.dimensionError);
        expect(failed.left, const Length(768, unit: Unit.foot));
        expect(failed.right, const Scalar(2));
        final repaired = press(open, 'ft (');
        expect(bracketText(repaired), '+(1ft+2ft)');
        expect(lastResult(press(repaired, '=')), 'Calc 4ft 0in');
      });

      test('the refused close names the chips the red Alert writes: the value '
          'just typed, and the running result inside the bracket as typed or '
          'worked out (decision tree row 598)', () {
        String? textOf(TapeChip? chip) => switch (chip) {
          ValueChip(:final entry) => entry.text,
          _ => null,
        };
        ChainFailed failureOf(String keys) {
          if (press(const Tape(), keys).pressBracket() case TapeBracketFailed(
            :final failure,
          )) {
            return failure;
          }
          throw StateError('the bracket of $keys closed');
        }

        final pounds = failureOf('( 6 ft + 2 lbs');
        expect(textOf(pounds.leftChip), '6ft');
        expect(textOf(pounds.rightChip), '2lbs');

        final bare = failureOf('1 + ( 1 ft + 2');
        expect(textOf(bare.leftChip), '1ft');
        expect(textOf(bare.rightChip), '2');

        final worked = failureOf('( 2 + 3 + 3 ft');
        expect(worked.left, const Scalar(5));
        expect(worked.leftChip, isNull);
        expect(textOf(worked.rightChip), '3ft');
      });

      test('division by zero inside keeps the bracket open too', () {
        final outcome = press(const Tape(), '( 1 ÷ 0').pressEquals();
        expect(
          (outcome as TapeBracketFailed).failure.error,
          CalculationError.divisionByZero,
        );
      });

      for (final (open, repair, closed, calc) in const [
        ('( 1 ÷ 0', '⌫ 4', '(1÷4)', 'Calc 0.25'),
        ('( 1 ÷ 0 0', '⌫ ⌫ 4', '(1÷4)', 'Calc 0.25'),
        ('( 0 ÷ 0', '⌫ 4', '(0÷4)', 'Calc 0'),
        ('( 1 ÷ 0 . 0', '⌫ ⌫ ⌫ 4', '(1÷4)', 'Calc 0.25'),
        ('2 + ( 5 ÷ 0', '⌫ 5', '+(5÷5)', 'Calc 3'),
        ('5 ÷ ( 1 ÷ 0', '⌫ 2', '÷(1÷2)', 'Calc 10'),
        ('2 + ( 5 ft ÷ 0 ft', '⌫ ⌫ 5 ft', '+(5ft÷5ft)', 'Calc 3'),
        ('2 + ( 5 ÷ 0 + 3', '⌫ ⌫ ⌫ 5', '+(5÷5)', 'Calc 3'),
        ('( 4 ÷ 2 ( ⌫ ⌫ 0', '⌫ 1', '(4÷1)', 'Calc 4'),
      ]) {
        test('CA-1600: $open cannot close, by = or by the bracket key; '
            '$repair changes the number inside and = lands $calc', () {
          final tape = press(const Tape(), open);
          for (final outcome in [tape.pressEquals(), tape.pressBracket()]) {
            expect(
              outcome,
              isA<TapeBracketFailed>().having(
                (refused) => refused.failure.error,
                'error',
                CalculationError.divisionByZero,
              ),
            );
          }
          final answered = press(tape, '$repair =');
          expect(bracketText(answered), closed);
          expect(lastResult(answered), calc);
        });
      }

      test('CA-1600: a bracket worth 0 after ÷ closes, and = lands the '
          'Division by zero chip: 5 ÷ ( 2 − 2 =', () {
        final tape = press(const Tape(), '5 ÷ ( 2 − 2 =');
        expect(bracketText(tape), '÷(2−2)');
        expect(
          tape.chips.last,
          const ErrorChip(CalculationError.divisionByZero),
        );
      });

      test('B8: a step above the limit inside a bracket lands the Too large '
          'chip inside it, the strip goes silent, = and ) say the bracket '
          'holds Too large, and ⌫ reopens the number, as outside', () {
        const tooLarge = ErrorChip(CalculationError.outOfRange);
        final typed = press(const Tape(), '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9');
        final landed = press(typed, '(');
        final bracket = landed.chips.single as BracketChip;
        expect(bracket.isOpen, isTrue);
        expect(bracket.inner.last, tooLarge);
        expect(landed.runningTotal, const ChainEmpty());
        expect(
          landed.pressEquals(),
          const TapeRefused(TapeRefusal.bracketHoldsTooLarge),
        );
        expect(
          landed.pressBracket(),
          const TapeRefused(TapeRefusal.bracketHoldsTooLarge),
        );
        final repaired = press(landed, '⌫');
        expect(repaired.chips, typed.chips);
        expect(
          lastResult(press(repaired, '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 2 ( =')),
          'Calc 19,999,998',
        );
        const landedWithItsNotice = TapeNotice.bracketWentTooLarge;
        expect(
          typed.pressEquals(),
          TapeChanged(landed, notice: landedWithItsNotice),
        );
        expect(
          typed.pressBracket(),
          TapeChanged(landed, notice: landedWithItsNotice),
        );
        final inChain = press(
          const Tape(),
          '1 + ( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 (',
        );
        expect((inChain.chips.last as BracketChip).inner.last, tooLarge);
        expect(inChain.runningTotal, const ChainEmpty());
        expect(
          lastResult(press(inChain, '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 1 ( =')),
          'Calc 10,000,000',
        );
      });
    });

    group('Too large inside an open bracket', () {
      const holdsTooLarge = TapeRefused(TapeRefusal.bracketHoldsTooLarge);

      test(
        'a digit, a fraction, %, a unit, an operator, = and ( ) are refused '
        'while the inside ends with the Too large chip, and ⌫ repairs it',
        () {
          final landed = press(
            const Tape(),
            '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 (',
          );
          expect(landed.typeDigit('5'), holdsTooLarge);
          expect(landed.typeDigit('.'), holdsTooLarge);
          expect(landed.typeFraction(), holdsTooLarge);
          expect(landed.pressPercent(), holdsTooLarge);
          expect(landed.pressUnit(Unit.foot), holdsTooLarge);
          expect(landed.pressOperator(Operator.add), holdsTooLarge);
          expect(landed.pressOperator(Operator.multiply), holdsTooLarge);
          expect(landed.pressEquals(), holdsTooLarge);
          expect(landed.pressBracket(), holdsTooLarge);
          expect(landed.closeBracket(), holdsTooLarge);
          expect(bracketText(landed), '(9999999×9999999');
          final repaired = press(landed, '⌫');
          expect(repaired.openBracket!.inner.last, isA<ValueChip>());
          expect(bracketText(press(repaired, '+ 1')), '(9999999×9999999+1');
          expect(
            lastResult(press(repaired, '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 2 ( =')),
            'Calc 19,999,998',
          );
        },
      );

      test('the failed part is never folded away: 2 + ( 9999999 × 9999999 ) '
          'then 5 + 1 = never lands a Calc', () {
        final landed = press(
          const Tape(),
          '2 + ( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 (',
        );
        expect((landed.chips.last as BracketChip).inner.last, isA<ErrorChip>());
        expect(landed.typeDigit('5'), holdsTooLarge);
        expect(landed.pressOperator(Operator.add), holdsTooLarge);
        expect(landed.pressEquals(), holdsTooLarge);
        expect(landed.pressBracket(), holdsTooLarge);
        expect(landed.runningTotal, const ChainEmpty());
        final chained = press(
          const Tape(),
          '5 + ( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 (',
        );
        expect(chained.typeDigit('4'), holdsTooLarge);
        expect(chained.pressOperator(Operator.add), holdsTooLarge);
      });

      test('a bracket reopened before other chips lands the chip in its own '
          'place and the +1 after it stays, on ( ), on = and on a second tap; '
          '⌫ and a smaller number bring the total back', () {
        final typed = press(
          changed(press(const Tape(), '( 9 9 9 9 9 9 9 × 2 ( + 1').tapChip(0)),
          '0 0 0 0 0 0',
        );
        for (final outcome in [
          typed.pressBracket(),
          typed.pressEquals(),
          typed.tapChip(0),
        ]) {
          final landed = changed(outcome);
          expect(landed.chips, hasLength(2));
          expect(
            (landed.chips.first as BracketChip).inner.last,
            const ErrorChip(CalculationError.outOfRange),
          );
          expect(landed.chips.last, typed.chips.last);
          expect(landed.typeDigit('5'), holdsTooLarge);
          expect(
            lastResult(press(landed, '⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ( =')),
            'Calc 19,999,999',
          );
        }
      });

      test('a function key, a trig key and D:M:S say the bracket holds Too '
          'large as soon as a step inside is above the limit, before the '
          'chip lands and after (row 616)', () {
        for (final keys in [
          '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9',
          '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 (',
          '2 + ( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9',
          '( 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 +',
        ]) {
          final tape = press(const Tape(), keys);
          expect(tape.pressFunctionKey('Length'), holdsTooLarge, reason: keys);
          expect(
            tape.pressTrigKey(TrigFunction.sine),
            holdsTooLarge,
            reason: keys,
          );
          expect(tape.pressDmsKey(), holdsTooLarge, reason: keys);
        }
      });

      test('( ) and = say the bracket holds Too large before they ask for a '
          'number, when it ends on an operator (row 742)', () {
        const over = '9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 +';
        for (final tape in [
          press(const Tape(), '( $over'),
          press(const Tape(), '2 + ( $over'),
          press(
            changed(
              press(const Tape(), '( 9 9 9 9 9 9 9 × 2 ( + 5').tapChip(0),
            ),
            '0 0 0 0 0 0 +',
          ),
        ]) {
          expect(tape.pressBracket(), holdsTooLarge);
          expect(tape.pressEquals(), holdsTooLarge);
        }
        final within = press(const Tape(), '( 1 9 9 9 9 9 9 9 × 1 +');
        expect(
          within.pressBracket(),
          const TapeRefused(TapeRefusal.bracketNeedsANumber),
        );
        expect(
          within.pressEquals(),
          const TapeRefused(TapeRefusal.operatorNeedsANumber),
        );
      });

      test('openBracketIsBelowTheLimit is true only for a bracket past the '
          'limit below zero, by any operator, before the chip lands, after, '
          'and on an operator (row 734)', () {
        const limit = '1 9 9 9 9 9 9 9';
        for (final (inside, isBelow) in [
          ('0 − 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9', true),
          ('0 − $limit − $limit', true),
          ('0 − $limit + 5 − $limit', true),
          ('0 − 9 9 9 9 9 9 9 ÷ . 0 0 0 1', true),
          ('0 ft − 9 9 9 9 9 9 9 ft × 9 9 9 9 9 9 9 ft', true),
          ('0 yd − $limit yd − 5 yd', true),
          ('5 yd − $limit m', true),
          ('5 ft − $limit yd', false),
          ('0 yd − 5 yd + $limit m', false),
          ('9 9 9 9 9 9 9 × 9 9 9 9 9 9 9', false),
          ('$limit + $limit', false),
          ('$limit − 5 + $limit', false),
          ('9 9 9 9 9 9 9 ÷ . 0 0 0 1', false),
          ('0 − 5', false),
          ('0 − 5 ft + 2', false),
        ]) {
          for (final end in ['', ' (', ' +']) {
            final outcome = press(const Tape(), '( $inside');
            final tape = switch (end) {
              ' (' => switch (outcome.pressBracket()) {
                TapeChanged(:final tape) when tape.openBracket != null => tape,
                _ => outcome,
              },
              ' +' => switch (outcome.pressOperator(Operator.add)) {
                TapeChanged(:final tape) => tape,
                _ => outcome,
              },
              _ => outcome,
            };
            expect(
              tape.openBracketIsBelowTheLimit,
              isBelow,
              reason: '( $inside$end',
            );
          }
        }
        expect(const Tape().openBracketIsBelowTheLimit, isFalse);
        expect(press(const Tape(), '(').openBracketIsBelowTheLimit, isFalse);
      });

      test('the same keys keep the plain-arithmetic refusal in a bracket that '
          'is empty, within the limit, or fails for another reason', () {
        const plainOnly = TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic);
        for (final keys in [
          '(',
          '( 5',
          '( 1 9 9 9 9 9 9 9 × 1',
          '( 1 ÷ 0',
          '( 5 ft + 2',
        ]) {
          final tape = press(const Tape(), keys);
          expect(tape.pressFunctionKey('Length'), plainOnly, reason: keys);
          expect(tape.pressTrigKey(TrigFunction.sine), plainOnly, reason: keys);
          expect(tape.pressDmsKey(), plainOnly, reason: keys);
        }
      });

      test('a bracket reopened before other chips tells the user it went too '
          'large, on ( ), on = and on a second tap', () {
        final typed = press(
          changed(press(const Tape(), '( 9 9 9 9 9 9 9 × 2 ( + 5').tapChip(0)),
          '0 0 0 0 0 0',
        );
        for (final outcome in [
          typed.pressBracket(),
          typed.pressEquals(),
          typed.tapChip(0),
        ]) {
          if (outcome case TapeChanged(:final notice)) {
            expect(notice, TapeNotice.bracketWentTooLarge);
          } else {
            fail('expected the tape to change, got $outcome');
          }
        }
      });

      test('a bracket whose inside ends on a value, or on nothing, still takes '
          'every key', () {
        final open = press(const Tape(), '2 + ( 3 × 4');
        expect(open.typeDigit('5'), isA<TapeChanged>());
        expect(open.pressOperator(Operator.add), isA<TapeChanged>());
        expect(open.pressUnit(Unit.foot), isA<TapeChanged>());
        expect(open.pressBracket(), isA<TapeChanged>());
        expect(press(const Tape(), '2 + (').typeDigit('3'), isA<TapeChanged>());
      });
    });

    group('⌫ and brackets', () {
      test(
        'removes the last token inside, then the bracket, and the operator waits',
        () {
          var tape = press(const Tape(), '2 + ( 3');
          tape = press(tape, '⌫');
          expect(bracketText(tape), '+(');
          tape = press(tape, '⌫');
          expect(tape.openBracket, isNull);
          expect(tape.active!.operator, Operator.add);
          expect(tape.chips.length, 2);
        },
      );

      test('straight after ) reopens the bracket in place (12.8 via ⌫)', () {
        var tape = press(const Tape(), '2 + ( 3 × 4 (');
        tape = press(tape, '⌫');
        expect(bracketText(tape), '+(3×4');
        expect(tape.openBracket, isNotNull);
        tape = press(tape, '⌫ 1 (');
        expect(bracketText(tape), '+(3×1)');
        expect(lastResult(press(tape, '× 5 =')), 'Calc 25');
      });

      test('reopening an empty closed bracket keeps it open and empty', () {
        const closed = Tape(chips: [BracketChip(isOpen: false)]);
        final reopened = changed(closed.backspace());
        expect(reopened.openBracket, isNotNull);
      });

      test('emptying a reopened bracket and closing it brings it back', () {
        final tape = press(const Tape(), '2 + ( 3 × 4 ( ⌫ ⌫ ⌫ ⌫');
        expect(bracketText(tape), '+(');
        final outcome = tape.pressBracket() as TapeChanged;
        expect(outcome.notice, TapeNotice.bracketEditCancelled);
        expect(bracketText(outcome.tape), '+(3×4)');
        expect(outcome.tape.openBracket, isNull);
        expect(lastResult(press(outcome.tape, '=')), 'Calc 14');
      });

      test('= on an emptied reopened bracket brings it back and lands', () {
        final tape = press(const Tape(), '2 + ( 3 × 4 ( ⌫ ⌫ ⌫ ⌫');
        expect(bracketText(tape), '+(');
        final outcome = tape.pressEquals() as TapeChanged;
        expect(outcome.notice, TapeNotice.bracketEditCancelled);
        expect(bracketText(outcome.tape), '+(3×4)');
        expect(lastResult(outcome.tape), 'Calc 14');
        expect(outcome.tape.chips, hasLength(3));
      });

      test('= on an emptied reopened bracket brings the group back and lands '
          'it as Calc', () {
        final tape = press(const Tape(), '( 3 ( ⌫ ⌫');
        final outcome = tape.pressEquals() as TapeChanged;
        expect(outcome.notice, TapeNotice.bracketEditCancelled);
        expect(bracketText(outcome.tape), '(3)');
        expect(outcome.tape.openBracket, isNull);
        expect(lastResult(outcome.tape), 'Calc 3');
      });

      test('= on an emptied reopened bracket can land an error chip', () {
        final tape = press(const Tape(), '2 lbs + ( 3 ft ( ⌫ ⌫ ⌫');
        expect(bracketText(tape), '+(');
        final outcome = tape.pressEquals() as TapeChanged;
        expect(outcome.notice, TapeNotice.bracketEditCancelled);
        expect(outcome.tape.endsWithError, isTrue);
      });

      test('emptying a reopened bracket and ⌫ once more removes it', () {
        final tape = press(const Tape(), '2 + ( 3 ( ⌫ ⌫');
        expect(bracketText(tape), '+(');
        final outcome = tape.backspace() as TapeChanged;
        expect(outcome.notice, isNull);
        expect(outcome.tape.openBracket, isNull);
        expect(outcome.tape.chips, hasLength(2));
        expect(outcome.tape.active!.operator, Operator.add);
        expect(outcome.tape.active!.entry.isEmpty, isTrue);
        expect(lastResult(press(outcome.tape, '4 =')), 'Calc 6');
      });

      test('a reopened bracket closed with a new inside forgets the old', () {
        final tape = press(const Tape(), '2 + ( 3 × 4 ( ⌫ ⌫ 5 (');
        expect(bracketText(tape), '+(3×5)');
        expect((tape.chips.last as BracketChip).original, isNull);
      });

      test('⌫ on an error chip reopens the bracket before it', () {
        final failed = press(const Tape(), '2 lbs + ( 3 ft ( =');
        expect(failed.endsWithError, isTrue);
        final reopened = press(failed, '⌫');
        expect(reopened.endsWithError, isFalse);
        expect(reopened.openBracket, isNotNull);
        expect(bracketText(reopened), '+(3ft');
      });
    });

    group('brackets and other values', () {
      test('a bracket after a finished value is a separate value', () {
        final tape = press(const Tape(), '2 ( 3 (');
        expect(tape.chips.length, 2);
        expect(tape.runningTotal, const ChainValue(Scalar(3), steps: 0));
      });

      test('a closed bracket whose inside is above the limit or cannot be '
          'worked out, as a tape saved before the limit can hold, gives no '
          'number to the chain after it', () {
        for (final inside in ['9 9 9 9 9 9 9 × 9 9 9 9 9 9 9', '5 ÷ 0']) {
          final saved = Tape(
            chips: [
              BracketChip(
                inner: press(const Tape(), inside).chips,
                isOpen: false,
              ),
            ],
          );
          final tape = press(saved, '+ 1');

          expect(tape.runningTotal, const ChainEmpty(), reason: inside);
          expect(
            tape.pressEquals(),
            const TapeRefused(TapeRefusal.nothingToCompute),
            reason: inside,
          );
        }
      });

      test('a function key after a closed bracket starts a new named chip', () {
        final tape = press(const Tape(), '( 3 ( [Length]');
        expect(tape.active!.key, 'Length');
        expect(tape.chips.length, 2);
      });

      test('a bracket after a result continues the chain with an operator', () {
        expect(
          lastResult(press(const Tape(), '2 + 3 = × ( 4 + 1 ( =')),
          'Calc 25',
        );
      });

      test('a bracket alone lands Calc, a bare value keeps its message', () {
        expect(
          lastResult(press(const Tape(), '( 3 ft + 2 ft ( =')),
          'Calc 5ft 0in',
        );
        expect(
          press(const Tape(), '1 8 ft').pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
        );
      });

      test('the bracket key after an error starts a chain of its own', () {
        final failed = press(const Tape(), '5 lbs ÷ 2 ft =');
        expect(failed.endsWithError, isTrue);
        expect(lastResult(press(failed, '( 2 + 3 ( × 2 =')), 'Calc 10');
      });

      test('a fraction inside a bracket wants its unit key too (CA-1235)', () {
        const refused = TapeEntryRefused(EntryRefusal.fractionNeedsUnit);
        final inside = press(const Tape(), '4 ft × ( 1 / 2');
        expect(inside.pressOperator(Operator.add), refused);
        expect(inside.pressEquals(), refused);
        expect(inside.pressBracket(), refused);
        expect(inside.openBracket!.expression, '×(1/2');
        expect(
          lastResult(press(const Tape(), '4 ft × ( 7 in 1 / 2 + 1 in ( =')),
          'Calc 2.83ft²',
        );
      });

      test('closing a bracket closes a fraction after whole inches', () {
        final closed = press(const Tape(), '4 ft × ( 7 in 1 / 2 (');
        expect(closed.chips.last, isA<BracketChip>());
        expect((closed.chips.last as BracketChip).expression, '×(7-1/2in)');
        expect(lastResult(press(closed, '=')), 'Calc 2.5ft²');
      });

      test('a zero under the line is refused inside a bracket too', () {
        expect(
          press(const Tape(), '( 7 /').typeDigit('0'),
          const TapeEntryRefused(EntryRefusal.zeroDenominator),
        );
        expect(
          press(const Tape(), '7 /').typeDigit('0'),
          const TapeEntryRefused(EntryRefusal.zeroDenominator),
        );
      });

      test('a bracket after an error chip folds on its own', () {
        expect(
          lastResult(press(const Tape(), '5 lbs ÷ 2 ft = ( 2 + 3 ( × 4 =')),
          'Calc 20',
        );
        expect(
          lastResult(press(const Tape(), '2 + 3 = ( 4 + 1 ( =')),
          'Calc 5',
        );
      });

      test('a bracket after ÷ 0 = is the new divisor (CA-1208)', () {
        expect(
          lastResult(press(const Tape(), '5 ÷ 0 = ( 2 + 3 ( × 4 =')),
          'Calc 4',
        );
      });
    });

    test('a closed bracket whose inside cannot be read folds to nothing', () {
      const broken = Tape(
        chips: [
          BracketChip(
            isOpen: false,
            inner: [
              ValueChip(
                entry: EntryBuffer([
                  Token(digits: '5', unit: Unit.pound),
                  Token(digits: '3', unit: Unit.foot),
                ]),
                isActive: false,
              ),
            ],
          ),
        ],
      );
      expect(broken.runningTotal, const ChainEmpty());
    });

    test('a bracket chip copies with fields cleared or kept', () {
      const chip = BracketChip(
        operator: Operator.add,
        inner: [
          ValueChip(entry: EntryBuffer([Token(digits: '3')])),
        ],
        isOpen: false,
      );
      expect(
        chip.copyWith(operator: () => null, inner: [], isOpen: true),
        const BracketChip(),
      );
      expect(chip.copyWith(), chip);
      expect(chip.expression, '+(3)');
    });

    test('outcomes compare by what they carry', () {
      // ignore: prefer_const_constructors
      final removed = TapeChanged(
        const Tape(),
        notice: TapeNotice.emptyBracketsRemoved,
      );
      expect(
        removed,
        const TapeChanged(Tape(), notice: TapeNotice.emptyBracketsRemoved),
      );
      // ignore: prefer_const_constructors
      final failed = TapeBracketFailed(
        // ignore: prefer_const_constructors
        ChainFailed(
          CalculationError.dimensionError,
          left: const Scalar(1),
          operator: Operator.add,
          right: const Scalar(2),
        ),
      );
      expect(
        failed,
        const TapeBracketFailed(
          ChainFailed(
            CalculationError.dimensionError,
            left: Scalar(1),
            operator: Operator.add,
            right: Scalar(2),
          ),
        ),
      );
    });
  });
}
