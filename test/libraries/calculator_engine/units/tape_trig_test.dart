import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const parser = QuantityParser();
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  TapeOutcome pressKey(Tape tape, String key) => switch (key) {
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'COS' => tape.pressTrigKey(TrigFunction.cosine),
    'TAN' => tape.pressTrigKey(TrigFunction.tangent),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    'ft' => tape.pressUnit(Unit.foot),
    'in' => tape.pressUnit(Unit.inch),
    'm' => tape.pressUnit(Unit.metre),
    'mm' => tape.pressUnit(Unit.millimetre),
    'kg' => tape.pressUnit(Unit.kilogram),
    '×' => tape.pressOperator(Operator.multiply),
    '−' => tape.pressOperator(Operator.subtract),
    '+' => tape.pressOperator(Operator.add),
    '÷' => tape.pressOperator(Operator.divide),
    '/' => tape.typeFraction(),
    '=' => tape.pressEquals(),
    '(' => tape.pressBracket(),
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

  String text(Quantity? value) {
    if (value == null) throw StateError('no value');
    return formatter.format(value);
  }

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
  }

  Answer offered(Tape tape) {
    final answer = tape.trigAnswer;
    if (answer == null) throw StateError('no trig answer on ${tape.chips}');
    return answer;
  }

  String result(TapeChip chip) {
    if (chip case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('not a result: $chip');
  }

  String lastResult(Tape tape) => result(tape.chips.last);

  String answerText(Tape tape) {
    final answer = offered(tape);
    return '${answer.key} ${formatter.format(answer.value)}';
  }

  String calc(Tape tape) {
    if (tape.runningTotal case ChainValue(:final value, isCalculation: true)) {
      return 'Calc ${formatter.format(value)}';
    }
    throw StateError('no Calc on ${tape.chips}');
  }

  group('Tape trig keys (F1a)', () {
    group('postfix: the key after its number', () {
      test('S57: 38 [SIN], [COS], [TAN] answer at once', () {
        expect(lastResult(press(const Tape(), '3 8 SIN')), 'Sine 0.615661');
        expect(lastResult(press(const Tape(), '3 8 COS')), 'Cosine 0.788011');
        expect(lastResult(press(const Tape(), '3 8 TAN')), 'Tangent 0.781286');
      });

      test('rule 4.11: the number the key ate is the chip Cosine · degrees '
          '98°, then its answer', () {
        final tape = press(const Tape(), '9 8 COS');
        final operand = tape.chips.first as ValueChip;
        expect(operand.isActive, isFalse);
        expect(operand.key, 'Cosine');
        expect(operand.readsDegrees, isTrue);
        expect(operand.entry.text, '98');
        expect(operand.trigOperand, const Angle(98));
        expect(lastResult(tape), 'Cosine -0.139173');
        expect(tape.active, isNull);
      });

      test('S94: a length is refused, and so is the tangent of 90°', () {
        final length = press(const Tape(), '3 8 ft');
        expect(
          length.pressTrigKey(TrigFunction.sine),
          const TapeRefused(TapeRefusal.trigNeedsAPlainAngle),
        );
        final upright = press(const Tape(), '9 0');
        expect(
          upright.pressTrigKey(TrigFunction.tangent),
          const TapeRefused(TapeRefusal.tangentUndefined),
        );
        expect(activeOf(upright).key, isNull);
        expect(activeOf(upright).readsDegrees, isFalse);
        expect(lastResult(press(const Tape(), '8 9 TAN')), 'Tangent 57.289962');
      });

      test('the tangent is refused only within 1e-9° of a quarter turn', () {
        expect(
          lastResult(press(const Tape(), '8 9 . 9 9 9 9 TAN')),
          'Tangent 572,957.795104',
        );
        expect(
          press(
            const Tape(),
            '8 9 . 9 9 9 9 9 9 9 9 9 9',
          ).pressTrigKey(TrigFunction.tangent),
          const TapeRefused(TapeRefusal.tangentUndefined),
        );
      });

      test('a number past the typed limit is refused before a trig key '
          'sees it', () {
        final atLimit = press(const Tape(), List.filled(7, '9').join(' '));
        expect(
          atLimit.typeDigit('9'),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
        for (final function in [
          TrigFunction.sine,
          TrigFunction.cosine,
          TrigFunction.tangent,
        ]) {
          expect(
            atLimit.pressTrigKey(function),
            isA<TapeChanged>(),
            reason: '$function',
          );
        }
        final prefix = press(
          const Tape(),
          'SIN ${List.filled(7, '9').join(' ')}',
        );
        expect(
          prefix.typeDigit('9'),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
      });

      test('B7: an answer above 19,999,999.99 is Too large: after its number '
          'the key lands the error chip, before it nothing is offered and = '
          'lands the chip, and ⌫ reopens the number', () {
        final tooLarge = isA<ErrorChip>().having(
          (chip) => chip.error,
          'error',
          CalculationError.outOfRange,
        );
        final landed = press(const Tape(), '8 9 . 9 9 9 9 9 9 9 9 5 TAN');
        expect(landed.chips.last, tooLarge);
        expect(landed.chips, hasLength(2));
        expect(landed.trigAnswer, isNull);
        final reopened = changed(landed.backspace());
        expect(reopened.chips, hasLength(1));
        expect(
          reopened.active,
          isA<ValueChip>().having((c) => c.entry.text, 'text', '89.999999995'),
        );
        expect(
          press(const Tape(), '2 6 9 . 9 9 9 9 9 9 9 9 5 TAN').chips.last,
          tooLarge,
        );
        final prefix = press(const Tape(), 'TAN 9 0 . 0 0 0 0 0 0 0 0 2');
        expect(prefix.trigAnswer, isNull);
        expect(press(prefix, '=').chips.last, tooLarge);
        expect(press(prefix, '×').chips.last, tooLarge);
        final offered = press(const Tape(), 'TAN 8 9 . 9 9 9 9 9');
        expect(
          offered.trigAnswer,
          isA<Answer>().having(
            (a) => formatter.format(a.value),
            'text',
            '5,729,577.94122',
          ),
        );
      });

      test('a trig answer above the limit that a chain brings back under it '
          'is no error at the operator, as = lands its Calc', () {
        const chain = '. 0 0 1 × TAN 8 9 . 9 9 9 9 9 9';
        expect(lastResult(press(const Tape(), '$chain =')), 'Calc 57,295.78');
        for (final operator in ['÷', '×', '+', '−']) {
          final tape = press(const Tape(), '$chain $operator');
          expect(tape.chips.whereType<ErrorChip>(), isEmpty, reason: operator);
          expect(tape.chips, hasLength(3), reason: operator);
        }
        expect(
          lastResult(press(const Tape(), '$chain × 2 =')),
          'Calc 114,591.56',
        );
        expect(
          press(const Tape(), '2 × TAN 8 9 . 9 9 9 9 9 9 9 9 5 ÷').chips.last,
          const ErrorChip(CalculationError.outOfRange),
        );
      });

      test('a trig answer above the limit that starts a chain '
          'is Too large at the operator, and is never a running total', () {
        const tooLarge = ErrorChip(
          CalculationError.outOfRange,
          trigKey: 'Tangent',
        );
        final typed = press(const Tape(), 'TAN 8 9 . 9 9 9 9 9 9 9 9 5');
        expect(typed.trigAnswer, isNull);
        expect(
          typed.runningTotal,
          isA<ChainFailed>()
              .having((f) => f.error, 'error', CalculationError.outOfRange)
              .having((f) => f.left, 'left', isNull)
              .having((f) => f.operator, 'operator', isNull),
        );
        for (final operator in ['÷', '×', '+', '−']) {
          final landed = press(typed, operator);
          expect(landed.chips.last, tooLarge, reason: operator);
          expect(landed.chips, hasLength(2), reason: operator);
          expect(landed.runningTotal, const ChainEmpty(), reason: operator);
        }
        final divided = press(typed, '÷ 1 0 0 0');
        expect(divided.chips[1], tooLarge);
        expect(divided.pressEquals(), isA<TapeRefused>());
        final zeroed = press(typed, '× 0');
        expect(zeroed.chips[1], tooLarge);
        expect(zeroed.pressEquals(), isA<TapeRefused>());
        final reopened = press(const Tape(), '8 9 . 9 9 9 9 9 9 9 9 5 TAN ⌫');
        expect(reopened.runningTotal, isNot(isA<ChainValue>()));
        expect(reopened.trigAnswer, isNull);
        final inChain = press(const Tape(), '2 × TAN 8 9 . 9 9 9 9 9 9 9 9 5');
        expect(
          press(inChain, '÷').chips.last,
          const ErrorChip(CalculationError.outOfRange),
          reason: 'the chain is Too large here, not the tangent alone',
        );
        final fine = press(const Tape(), 'TAN 8 9 . 9 9 9 9 9');
        expect(fine.runningTotal, isA<ChainValue>());
        expect(press(fine, '÷ 1 0 0 0 =').chips.last, isA<ResultChip>());
      });

      test('a number too long to be an angle, which a tape saved before the '
          'limit may hold, is refused, not NaN', () {
        final digits = '9' * 310;
        final tooLong = Tape(
          chips: [
            ValueChip(entry: EntryBuffer([Token(digits: digits)])),
          ],
        );
        for (final function in TrigFunction.values) {
          expect(
            tooLong.pressTrigKey(function),
            const TapeRefused(TapeRefusal.trigCannotAnswer),
            reason: '$function',
          );
        }
      });

      test('a length kept to a part of a tick goes on unrounded, so its area, '
          'volume and ratio read a true zero as 0, and a scaling keeps its '
          'digits (CA-1236; rule 4.15)', () {
        for (final (keys, answer) in [
          ('1 m × SIN 4 5 ÷ SIN 4 5 × 1 m − 1 m m =', 'Calc 0m²'),
          ('2 m × SIN 4 5 × SIN 4 5 × 1 m − 1 m m =', 'Calc 0m²'),
          ('2 m × SIN 4 5 × SIN 4 5 × 1 m = − 1 m m =', 'Calc 0m²'),
          ('3 m × SIN 4 5 ÷ SIN 4 5 × 2 m × 2 m − 1 2 m m m =', 'Calc 0m³'),
          ('3 m × SIN 4 5 ÷ SIN 4 5 ÷ 3 m − 1 =', 'Calc 0'),
          ('1 mm × SIN 1 × 1 0 0 0 =', 'Calc 17.45mm'),
          ('SIN 1 × 1 0 0 0 × 1 mm =', 'Calc 17.45mm'),
        ]) {
          expect(lastResult(press(const Tape(), keys)), answer, reason: keys);
        }
      });

      test('a value times a ratio that is exactly 0 is 0, in every kind, '
          'never a real tiny value, and dividing by it is a division by zero '
          '(Section 6, "A true zero still reads 0")', () {
        for (final (keys, answer) in [
          ('9 0 COS × 1 m m =', 'Calc 0m²'),
          ('9 0 COS × 2 ft ft ft =', 'Calc 0ft³'),
          ('1 8 0 SIN × 5 kg =', 'Calc 0kg'),
          ('9 0 COS × 1 m =', 'Calc 0m'),
          ('3 6 0 SIN × 1 2 ft =', 'Calc 0ft 0in'),
          ('1 8 0 TAN × 1 2 ft =', 'Calc 0ft 0in'),
        ]) {
          expect(lastResult(press(const Tape(), keys)), answer, reason: keys);
        }
        expect(
          press(const Tape(), 'SIN . 0 0 0 0 1 × 1 mm =').chips.last,
          const ErrorChip(CalculationError.tooSmall),
          reason: 'a real tiny ratio is not 0',
        );
        expect(
          press(const Tape(), '1 2 ft ÷ COS 9 0 =').chips,
          contains(const ErrorChip(CalculationError.divisionByZero)),
        );
      });

      test('5.00000000000001m, fifteen digits, is a length', () {
        expect(
          lastResult(
            press(const Tape(), '5 . 0 0 0 0 0 0 0 0 0 0 0 0 0 1 m − 5 m ='),
          ),
          'Calc Under 0.0001m',
        );
      });

      test('CA-1201: after 89.999999995 [TAN] every chip on the tape can be '
          'written, because the Too large chip stands where the answer the '
          'formatter refuses would have been', () {
        final landed = press(const Tape(), '8 9 . 9 9 9 9 9 9 9 9 5 TAN');
        expect(
          landed.chips.last,
          const ErrorChip(CalculationError.outOfRange, trigKey: 'Tangent'),
        );
        for (final chip in landed.chips) {
          if (chip case ResultChip(:final value)) {
            expect(() => formatter.format(value), returnsNormally);
          }
        }
        expect(
          formatter.isTooLarge(const Scalar(11459124782.664587, decimals: 6)),
          isTrue,
          reason: 'the answer itself is one the formatter refuses',
        );
      });

      test('a fraction with no unit still wants its unit key', () {
        expect(
          press(const Tape(), '7 / 1 6').pressTrigKey(TrigFunction.sine),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
      });

      test(
        'rule 4.15: a length times or divided by a trig answer keeps the '
        'float-noise band, so a true zero reads 0 in its unit (Section 6)',
        () {
          expect(
            lastResult(press(const Tape(), '3 0 SIN × 1 0 m − 5 m =')),
            'Calc 0m',
          );
          expect(
            lastResult(press(const Tape(), '6 0 COS × 1 0 m − 5 m =')),
            'Calc 0m',
          );
          expect(
            lastResult(press(const Tape(), '4 5 TAN × 7 m − 7 m =')),
            'Calc 0m',
          );
          expect(
            lastResult(
              press(const Tape(), '3 0 SIN × 1 0 . 3 in − 5 . 1 5 in ='),
            ),
            'Calc 0ft 0in',
          );
          expect(
            lastResult(press(const Tape(), '1 0 m × SIN 3 0 − 5 m =')),
            'Calc 0m',
          );
          expect(
            lastResult(press(const Tape(), '5 m ÷ SIN 3 0 − 1 0 m =')),
            'Calc 0m',
          );
          expect(
            lastResult(press(const Tape(), '3 0 SIN × 1 0 m ÷ 5 m − 1 =')),
            'Calc 0',
          );
          expect(
            lastResult(press(const Tape(), '3 0 SIN × 1 0 kg − 5 kg =')),
            'Calc 0kg',
          );
          expect(
            lastResult(
              press(const Tape(), '3 0 SIN × 1 0 m − 4 . 9 9 9 9 m ='),
            ),
            'Calc 0.0001m',
            reason: 'a real 0.1mm left over is a number',
          );
          expect(
            lastResult(press(const Tape(), '2 m × SIN 4 5 × SIN 4 5 − 1 m =')),
            'Calc 0m',
            reason: 'sin 45° has no short decimal, so the band covers it',
          );
          expect(
            lastResult(
              press(const Tape(), '2 m × SIN 4 5 × SIN 4 5 − 0 . 9 9 9 9 m ='),
            ),
            'Calc 0.0001m',
          );
        },
      );

      test('B16: a real difference far below the rounding stays after a trig '
          'step, because an exact product is not kept to 1/8192 of a tick', () {
        for (final (keys, text) in [
          ('3 0 SIN × 1 0 m − 4 . 9 9 9 9 9 9 9 m =', 'Calc Under 0.0001m'),
          ('1 0 m ÷ TAN 4 5 − 9 . 9 9 9 9 9 9 9 m =', 'Calc Under 0.0001m'),
          ('3 0 SIN × 1 0 m × 2 − 9 . 9 9 9 9 9 9 9 m =', 'Calc Under 0.0001m'),
          ('3 0 SIN × 1 0 m ÷ 2 − 2 . 4 9 9 9 9 9 9 m =', 'Calc Under 0.0001m'),
          ('3 0 SIN × 1 0 in − 4 . 9 9 9 9 9 in =', 'Calc Under 1/16in'),
          ('3 0 SIN × 1 0 m − 5 . 0 0 0 0 0 0 1 m =', 'Calc Below zero'),
          ('3 0 SIN × 1 0 in − 5 in =', 'Calc 0ft 0in'),
        ]) {
          expect(lastResult(press(const Tape(), keys)), text, reason: keys);
        }
      });

      test('a true zero reads 0 also when the trig step went through an area '
          'or a volume', () {
        for (final keys in [
          '3 0 SIN × 1 0 m m ÷ 5 m − 1 m =',
          '4 5 TAN × 6 m m ÷ 2 m − 3 m =',
          '2 m × 2 m × SIN 3 0 ÷ 2 m − 1 m =',
          '3 0 SIN × 1 0 m m m ÷ 5 m m − 1 m =',
        ]) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc 0m',
            reason: keys,
          );
        }
        expect(
          lastResult(
            press(const Tape(), '3 0 SIN × 1 0 m m ÷ 5 m − 0 . 9 9 9 9 m ='),
          ),
          'Calc 0.0001m',
        );
      });

      test('a length scaled by trig answers and taken from itself is a true '
          'zero at every whole degree: a factor read to fifteen digits moves '
          'the length by more than the float noise of a sum', () {
        String keysOf(int degrees) => '$degrees'.split('').join(' ');
        for (var degrees = 1; degrees < 90; degrees++) {
          final angle = keysOf(degrees);
          final other = keysOf(90 - degrees);
          for (final (keys, zero) in [
            ('1 0 ft × TAN $angle × TAN $other − 1 0 ft =', '0ft 0in'),
            ('1 0 m × SIN $angle ÷ COS $other − 1 0 m =', '0m'),
            (
              '1 0 ft × TAN $angle × 1 0 ft ÷ TAN $angle − 1 0 0 ft ft =',
              '0ft²',
            ),
            ('1 0 ft × SIN $angle ÷ 5 ft ÷ SIN $angle − 2 =', '0'),
            (
              '1 0 ft × SIN $angle × 1 0 ft × 1 0 ft ÷ SIN $angle '
                  '− 1 0 0 0 ft ft ft =',
              '0ft³',
            ),
          ]) {
            expect(
              lastResult(press(const Tape(), keys)),
              'Calc $zero',
              reason: keys,
            );
          }
        }
        expect(
          lastResult(
            press(
              const Tape(),
              '1 0 m × TAN 1 × TAN 8 9 − 9 . 9 9 9 9 9 5 m =',
            ),
          ),
          'Calc Under 0.0001m',
          reason: 'a real difference is kept',
        );
      });

      test('a weight, an area or a volume scaled by the trig answers of a '
          'steep angle and taken from itself is a true zero too: the last '
          'digit of the angle moves such an answer a long way', () {
        String keysOf(int tenths) => '${tenths / 10}'.split('').join(' ');
        for (var tenths = 1; tenths < 900; tenths++) {
          final angle = keysOf(tenths);
          final other = keysOf(900 - tenths);
          for (final (keys, zero) in [
            ('2 5 kg × TAN $angle × TAN $other − 2 5 kg =', '0kg'),
            ('2 5 kg × SIN $angle ÷ COS $other − 2 5 kg =', '0kg'),
            ('2 5 kg × COS $angle ÷ SIN $other − 2 5 kg =', '0kg'),
            ('$angle TAN × TAN $other × 2 5 kg − 2 5 kg =', '0kg'),
            ('( $angle ( TAN × TAN $other × 2 5 kg − 2 5 kg =', '0kg'),
            ('$angle + 0 = TAN × TAN $other × 2 5 kg − 2 5 kg =', '0kg'),
            ('1 0 m × 7 m × TAN $angle × TAN $other − 7 0 m m =', '0m²'),
          ]) {
            expect(
              lastResult(press(const Tape(), keys)),
              'Calc $zero',
              reason: keys,
            );
          }
        }
        expect(
          lastResult(press(const Tape(), 'SIN 0 + SIN 3 0 − . 5 =')),
          'Calc 0',
          reason: 'an answer of 0 has no error to carry',
        );
        for (final keys in [
          '2 5 kg × TAN 1 × TAN 8 9 − 2 4 . 9 9 9 9 9 9 9 9 9 kg =',
          '8 9 . 6 8 1 6 9 TAN ÷ TAN 8 9 . 6 8 1 6 9 × 2 5 kg '
              '− 2 4 . 9 9 9 9 9 9 9 9 9 kg =',
          '2 5 kg × TAN . 1 × TAN 8 9 . 9 − 2 4 . 9 9 9 9 9 9 9 9 9 kg =',
        ]) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc Under 0.0001kg',
            reason: '$keys: a real difference is kept',
          );
        }
      });

      test('a true zero after an angle a hair from 90° or 180° is one too, '
          'where the last digit of the angle moves the answer the most', () {
        for (final (angle, other) in [
          ('. 0 0 1', '8 9 . 9 9 9'),
          ('. 0 0 0 7', '8 9 . 9 9 9 3'),
          ('. 0 0 0 3', '8 9 . 9 9 9 7'),
          ('. 0 0 0 1 3', '8 9 . 9 9 9 8 7'),
          ('. 0 0 0 1', '8 9 . 9 9 9 9'),
        ]) {
          final half = '1 7 9 ${other.substring(4)}';
          for (final (keys, zero) in [
            ('2 5 kg × TAN $angle × TAN $other − 2 5 kg =', '0kg'),
            ('2 5 kg × COS $other ÷ SIN $angle − 2 5 kg =', '0kg'),
            ('2 5 kg × SIN $half ÷ SIN $angle − 2 5 kg =', '0kg'),
            ('( $other ( TAN × TAN $angle × 2 5 kg − 2 5 kg =', '0kg'),
            ('1 0 m × 7 m × TAN $angle × TAN $other − 7 0 m m =', '0m²'),
          ]) {
            expect(
              lastResult(press(const Tape(), keys)),
              'Calc $zero',
              reason: keys,
            );
          }
        }
      });

      Tape carried(String steps) {
        var tape = const Tape();
        for (final keys in steps.split(' = ')) {
          if (tape.chips.lastOrNull case ResultChip(:final value)) {
            tape = Tape(
              chips: [ResultChip(key: Tape.calcKey, value: value)],
            );
          }
          tape = press(tape, '$keys =');
        }
        return tape;
      }

      test('a true zero reads 0 also when = was pressed on the way, which '
          'opens a new tape on the Calc and leaves its steps behind', () {
        for (final (steps, zero) in [
          ('1 0 m × TAN 1 × TAN 8 9 = − 1 0 m', '0m'),
          ('8 m × SIN 6 = ÷ COS 6 = ÷ TAN 6 = − 8 m', '0m'),
          (
            '2 5 0 0 mm × TAN 4 5 . 6 = × COS 4 5 . 6 = ÷ SIN 4 5 . 6 '
                '= − 2 5 0 0 mm',
            '0mm',
          ),
          ('2 . 4 m × TAN 8 5 = × COS 8 5 = ÷ SIN 8 5 = − 2 . 4 m', '0m'),
          ('1 6 ft × TAN 6 = × TAN 8 4 = − 1 6 ft', '0ft 0in'),
          ('2 5 kg × TAN 1 × TAN 8 9 = − 2 5 kg', '0kg'),
          ('1 0 m × 7 m × TAN 1 × TAN 8 9 = − 7 0 m m', '0m²'),
          ('7 kg × SIN 3 1 + 7 0 0 kg − 7 0 0 kg ÷ SIN 3 1 = − 7 kg', '0kg'),
          ('3 0 SIN × 1 0 0 0 kg − 4 9 9 . 5 kg = − . 5 kg', '0kg'),
          ('TAN 1 × TAN 8 9 = − 1', '0'),
        ]) {
          expect(lastResult(carried(steps)), 'Calc $zero', reason: steps);
        }
        expect(
          lastResult(carried('1 0 m × TAN 1 × TAN 8 9 = − 9 . 9 9 9 9 9 m')),
          'Calc Under 0.0001m',
          reason: 'a real difference is kept',
        );
        expect(
          lastResult(carried('1 0 m × 2 = − 1 9 . 9 9 9 9 9 9 9 9 9 9 9 9 m')),
          'Calc Under 0.0001m',
          reason: 'an exact Calc has no error to allow for',
        );
        expect(
          lastResult(
            carried(
              '1 0 0 0 0 1 3 kg ÷ 9 9 9 9 8 3 = '
              '− 1 . 0 0 0 0 3 0 0 0 0 5 0 9 kg',
            ),
          ),
          'Calc Under 0.0001kg',
          reason: 'nor when the sum itself is too long to keep exactly',
        );
      });

      test('a true zero after an inverse key reads 0, near a ratio of 1 and '
          'after a ratio that a difference left', () {
        for (final (keys, zero) in [
          ('3 1 2 ÷ 3 1 3 = ACOS SIN × 3 1 3 kg − 2 5 kg =', '0kg'),
          ('4 8 0 ft ÷ 4 8 1 ft = ACOS SIN × 4 8 1 ft − 3 1 ft =', '0ft 0in'),
          ('4 8 0 ÷ 4 8 1 = ACOS TAN × 4 8 0 ft − 3 1 ft =', '0ft 0in'),
          ('9 9 9 9 ÷ 1 0 0 0 1 = ACOS SIN × 1 0 0 0 1 m − 2 0 0 m =', '0m'),
          (
            '2 0 0 2 0 0 0 ÷ 2 0 0 2 0 0 1 = ACOS SIN × 2 0 0 2 0 0 1 kg '
                '− 2 0 0 1 kg =',
            '0kg',
          ),
          (
            'SIN 3 0 × 1 0 0 0 − 4 9 9 . 5 = ASIN SIN × 1 0 ft − 5 ft =',
            '0ft 0in',
          ),
          (
            'SIN 3 0 × 1 0 0 0 − 4 9 9 . 5 = ASIN SIN × 2 5 kg '
                '− 1 2 . 5 kg =',
            '0kg',
          ),
          ('3 ÷ 4 ATAN TAN × 4 m − 3 m =', '0m'),
        ]) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc $zero',
            reason: keys,
          );
        }
      });

      test('a tiny volume less a large one is Too large, though the '
          'difference cannot be written in its cubic millimetres', () {
        for (final keys in [
          '. 1 mm mm mm × TAN 8 9 . 9 9 9 9 9 9 − 1 0 0 0 0 0 m m m =',
          '. 1 mm mm mm × TAN 8 9 . 9 9 9 9 9 9 + 1 0 0 0 0 0 m m m =',
          '1 4 1 3 7 1 6 6 mm mm mm × SIN 3 1 − 7 2 8 1 1 7 8 mm mm mm '
              '× 9 9 9 9 9 9 9 − 1 0 0 0 0 0 m m m =',
        ]) {
          expect(
            press(const Tape(), keys).chips.last,
            const ErrorChip(CalculationError.outOfRange),
            reason: keys,
          );
        }
      });

      test('a landed tangent carries the error of its steep angle into what '
          'it goes on with', () {
        for (final (keys, zero) in [
          ('× TAN . 0 0 0 0 1 × 2 5 kg − 2 5 kg =', '0kg'),
          ('× TAN . 0 0 0 0 1 − 1 =', '0'),
        ]) {
          final typed = press(const Tape(), 'TAN 8 9 . 9 9 9 9 9');
          final answer = offered(typed);
          final landed = changed(typed.landAnswer(answer.key, answer.value));
          expect(lastResult(press(landed, keys)), 'Calc $zero', reason: keys);
        }
      });

      test('a difference the user can read is never taken for a zero, however '
          'steep the angle', () {
        for (final (keys, text) in [
          ('TAN 8 9 . 9 9 9 9 9 − 5 7 2 9 5 7 7 . 9 =', '0.041'),
          ('TAN 8 9 . 9 9 9 9 − 5 7 2 9 5 7 . 7 9 5 =', '0.0001'),
          (
            '3 0 kg × TAN 8 9 . 9 9 9 9 − 1 7 1 8 8 7 3 3 . 8 4 kg =',
            '0.013kg',
          ),
          (
            '1 ft × TAN 8 9 . 9 9 9 9 9 − 5 7 2 9 5 7 7 ft 1 1 in =',
            '0ft 0-5/16in',
          ),
        ]) {
          expect(
            lastResult(press(const Tape(), keys)),
            'Calc $text',
            reason: keys,
          );
        }
      });

      test('an operator after a trig answer too large to show goes on when '
          'the chain fails for another reason, and = names that one', () {
        const steep = 'TAN 8 9 . 9 9 9 9 9 9 9 9 5';
        for (final (keys, error) in [
          ('5 kg + $steep', CalculationError.dimensionError),
          ('5 kg + 3 ft × $steep', CalculationError.dimensionError),
          ('5 ÷ 0 × $steep', CalculationError.divisionByZero),
        ]) {
          final tape = press(const Tape(), '$keys ×');
          expect(tape.chips.last, isA<ValueChip>(), reason: keys);
          expect(
            tape.chips.whereType<ErrorChip>().where(
              (chip) => chip.error == CalculationError.outOfRange,
            ),
            isEmpty,
            reason: keys,
          );
          expect(
            press(const Tape(), '$keys =').chips.whereType<ErrorChip>().last,
            isA<ErrorChip>().having((chip) => chip.error, 'error', error),
            reason: keys,
          );
        }
        expect(
          press(const Tape(), '5 × $steep ×').chips.last,
          isA<ErrorChip>().having(
            (chip) => chip.error,
            'error',
            CalculationError.outOfRange,
          ),
        );
      });

      test('a trig answer carries the error of the angle it was asked of, '
          'larger where that angle is what a difference left', () {
        expect(
          lastResult(
            press(
              const Tape(),
              'ASIN . 5 × 1 0 0 0 − 2 9 9 1 0 . 1 = TAN × TAN . 1 × 2 5 kg '
              '− 2 5 kg =',
            ),
          ),
          'Calc 0kg',
        );
      });

      test('an angle less the same degrees is exactly zero, so its sine and '
          'its tangent are too', () {
        for (final (keys, text) in [
          ('ASIN . 5 − 3 0 =', 'Calc 0.00°'),
          ('ASIN . 5 − 3 0 = SIN × 1 0 ft =', 'Calc 0ft 0in'),
          ('ASIN . 5 − 3 0 = TAN × 1 0 ft =', 'Calc 0ft 0in'),
          ('3 0 − ASIN . 5 = SIN × 1 0 ft =', 'Calc 0ft 0in'),
          ('3 0 − ASIN . 5 = SIN × 2 5 0 0 kg =', 'Calc 0kg'),
          ('ATAN 1 × 4 . 1 − 1 8 4 . 5 = SIN × 1 m =', 'Calc 0m'),
          (
            'ASIN . 5 − 2 9 . 9 9 9 9 9 9 9 = SIN × 1 9 9 9 9 9 9 9 mm =',
            'Calc 0.035mm',
          ),
        ]) {
          expect(lastResult(press(const Tape(), keys)), text, reason: keys);
        }
        expect(
          press(const Tape(), 'ASIN . 5 − 3 0 =').chips.last,
          const ResultChip(key: Tape.calcKey, value: Angle(0)),
        );
      });

      test('a small number after a true zero is a real value, in every '
          'kind', () {
        const zero = '3 0 SIN × 1 9 9 9 9 9 9 9';
        for (final (keys, text) in [
          (
            '$zero m − 9 9 9 9 9 9 9 . 5 m + 0 . 0 0 0 0 0 0 0 1 m =',
            'Calc Under 0.0001m',
          ),
          (
            '$zero kg − 9 9 9 9 9 9 9 . 5 kg + 0 . 0 0 0 0 0 0 0 1 kg =',
            'Calc Under 0.0001kg',
          ),
          ('$zero m − 9 9 9 9 9 9 9 . 5 m =', 'Calc 0m'),
        ]) {
          expect(lastResult(press(const Tape(), keys)), text, reason: keys);
        }
      });

      test('a short length times or divided by a trig answer is an answer, '
          'though its exact fraction is near the limit, and every unit key '
          'converts it', () {
        final short = press(const Tape(), '1 in × SIN 1 . 2 =');
        expect(lastResult(short), 'Calc Under 1/16in');
        for (final (unit, text) in [
          (Unit.foot, 'Calc 0.0017ft'),
          (Unit.yard, 'Calc 0.0006yd'),
          (Unit.inch, 'Calc Under 1/16in'),
          (Unit.metre, 'Calc 0.0005m'),
        ]) {
          expect(
            lastResult(changed(short.pressUnit(unit))),
            text,
            reason: '$unit',
          );
        }
        expect(
          lastResult(press(const Tape(), '3 in ÷ SIN 3 7 . 1 =')),
          'Calc 0ft 5in',
        );
        expect(calc(press(const Tape(), '3 in ÷ COS 5 2 . 9')), 'Calc 0ft 5in');
      });

      test('a length divided by a steep tangent is a length: the check of the '
          'tick limit never outgrows the exact fraction', () {
        expect(
          lastResult(press(const Tape(), '1 0 m ÷ TAN 8 6 . 3 =')),
          'Calc 0.65m',
        );
      });

      test('a length times a trig answer is scaled from its exact value, not '
          'from its whole 1/64in ticks', () {
        expect(
          lastResult(press(const Tape(), '8 9 TAN × 1 0 0 0 mm =')),
          'Calc 57,289.96mm',
        );
        expect(
          lastResult(press(const Tape(), '8 9 TAN × 1 0 . 3 in =')),
          'Calc 49ft 2-1/16in',
        );
      });

      test('a trig answer times a length under one tick '
          'reads Under 1/16in, never Too small and never 0ft 0in', () {
        String landed(Tape tape) =>
            formatter.format((tape.chips.last as ResultChip).value);
        expect(
          landed(press(const Tape(), 'SIN 1 × 1 / 6 4 in =')),
          'Under 1/16in',
        );
        expect(
          landed(press(const Tape(), 'SIN 3 0 × 1 / 2 5 6 in =')),
          'Under 1/16in',
        );
        expect(
          landed(press(const Tape(), '1 / 6 4 in × 0 . 5 =')),
          'Under 1/16in',
        );
      });
    });

    group('prefix: the key before its number', () {
      test('S95: [SIN] opens Sine…, 38 offers the answer postfix lands', () {
        final opened = press(const Tape(), 'SIN');
        expect(
          opened.active,
          const ValueChip(key: 'Sine', keyWantsUnit: false, readsDegrees: true),
        );
        expect(opened.trigAnswer, isNull);
        final typed = press(opened, '3 8');
        expect(activeOf(typed).trigOperand, const Angle(38));
        final answer = offered(typed);
        expect(answer.key, 'Sine');
        expect(answer.sources, ['Sine']);
        expect(text(answer.value), '0.615661');
        final accepted = typed.append(
          ResultChip(key: 'Sine', value: answer.value),
        );
        expect(accepted.chips, press(const Tape(), '3 8 SIN').chips);
      });

      test('rule 4.11: both orders land one tape, Sine · degrees 38° and its '
          'answer', () {
        final postfix = press(const Tape(), '3 8 SIN');
        final prefix = press(const Tape(), 'SIN 3 8');
        final landed = prefix.append(
          ResultChip(key: 'Sine', value: offered(prefix).value),
        );
        expect(landed, postfix);
        expect(
          postfix.chips.first,
          const ValueChip(
            key: 'Sine',
            entry: EntryBuffer([Token(digits: '38')]),
            keyWantsUnit: false,
            readsDegrees: true,
            isActive: false,
          ),
        );
        expect((postfix.chips.first as ValueChip).trigOperand, const Angle(38));
        expect(lastResult(postfix), 'Sine 0.615661');
      });

      test('S97 and S101: an operator seals Sine 89° at its answer', () {
        final tape = press(const Tape(), 'SIN 8 9 × 5 6');
        expect((tape.chips.first as ValueChip).entry.text, '89');
        expect(
          tape.chips.first,
          isA<ValueChip>().having((chip) => chip.key, 'key', 'Sine'),
        );
        expect(lastResult(press(tape, '=')), 'Calc 55.99');
      });

      test('S98: Sine 54° − 56 = is Calc −55.19; [SIN] then reads the Calc '
          'as degrees (rule 4.9; decision tree row 181)', () {
        final landed = press(const Tape(), 'SIN 5 4 − 5 6 =');
        expect(lastResult(landed), 'Calc -55.19');
        expect(landed.endsWithResult, isTrue);
        final next = press(landed, 'SIN');
        expect(lastResult(next), 'Sine -0.821059');
        expect(next.active, isNull);
      });

      test('S103: the chain is worth the angle on the chip, Sine 80° × 56', () {
        expect(
          lastResult(press(const Tape(), 'SIN 8 0 × 5 6 =')),
          'Calc 55.15',
        );
      });

      test(
        'an empty chip takes the key and keeps its operator: 5 × sin 30°',
        () {
          final tape = press(const Tape(), '5 × SIN 3 0');
          expect(activeOf(tape).operator, Operator.multiply);
          expect(activeOf(tape).key, 'Sine');
          expect(lastResult(press(tape, '=')), 'Calc 2.5');
          expect(activeOf(press(const Tape(), '[Width] SIN')).key, 'Sine');
        },
      );

      test('a filled chip is sealed before the next trig chip opens', () {
        final tape = press(const Tape(), 'SIN 3 8 COS');
        expect(tape.chips.length, 2);
        expect((tape.chips.first as ValueChip).isActive, isFalse);
        expect(activeOf(tape).key, 'Cosine');
        expect(
          pressKey(press(const Tape(), '[Sides] 6'), 'SIN'),
          const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          reason: 'a Sides count is not an angle (Section 5.4)',
        );
        final chained = press(const Tape(), '5 × 3 SIN');
        expect(
          chained.chips.sublist(0, 2).whereType<ValueChip>(),
          hasLength(2),
        );
        expect(
          chained.active,
          const ValueChip(key: 'Sine', keyWantsUnit: false, readsDegrees: true),
        );
      });

      test('a unit on its number is refused, and the number stays bare', () {
        final tape = press(const Tape(), 'SIN 3 8');
        expect(
          tape.pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.trigTakesAnAngle),
        );
        expect(activeOf(tape).entry.text, '38');
      });

      test('Tangent 90° answers nothing and no key reads its digits', () {
        final tape = press(const Tape(), 'TAN 9 0');
        expect(activeOf(tape).asksAnUndefinedTrig, isTrue);
        expect(tape.trigAnswer, isNull);
        const refused = TapeRefused(TapeRefusal.trigCannotAnswer);
        expect(tape.pressOperator(Operator.multiply), refused);
        expect(tape.pressEquals(), refused);
        expect(tape.pressFunctionKey('Width'), refused);
        expect(tape.pressTrigKey(TrigFunction.sine), refused);
        expect(
          activeOf(press(const Tape(), 'SIN 9 0')).asksAnUndefinedTrig,
          isFalse,
        );
        expect(const ValueChip(key: 'Width').asksAnUndefinedTrig, isFalse);
      });

      test('a trig chip is not a named value for the rules', () {
        final tape = press(const Tape(), '[Width] 1 2 ft SIN 3 0 ×');
        expect(tape.namedValues.keys, ['Width']);
      });

      test('inside a bracket the key is refused', () {
        expect(
          press(const Tape(), '( 3').pressTrigKey(TrigFunction.sine),
          const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic),
        );
      });
    });
  });

  group('Tape inverse trig keys (F1b)', () {
    const outOfRange = TapeRefused(TapeRefusal.ratioOutOfRange);

    group('postfix: the key after its ratio', () {
      test('S58: a pending division is evaluated first, then the angle', () {
        final arctangent = press(const Tape(), '1 2 ÷ 2 3 ATAN');
        expect(arctangent.chips.length, 4);
        expect(result(arctangent.chips[2]), 'Calc 0.52');
        expect(lastResult(arctangent), 'Arctangent 27.55°');
        expect(arctangent.active, isNull);
        expect(
          lastResult(press(const Tape(), '1 2 ÷ 2 3 = ASIN')),
          'Arcsine 31.45°',
        );
        expect(
          lastResult(press(const Tape(), '1 2 ÷ 2 3 = ACOS')),
          'Arccosine 58.55°',
        );
        expect(
          lastResult(press(const Tape(), '1 2 ÷ 2 3 ASIN')),
          'Arcsine 31.45°',
        );
      });

      test('S70: 2 [ASIN] is refused, 0.5 [ASIN] is Arcsine 30.00°', () {
        final two = press(const Tape(), '2');
        expect(two.pressTrigKey(TrigFunction.arcsine), outOfRange);
        expect(two.pressTrigKey(TrigFunction.arccosine), outOfRange);
        expect(lastResult(press(two, 'ATAN')), 'Arctangent 63.43°');
        final half = press(const Tape(), '0 . 5 ASIN');
        expect(lastResult(half), 'Arcsine 30.00°');
        final operand = half.chips.first as ValueChip;
        expect(operand.isActive, isFalse);
        expect(operand.key, 'Arcsine');
        expect(operand.readsDegrees, isFalse);
        expect(operand.trigOperand, const Scalar(0.5));
        expect(lastResult(press(const Tape(), '1 ASIN')), 'Arcsine 90.00°');
        expect(lastResult(press(const Tape(), '1 ACOS')), 'Arccosine 0.00°');
      });

      test('rule 4.11: both orders land one tape, Arcsine · a ratio 0.5 and '
          'its answer', () {
        for (final key in ['ASIN', 'ACOS', 'ATAN']) {
          final postfix = press(const Tape(), '0 . 5 $key');
          final prefix = press(const Tape(), '$key 0 . 5');
          final landed = prefix.append(
            ResultChip(key: offered(prefix).key, value: offered(prefix).value),
          );
          expect(landed, postfix, reason: key);
        }
      });

      test('a ratio a hair past 1 in floating point is 1', () {
        expect(
          lastResult(press(const Tape(), '0 . 1 + 0 . 2 ÷ 0 . 3 ASIN')),
          'Arcsine 90.00°',
        );
        expect(
          press(
            const Tape(),
            '1 . 0 0 0 0 0 0 1',
          ).pressTrigKey(TrigFunction.arcsine),
          outOfRange,
        );
      });

      test('S110: a ratio over 1 is an ordinary roof for [ATAN]', () {
        expect(
          lastResult(press(const Tape(), '1 6 ÷ 1 2 ATAN')),
          'Arctangent 53.13°',
        );
        expect(
          lastResult(press(const Tape(), '1 6 ÷ 1 2 = ATAN')),
          'Arctangent 53.13°',
        );
        expect(
          press(const Tape(), '1 6 ÷ 1 2 =').pressTrigKey(TrigFunction.arcsine),
          outOfRange,
        );
      });

      test('two lengths divided give a ratio; a length is refused', () {
        expect(
          lastResult(press(const Tape(), '1 2 ft ÷ 2 3 ft ATAN')),
          'Arctangent 27.55°',
        );
        const needsARatio = TapeRefused(TapeRefusal.trigNeedsAPlainAngle);
        expect(
          press(const Tape(), '1 2 ft').pressTrigKey(TrigFunction.arctangent),
          needsARatio,
        );
        expect(
          press(const Tape(), '1 2 ft ÷ 2').pressTrigKey(TrigFunction.arcsine),
          needsARatio,
        );
      });

      test('an angle is not a ratio, typed or divided', () {
        final pitch = press(const Tape(), '[Pitch] 3 0');
        expect(pitch.pressTrigKey(TrigFunction.arctangent), outOfRange);
        expect(
          press(pitch, '÷ 2').pressTrigKey(TrigFunction.arcsine),
          outOfRange,
        );
        expect(activeOf(press(pitch, '× ACOS')).key, 'Arccosine');
      });

      test('a division that fails lands its error the way = does', () {
        final dividedByZero = press(const Tape(), '1 2 ÷ 0');
        expect(
          dividedByZero.pressTrigKey(TrigFunction.arctangent),
          dividedByZero.pressEquals(),
        );
        expect(
          press(const Tape(), '1 2 ÷ 0 ATAN').chips,
          contains(const ErrorChip(CalculationError.divisionByZero)),
        );
      });

      test('only a division builds the ratio: 12 × 23 opens Arctangent…', () {
        final tape = press(const Tape(), '1 2 × 2 3 ATAN');
        expect(
          tape.active,
          const ValueChip(key: 'Arctangent', keyWantsUnit: false),
        );
        expect(tape.chips.whereType<ResultChip>(), isEmpty);
        expect(
          pressKey(press(const Tape(), '[Sides] 6'), 'ASIN'),
          const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          reason: 'a Sides count is not an angle (Section 5.4)',
        );
        final arcsine = press(const Tape(), 'ASIN 0 . 5 ACOS');
        expect(arcsine.chips.length, 2);
        expect(activeOf(arcsine).key, 'Arccosine');
      });
    });

    group('which answers a trig key takes', () {
      test('a forward key after a Calc reads the plain number as degrees '
          '(rule 4.9; decision tree row 181)', () {
        final sine = press(const Tape(), '1 2 + 1 8 = SIN');
        expect(lastResult(sine), 'Sine 0.5');
        expect(sine.chips.length, 4);
        expect(
          lastResult(press(const Tape(), '1 2 + 1 8 = COS')),
          'Cosine 0.866025',
        );
        expect(lastResult(press(const Tape(), '9 × 5 = TAN')), 'Tangent 1');
        expect(
          lastResult(press(const Tape(), '1 2 + 0 = ATAN')),
          'Arctangent 85.24°',
        );
      });

      test('a trig key on the divisor ÷ 0 reopened drops the error chip, as '
          'an operator does (Section 5; decision tree row 44)', () {
        final retyped = press(const Tape(), '2 ÷ 0 = SIN');
        expect(retyped.chips.whereType<ErrorChip>(), isEmpty);
        expect(retyped.chips.length, 2);
        expect(activeOf(retyped).key, 'Sine');
        expect(lastResult(press(retyped, '3 0 =')), 'Calc 4');
      });

      test('S96: a ratio Calc is eaten, a sine is not an angle', () {
        expect(
          lastResult(press(const Tape(), '1 2 ÷ 2 3 = ASIN')),
          'Arcsine 31.45°',
        );
        final sine = press(const Tape(), '3 8 SIN');
        final cosine = press(sine, 'COS');
        expect(sine.endsWithResult, isTrue);
        expect(
          cosine.active,
          const ValueChip(
            key: 'Cosine',
            keyWantsUnit: false,
            readsDegrees: true,
          ),
        );
        final angle = press(const Tape(), '1 2 ÷ 2 3 ATAN SIN');
        expect(result(angle.chips[3]), 'Arctangent 27.55°');
        expect(lastResult(angle), 'Sine 0.462566');
        expect(
          activeOf(press(const Tape(), 'ASIN 2')).asksAnUndefinedTrig,
          isTrue,
        );
      });

      test('S106: a trig answer is not the next trig key\'s operand', () {
        final cosine = press(const Tape(), '1 8 0 0 COS');
        expect(
          text((cosine.chips.first as ValueChip).trigOperand),
          '1,800.00°',
        );
        expect(lastResult(cosine), 'Cosine 1');
        expect(activeOf(press(cosine, 'ACOS')).key, 'Arccosine');
        expect(press(cosine, 'ACOS').chips.last, isA<ValueChip>());
        expect(activeOf(press(const Tape(), '8 9 SIN ASIN')).key, 'Arcsine');
        final chained = press(const Tape(), '0 . 5 ASIN SIN');
        expect(chained.chips.length, 3);
        expect(result(chained.chips[1]), 'Arcsine 30.00°');
        expect(lastResult(chained), 'Sine 0.5');
      });

      test(
        'an angle answer is not a ratio, and its tangent can be undefined',
        () {
          final angle = press(const Tape(), 'ACOS 0 . 8 × 6 =');
          expect(lastResult(angle), 'Calc 221.22°');
          expect(activeOf(press(angle, 'ATAN')).key, 'Arctangent');
          expect(lastResult(press(angle, 'TAN')), 'Tangent 0.876032');
          expect(
            press(const Tape(), '0 ACOS').pressTrigKey(TrigFunction.tangent),
            const TapeRefused(TapeRefusal.tangentUndefined),
          );
          expect(
            press(const Tape(), '1 5 × 1 =').pressTrigKey(TrigFunction.sine),
            isA<TapeChanged>().having(
              (outcome) => lastResult(outcome.tape),
              'reads the Calc as degrees',
              'Sine 0.258819',
            ),
          );
        },
      );
    });

    group('prefix: the key before its ratio', () {
      test('S100: an out-of-range ratio keeps saying why', () {
        final tape = press(const Tape(), 'ACOS 4 5');
        expect(activeOf(tape).trigOperand, const Scalar(45));
        expect(activeOf(tape).asksAnUndefinedTrig, isTrue);
        expect(tape.trigAnswer, isNull);
        const refused = TapeRefused(TapeRefusal.trigCannotAnswer);
        expect(tape.pressOperator(Operator.multiply), refused);
        expect(tape.pressOperator(Operator.divide), refused);
        expect(tape.pressEquals(), refused);
        final roof = press(const Tape(), 'ATAN 1 2 ÷ 2 3');
        expect(answerText(roof), 'Arctangent(12 ÷ 23) 27.55°');
        expect(calc(roof), 'Calc 0.52');
      });

      test('S109: a lone operand offers its answer for the caller to land', () {
        final arctangent = press(const Tape(), 'ATAN 0 . 1');
        expect(answerText(arctangent), 'Arctangent 5.71°');
        expect(
          arctangent.pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
        );
        expect(
          answerText(press(const Tape(), 'ACOS 0 . 5')),
          'Arccosine 60.00°',
        );
        const rules = DeterministicRules();
        final pitch = rules
            .answersFor(
              press(const Tape(), '[Rise] 8 ft [Run] 6 ft').namedValues,
            )
            .firstWhere((a) => a.key == DeterministicRules.pitchRiseKey);
        expect(text(pitch.value), '16in/12in');
      });

      test('S110: [ATAN] 1.333 answers, [ASIN] 1.5 does not', () {
        expect(
          answerText(press(const Tape(), 'ATAN 1 . 3 3 3')),
          'Arctangent 53.12°',
        );
        final arcsine = press(const Tape(), 'ASIN 1 . 5');
        expect(arcsine.trigAnswer, isNull);
        expect(activeOf(arcsine).asksAnUndefinedTrig, isTrue);
      });

      test('S111: the answer names the operand it took, and = lands it', () {
        final roof = press(const Tape(), 'ATAN 1 6 ÷ 1 2');
        expect(answerText(roof), 'Arctangent(16 ÷ 12) 53.13°');
        expect(offered(roof).sources, ['Arctangent']);
        expect(calc(roof), 'Calc 1.33');
        final landed = press(roof, '=');
        expect(landed.chips.length, 3);
        expect(lastResult(landed), 'Arctangent(16 ÷ 12) 53.13°');
        expect(
          answerText(press(const Tape(), 'ATAN 3 2 ÷ 2 ÷ 1 2')),
          'Arctangent(32 ÷ 2 ÷ 12) 53.13°',
        );
        expect(
          answerText(press(const Tape(), 'ACOS 0 . 5')),
          'Arccosine 60.00°',
        );
      });

      test('S112: × seals the function, ÷ reaches only for [ATAN]', () {
        final arccosine = press(const Tape(), 'ACOS 0 . 8');
        expect(answerText(arccosine), 'Arccosine 36.87°');
        final sealed = press(arccosine, '× 6');
        expect(sealed.trigAnswer, isNull);
        expect(calc(sealed), 'Calc 221.22°');
        expect(lastResult(press(sealed, '=')), 'Calc 221.22°');
        expect(calc(press(const Tape(), 'SIN 3 0 × 6')), 'Calc 3');
        expect(calc(press(const Tape(), 'ATAN 1 × 2')), 'Calc 90.00°');
        final halved = press(const Tape(), 'ASIN 0 . 5 ÷ 2');
        expect(halved.trigAnswer, isNull);
        expect(calc(halved), 'Calc 15.00°');
        expect(calc(press(const Tape(), 'SIN 3 0 ÷ 2')), 'Calc 0.25');
      });

      test('the reach ends at anything but ÷ and a bare number', () {
        final times = press(const Tape(), 'ATAN 1 6 ÷ 1 2 × 2');
        expect(times.trigAnswer, isNull);
        expect(calc(times), 'Calc 106.26°');
        expect(
          calc(press(const Tape(), 'ATAN 1 6 ÷ 1 2 + 1')),
          calc(press(const Tape(), 'ATAN 1 6 ÷ 1 2 = + 1')),
        );
        final pitch = press(const Tape(), 'ATAN 1 6 ÷ [Pitch] 1 2');
        expect(pitch.trigAnswer, isNull);
        final sine = press(const Tape(), 'ATAN 1 6 ÷ SIN 3 0');
        expect(offered(sine).key, 'Sine');
        expect(calc(sine), 'Calc 172.85°');
        expect(press(const Tape(), 'ATAN 1 6 ÷').trigAnswer, isNull);
        final byZero = press(const Tape(), 'ATAN 1 6 ÷ 0');
        expect(byZero.trigAnswer, isNull);
        expect(byZero.runningTotal, isA<ChainFailed>());
        expect(press(const Tape(), 'ATAN 1 6 ÷ 1 2 ft').trigAnswer, isNull);
        expect(press(const Tape(), '2 ÷ 1 2').trigAnswer, isNull);
      });

      test('a chip before the ATAN stays in the chain (rule 4.6)', () {
        final sum = press(const Tape(), '5 + ATAN 1 6 ÷ 1 2');
        expect(answerText(sum), 'Arctangent(16 ÷ 12) 53.13°');
        expect(calc(sum), 'Calc 58.13°');
        expect(lastResult(press(sum, '=')), 'Calc 58.13°');
        expect(
          lastResult(press(const Tape(), '5 × ATAN 1 ÷ 1 =')),
          'Calc 225.00°',
        );
        expect(
          lastResult(press(const Tape(), '2 × 3 = × ATAN 1 6 ÷ 1 2 =')),
          'Calc 318.78°',
        );
        expect(
          calc(press(const Tape(), '5 + ATAN 1 6 ÷ 1 2 + 1')),
          calc(press(const Tape(), '5 + ATAN 1 6 ÷ 1 2 = + 1')),
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ 1 2 =')),
          'Arctangent(16 ÷ 12) 53.13°',
          reason: 'an Arctangent that starts the tape still lands its angle',
        );
      });

      test('a divisor of 0 fails the step, a lone [ATAN] 16 is its angle, '
          'and the reach stops at an answer', () {
        final byZero = press(const Tape(), 'ATAN 1 6 ÷ 0 × 2');
        expect(
          byZero.runningTotal,
          isA<ChainFailed>().having(
            (failed) => failed.error,
            'error',
            CalculationError.divisionByZero,
          ),
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 × 2 =')),
          'Calc 172.85°',
        );
        final lone = press(const Tape(), 'ATAN 1 6');
        expect(
          lone.runningTotal,
          ChainValue(activeOf(lone).value(parser)!, steps: 0),
          reason: 'a lone [ATAN] 16 is worth its angle, not its digits',
        );
        final landed = press(const Tape(), 'ATAN 1 6 ÷ 1 2 = ÷ 2');
        expect(landed.trigAnswer, isNull);
        expect(calc(landed), 'Calc 26.57°');
      });

      test('the divisor ÷ 0 reopened still joins the ratio (rule 4.11)', () {
        final retyped = press(const Tape(), 'ATAN 1 6 ÷ 0 = 1 2');
        expect(
          retyped.chips[1],
          const ErrorChip(CalculationError.divisionByZero),
        );
        expect(answerText(retyped), 'Arctangent(16 ÷ 12) 53.13°');
        expect(calc(retyped), 'Calc 1.33');
        expect(lastResult(press(retyped, '=')), 'Arctangent(16 ÷ 12) 53.13°');
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ 0 = 4 =')),
          'Arctangent(16 ÷ 4) 75.96°',
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ 1 2 ÷ 0 = 4 =')),
          'Arctangent(16 ÷ 12 ÷ 4) 18.43°',
        );
        expect(
          lastResult(press(const Tape(), '5 + ATAN 1 6 ÷ 0 = 1 2 =')),
          'Calc 58.13°',
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ 0 = 1 2 × 2 =')),
          'Calc 106.26°',
        );
        final twice = press(const Tape(), 'ATAN 1 6 ÷ 0 = 0 =');
        expect(twice.chips.length, 3, reason: 'one error chip, reopened again');
        expect(twice.trigAnswer, isNull);
        expect(press(const Tape(), 'ATAN 1 6 ÷ 0 =').trigAnswer, isNull);
        final sine = press(const Tape(), 'SIN 3 0 ÷ 0 = 2');
        expect(sine.trigAnswer, isNull, reason: 'only an Arctangent reaches');
        expect(lastResult(press(sine, '=')), 'Calc 0.25');
      });

      test('a bracket right after ÷ joins the ratio, named by its value', () {
        final open = press(const Tape(), 'ATAN 1 6 ÷ ( 3 + 1');
        expect(open.trigAnswer, isNull);
        final closed = press(open, '(');
        expect(answerText(closed), 'Arctangent(16 ÷ 4) 75.96°');
        expect(calc(closed), 'Calc 4');
        expect(lastResult(press(closed, '=')), 'Arctangent(16 ÷ 4) 75.96°');
        expect(
          lastResult(press(const Tape(), '5 + ATAN 1 6 ÷ ( 3 + 1 ( =')),
          'Calc 80.96°',
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ ( 2 × 2 ( ÷ 2 =')),
          'Arctangent(16 ÷ 4 ÷ 2) 63.43°',
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ 0 = ( 3 + 1 ( =')),
          'Arctangent(16 ÷ 4) 75.96°',
        );
        expect(
          lastResult(press(const Tape(), 'ATAN 1 6 ÷ ( 1 ÷ 3 ( =')),
          'Arctangent(16 ÷ 0.33) 88.81°',
        );
        final lengths = press(const Tape(), 'ATAN 1 6 ÷ ( 3 ft + 1 ft (');
        expect(lengths.trigAnswer, isNull, reason: 'a length is not a ratio');
        expect(lengths.runningTotal, isA<ChainFailed>());
        final beside = press(const Tape(), 'ATAN 1 6 ÷ 1 2 ( 3 + 1 (');
        expect(beside.trigAnswer, isNull, reason: 'a bracket with no ÷');
      });

      test('S102: an answer is rebuilt on the tape an edit left before it', () {
        ValueChip retyped(TapeChip chip, String digits) => (chip as ValueChip)
            .copyWith(entry: EntryBuffer([Token(digits: digits)]));
        String rebuilt(Tape before, TapeChip answer) {
          final chip = before.rebuiltTrigAnswer(answer as ResultChip);
          if (chip == null) throw StateError('$answer was not rebuilt');
          return result(chip);
        }

        final sine = press(const Tape(), '3 8 SIN');
        expect(
          rebuilt(
            Tape(chips: [retyped(sine.chips.first, '40')]),
            sine.chips.last,
          ),
          'Sine 0.642788',
        );
        final arcsine = press(const Tape(), '0 . 5 ASIN');
        expect(
          rebuilt(
            Tape(chips: [retyped(arcsine.chips.first, '0.6')]),
            arcsine.chips.last,
          ),
          'Arcsine 36.87°',
        );
        expect(
          Tape(
            chips: [retyped(arcsine.chips.first, '2')],
          ).rebuiltTrigAnswer(arcsine.chips.last as ResultChip),
          isNull,
        );
        final divided = press(const Tape(), '7 8 ÷ 8 9 ATAN');
        expect(
          rebuilt(press(const Tape(), '7 0 ÷ 8 9 ='), divided.chips.last),
          'Arctangent 38.19°',
        );
        final reach = press(const Tape(), 'ATAN 1 6 ÷ 1 2 =');
        expect(
          rebuilt(press(const Tape(), 'ATAN 1 4 ÷ 1 2'), reach.chips.last),
          'Arctangent(14 ÷ 12) 49.40°',
        );
        final chain = press(const Tape(), '5 + ATAN 1 6 ÷ 1 2 =');
        expect(
          press(
            const Tape(),
            '5 + ATAN 1 4 ÷ 1 2',
          ).rebuiltTrigAnswer(chain.chips.last as ResultChip),
          isNull,
          reason: 'a Calc is the chain\'s to recompute, not a trig answer',
        );
      });

      test('a unit on a ratio is refused, and the number stays bare', () {
        final tape = press(const Tape(), 'ASIN 0 . 5');
        expect(
          tape.pressUnit(Unit.foot),
          const TapeRefused(TapeRefusal.trigTakesAnAngle),
        );
        expect(activeOf(tape).entry.text, '0.5');
      });
    });
  });

  group('CA-1643: an angle result keeps the zeros of its two decimals, and '
      'an angle near 0° or 90° shows more (number display rules, part N8)', () {
    test('rows 134 to 137: 45° + 45 is 90.00°, 50° + 3.1 is 53.10°, ATAN 1 '
        'is 45.00° and 45° − 45 is 0.00°', () {
      for (final (keys, text) in const [
        ('[Pitch] 4 5 + 4 5 =', 'Calc 90.00°'),
        ('[Pitch] 5 0 + 3 . 1 =', 'Calc 53.10°'),
        ('1 ATAN', 'Arctangent 45.00°'),
        ('[Pitch] 4 5 − 4 5 =', 'Calc 0.00°'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('rows 91, 147 and 148: the arcsine of 0.00001 is 0.00057°, of '
        '0.0001 is 0.0057° and of -0.0001 is -0.0057°', () {
      for (final (keys, text) in const [
        ('0 . 0 0 0 0 1 ASIN', 'Arcsine 0.00057°'),
        ('0 . 0 0 0 1 ASIN', 'Arcsine 0.0057°'),
        ('1 − 1 . 0 0 0 1 = ASIN', 'Arcsine -0.0057°'),
      ]) {
        expect(lastResult(press(const Tape(), keys)), text, reason: keys);
      }
    });

    test('the arccosine of 0.00001 is 89.999°, and never reads 90.00°', () {
      expect(
        lastResult(press(const Tape(), '0 . 0 0 0 0 1 ACOS')),
        'Arccosine 89.999°',
      );
    });

    test('a typed angle stays as typed: 38.5 [SIN] keeps 38.5 on its chip', () {
      final tape = press(const Tape(), '3 8 . 5 SIN');
      expect((tape.chips.first as ValueChip).entry.text, '38.5');
    });
  });
}
