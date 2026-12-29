import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    'DMS' => tape.pressDmsKey(),
    'SIN' => tape.pressTrigKey(TrigFunction.sine),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    'ft' => tape.pressUnit(Unit.foot),
    'in' => tape.pressUnit(Unit.inch),
    '×' => tape.pressOperator(Operator.multiply),
    '+' => tape.pressOperator(Operator.add),
    '÷' => tape.pressOperator(Operator.divide),
    '/' => tape.typeFraction(),
    '=' => tape.pressEquals(),
    '(' => tape.pressBracket(),
    '⌫' => tape.backspace(),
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

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
  }

  String activeText(Tape tape) => activeOf(tape).entry.text;

  String lastResult(Tape tape) {
    if (tape.chips.last case ResultChip(:final key, :final value)) {
      return '$key ${formatter.format(value)}';
    }
    throw StateError('not a result: ${tape.chips.last}');
  }

  List<String> strip(Tape tape) => [
    for (final answer in rules.answersFor(tape.namedValues))
      '${answer.key}: ${formatter.format(answer.value)}',
  ];

  group('Tape D:M:S entry (F2a)', () {
    group('the second decimal point', () {
      test('S85: under Pitch, 23.16.45 reads 23°16\'45" and solves as '
          '23.28°', () {
        var tape = press(metric, '[Pitch] 2 3 . 1 6');
        expect(activeText(tape), '23.16');
        expect(strip(tape).first, 'Pitch-degrees: 23.16°');
        tape = press(tape, '.');
        expect(activeText(tape), '23°16\'00"');
        expect(activeOf(tape).entry.isDegreesMinutesSeconds, isTrue);
        tape = press(tape, '4 5');
        expect(activeText(tape), '23°16\'45"');
        expect(
          activeOf(tape).value(parser),
          const Angle(
            23 + 16 / 60 + 45 / 3600,
            spelling: AngleSpelling.degreesMinutesSeconds,
          ),
        );
        expect(strip(tape), [
          'Pitch-degrees: 23.28°',
          'Pitch-rise per 12in run: 5-3/16in/12in',
          'Pitch-grade: 43%',
        ]);
      });

      test('S85: a length key on an angle explains itself', () {
        final angle = press(const Tape(), '[Pitch] 2 3 . 1 6 . 4 5');
        expect(
          angle.pressUnit(Unit.inch),
          const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
        );
        expect(
          press(const Tape(), '3 8 DMS 3 0').pressUnit(Unit.foot),
          const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
        );
        expect(
          press(const Tape(), 'SIN 3 8 . 3 0 .').pressUnit(Unit.foot),
          const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
          reason: 'already an angle, before the trig key says it takes one',
        );
      });

      test('an angle answer whose decimal spelling is above the limit keeps '
          'its degrees, minutes and seconds, and so does one recalled into a '
          'chip', () {
        const tooLarge = TapeEntryRefused(EntryRefusal.tooLarge);
        final edge = press(
          const Tape(),
          '1 9 9 9 9 9 9 9 DMS 5 9 DMS 5 9 + 0 DMS 0 DMS 0 =',
        );
        expect(edge.pressDmsKey(), tooLarge);
        final below = press(
          const Tape(),
          '1 9 9 9 9 9 9 9 DMS 3 0 DMS 0 + 0 DMS 0 DMS 0 =',
        );
        expect(below.pressDmsKey(), isA<TapeChanged>());

        const angle = Angle(
          19999999 + 3599 / 3600,
          spelling: AngleSpelling.degreesMinutesSeconds,
        );
        final spelled = AngleMemory.spelledAnswer(
          angle,
          formatter: const QuantityFormatter(),
        )!;
        final recalled = Tape(
          chips: [
            ValueChip(
              key: PlainNumberKeys.pitch,
              entry: spelled,
              exact: (value: angle, spelled: spelled),
              keyWantsUnit: false,
              isActive: true,
            ),
          ],
        );
        expect(recalled.pressDmsKey(), tooLarge);
      });

      test('S85 under rule 4.10 (CA-1372): 89 is a legal decimal, and the '
          'point that would close it as minutes is refused — nothing '
          'carries into the degrees', () {
        final decimal = press(const Tape(), '[Pitch] 3 0 . 8 9');
        expect(activeText(decimal), '30.89');
        expect(
          decimal.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          decimal.pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        final closed = press(const Tape(), '[Pitch] 3 0 . 5 9 . 0 0');
        expect(activeText(closed), '30°59\'00"');
      });

      test('R1 (review of 19 Nov, F4): the point that would close three '
          'decimals of 60 or more as minutes says they must be under 60, '
          'never that the point comes next: [Pitch] 38.755 then . twice', () {
        final decimal = press(const Tape(), '[Pitch] 3 8 . 7 5 5');
        expect(activeText(decimal), '38.755');
        expect(
          decimal.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          decimal.pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
      });

      test('R2 (review of 3 Dec, F6): the point or the D:M:S key that would '
          'close three decimals under 60 as minutes has its own reason, '
          'whose Alert names ⌫, not the key just refused: [Pitch] 30.059 '
          'then . or D:M:S', () {
        final decimal = press(const Tape(), '[Pitch] 3 0 . 0 5 9');
        expect(
          decimal.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
        );
        expect(
          decimal.pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
        );
        expect(activeText(decimal), '30.059');
        expect(
          press(const Tape(), 'SIN 3 8 DMS 5 9').typeDigit('0'),
          const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
          reason: 'a third digit typed into open minutes keeps its words',
        );
      });

      test('R3: a leading 0 counts as a minute digit (rule 4.10), so the '
          'point or the D:M:S key after three decimals that start with 0 '
          'says a third digit is typed, under Pitch and SIN alike, whatever '
          'they read; three decimals of 60 or more after another digit are '
          'still minutes of 60 or more', () {
        const thirdDigit = TapeEntryRefused(
          EntryRefusal.minutesHaveAThirdDigit,
        );
        final pitch = press(const Tape(), '[Pitch] 3 0 . 0 6 0');
        expect(pitch.typeDigit('.'), thirdDigit);
        expect(pitch.pressDmsKey(), thirdDigit);
        expect(activeText(pitch), '30.060');
        expect(
          press(const Tape(), '[Pitch] 3 0 . 0 5 9 0').typeDigit('.'),
          thirdDigit,
        );
        final sine = press(const Tape(), 'SIN 3 8 . 0 6 0');
        expect(sine.typeDigit('.'), thirdDigit);
        expect(sine.pressDmsKey(), thirdDigit);
        expect(
          press(const Tape(), '[Pitch] 3 0 . 6 0 0').typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
      });

      test('rule 4.10 (CA-1372): the digit that makes a part 60 or more, or '
          'a third digit, is refused and the chip stays (decision tree rows '
          '172 to 174, 177, 370)', () {
        final minutes = press(const Tape(), 'SIN 3 8 DMS 7');
        expect(
          minutes.typeDigit('5'),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(activeText(minutes), '38°7\'00"');
        expect(
          press(const Tape(), '1 2 DMS 9').typeDigit('9'),
          const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
        );
        expect(
          press(const Tape(), 'SIN 3 8 DMS 5 9').typeDigit('0'),
          const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
        );
        final seconds = press(const Tape(), 'SIN 3 0 . 5 . 1 2');
        expect(
          seconds.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
        );
        expect(
          seconds.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
        );
        expect(
          formatter.format(seconds.trigAnswer!.value),
          '0.501309',
          reason:
              'the sine of 30°05\'12" is on offer, the 3 having changed '
              'nothing (row 175)',
        );
      });

      test('a bare number takes the point, and the trig keys read the '
          'angle (S87): 38°30\'00" [SIN] is the sine of 38.5°', () {
        final angle = press(const Tape(), '3 8 . 3 0 .');
        expect(activeText(angle), '38°30\'00"');
        expect(activeOf(angle).key, isNull);
        expect(lastResult(press(angle, 'SIN')), 'Sine 0.622515');
        expect(lastResult(press(const Tape(), '3 8 . 5 SIN')), 'Sine 0.622515');
      });

      test('a forward trig chip takes the point, an inverse one does not', () {
        expect(activeText(press(const Tape(), 'SIN 1 2 . 1 .')), '12°01\'00"');
        expect(
          press(const Tape(), 'ASIN 0 . 5').typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });

      test('Section 5.4: under Width, Slope or Sides the point is refused '
          'and the number stays as typed', () {
        for (final key in ['[Width]', '[Slope]', '[Sides]']) {
          final typed = press(const Tape(), '$key 1 2 . 5');
          expect(
            typed.typeDigit('.'),
            const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
            reason: key,
          );
          expect(activeText(typed), '12.5', reason: key);
        }
      });

      test('a third point is refused: an angle has three parts (rule 4.10, '
          'decision tree row 176)', () {
        final full = press(const Tape(), '2 3 . 1 6 . 4 5');
        expect(
          full.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
        );
      });

      test('a number that continues a compound cannot become an angle', () {
        expect(
          press(const Tape(), '1 8 ft 8 . 5').typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });
    });

    group('the D:M:S key', () {
      test('walkthrough 16.3: 38 [D:M:S] 30 [D:M:S] 45 types 38°30\'45", and '
          '[SIN] answers from 38.5125°', () {
        var tape = press(const Tape(), '3 8 DMS');
        expect(activeText(tape), '38°');
        tape = press(tape, '3 0');
        expect(activeText(tape), '38°30\'00"');
        tape = press(tape, 'DMS 4 5');
        expect(activeText(tape), '38°30\'45"');
        expect(
          tape.pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
          reason: 'a fourth segment is refused without eating the third',
        );
        expect(lastResult(press(tape, 'SIN')), 'Sine 0.622685');
        final operand = press(tape, 'SIN').chips.first as ValueChip;
        expect(formatter.format(operand.trigOperand!), '38°30\'45"');
      });

      test('the key is the second decimal point made visible: 38.3 [D:M:S] '
          'closes the minutes', () {
        expect(activeText(press(const Tape(), '3 8 . 3 DMS')), '38°03\'00"');
        expect(activeText(press(const Tape(), '3 8 . DMS')), '38°');
        expect(
          activeText(press(const Tape(), '[Pitch] 2 3 . 1 6 DMS 4 5')),
          '23°16\'45"',
        );
      });

      test('a point after the key opens the next segment, as the key does', () {
        expect(
          activeText(press(const Tape(), '3 8 DMS 3 0 . 4 5')),
          '38°30\'45"',
        );
        expect(
          activeText(press(const Tape(), '[Pitch] 3 8 DMS . 4 5')),
          '38°00\'45"',
        );
        final full = press(const Tape(), '3 8 DMS 3 0 DMS 4 5');
        expect(
          full.typeDigit('.'),
          const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
        );
      });

      test('S113: the padding is the seal, on the entry side', () {
        expect(activeText(press(const Tape(), '3 8 DMS 5')), '38°5\'00"');
        expect(activeText(press(const Tape(), '3 8 DMS 5 9')), '38°59\'00"');
        expect(activeText(press(const Tape(), '3 8 DMS 5 DMS')), '38°05\'00"');
        expect(activeText(press(const Tape(), '3 8 DMS 5 DMS 9')), '38°05\'9"');
      });

      test('Section 5.4: on a value with a unit it is an angle format, not a '
          'length', () {
        expect(
          press(const Tape(), '3 8 ft').pressDmsKey(),
          const TapeRefused(TapeRefusal.dmsNeedsAPlainAngle),
        );
        expect(
          press(const Tape(), '1 8 ft 8').pressDmsKey(),
          const TapeRefused(TapeRefusal.dmsNeedsAPlainAngle),
        );
      });

      test('under a key that does not take an angle it is refused as the '
          'point is', () {
        expect(
          press(const Tape(), '[Width] 1 2').pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
        );
        expect(
          press(const Tape(), 'ACOS 0 . 5').pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
        );
      });

      test('with nothing typed it asks for a number', () {
        expect(
          const Tape().pressDmsKey(),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
        expect(
          press(const Tape(), '[Pitch]').pressDmsKey(),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
        expect(
          press(const Tape(), '1 2 ÷ 2 3 =').pressDmsKey(),
          const TapeRefused(TapeRefusal.typeANumberFirst),
        );
      });

      test('inside a bracket it is refused, as a function key is', () {
        expect(
          press(const Tape(), '( 3 8').pressDmsKey(),
          const TapeRefused(TapeRefusal.bracketsHoldPlainArithmetic),
        );
      });

      test('a fraction cannot be an angle', () {
        expect(
          press(const Tape(), '7 / 1 6').pressDmsKey(),
          const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
        );
        expect(
          press(const Tape(), '3 8 DMS').typeFraction(),
          const TapeEntryRefused(EntryRefusal.decimalCannotTakeFraction),
        );
      });

      test('backspace steps back through the segments to the plain number', () {
        var tape = press(const Tape(), '3 8 DMS 3 0 DMS 4 5 ⌫');
        expect(activeText(tape), '38°30\'4"');
        tape = press(tape, '⌫ ⌫ ⌫');
        expect(activeText(tape), '38°3\'00"');
        tape = press(tape, '⌫ ⌫');
        expect(activeText(tape), '38');
        expect(activeOf(tape).value(parser), const Scalar(38));
      });
    });

    group('a key that leaves the chip closes the open field (rule 4.10)', () {
      String firstText(Tape tape) => (tape.chips.first as ValueChip).entry.text;

      test('38 [D:M:S] 15 [SIN] reads 38°15\'00" on the chip and answers '
          'from 38.25°', () {
        final tape = press(const Tape(), '3 8 DMS 1 5 SIN');
        expect(firstText(tape), '38°15\'00"');
        expect(lastResult(tape), 'Sine 0.619094');
      });

      test('an operator, a function key and a closing bracket close the '
          'field alike, and whole degrees alone seal to 38°00\'00"', () {
        expect(firstText(press(const Tape(), '3 8 DMS 1 5 +')), '38°15\'00"');
        expect(firstText(press(const Tape(), '3 8 DMS +')), '38°00\'00"');
        expect(lastResult(press(const Tape(), '3 8 DMS SIN')), 'Sine 0.615661');
        expect(
          firstText(press(const Tape(), '3 8 DMS 5 [Pitch]')),
          '38°05\'00"',
        );
        final bracket = press(const Tape(), '( 2 3 . 1 6 . 5 (');
        expect((bracket.chips.last as BracketChip).expression, '(23°16\'05")');
      });

      test('typed seconds pad when the field closes, and 59 is the most a '
          'part holds (CA-1372)', () {
        expect(
          firstText(press(const Tape(), '3 8 DMS 3 0 DMS 5 ×')),
          '38°30\'05"',
        );
        final full = press(const Tape(), '3 8 DMS 3 0 DMS 5 9 + 1 =');
        expect(firstText(full), '38°30\'59"');
        expect(lastResult(full), 'Calc 39.52°');
      });

      test('= with nothing to compute still closes the field, and says so', () {
        final outcome = press(const Tape(), '3 8 DMS 1 5').pressEquals();
        expect(outcome, isA<TapeChanged>());
        final closed = outcome as TapeChanged;
        expect(closed.notice, TapeNotice.entryClosedNothingToCompute);
        expect(activeText(closed.tape), '38°15\'00"');
        expect(
          press(const Tape(), '3 8 DMS 3 0 DMS 4 5').pressEquals(),
          const TapeRefused(TapeRefusal.nothingToCompute),
          reason: 'nothing was open, so nothing changed',
        );
      });

      test('⌫ brings the chip back without the seal\'s padding, so a digit '
          'continues what was typed; sealing it again changes nothing', () {
        final sealed = press(const Tape(), '3 8 DMS 1 5 +');
        final reopened = press(sealed, '⌫');
        expect(activeText(reopened), '38°15\'00"');
        expect(press(reopened, '+'), sealed);
        expect(activeText(press(reopened, '5')), '38°15\'5"');
        expect(
          activeText(press(reopened, '⌫')),
          '38°15\'00"',
          reason: 'the empty seconds close and the minutes reopen',
        );
        expect(activeText(press(reopened, '⌫ ⌫')), '38°1\'00"');
        expect(
          activeText(press(const Tape(), '3 8 DMS 3 0 DMS + ⌫ 7')),
          '38°30\'7"',
        );
        expect(
          activeText(press(const Tape(), '3 8 DMS 3 0 DMS 5 + ⌫ 7')),
          '38°30\'57"',
        );
        expect(
          activeText(press(const Tape(), '3 8 DMS 3 0 DMS 4 5 + ⌫')),
          '38°30\'45"',
        );
      });

      test('R1 (review of 19 Nov, F1): 38 [D:M:S] + ⌫ ⌫ reopens the minutes '
          'without the seal\'s 0, so 4 5 types 38°45\'00"; R2 (review of 3 '
          'Dec, F5): a 0 the user typed comes back, so 0 5 + ⌫ ⌫ then 3 is '
          'refused', () {
        final sealed = press(const Tape(), '3 8 DMS +');
        expect(firstText(sealed), '38°00\'00"');
        final reopened = press(sealed, '⌫ ⌫');
        expect(activeOf(reopened).entry.tokens.single.minutes, '');
        expect(activeText(press(reopened, '4 5')), '38°45\'00"');
        final typedZero = press(const Tape(), '3 8 DMS 0 5 + ⌫ ⌫');
        expect(activeText(typedZero), '38°05\'00"');
        expect(
          typedZero.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
        );
        expect(
          activeText(press(const Tape(), '3 8 DMS 4 5 + ⌫ ⌫')),
          '38°45\'00"',
          reason: 'typed minutes come back as typed',
        );
      });

      test('⌫ keeps a 0 the user typed in the seconds: 30 . 0 5 + ⌫ reads '
          '38°30\'05" and refuses a third digit, 0 0 keeps both zeros, and 5 '
          'alone comes back as 5 and takes a second digit (CA-1585; Section '
          '6; rule 4.10)', () {
        for (final (keys, reopened) in const [
          ('3 8 DMS 3 0 . 0 5 +', '38°30\'05"'),
          ('3 8 DMS 3 0 . 0 0 +', '38°30\'00"'),
          ('[Pitch] 3 8 DMS 3 0 . 0 5 +', '38°30\'05"'),
          ('3 8 DMS 3 0 . 0 5 SIN', '38°30\'05"'),
          ('( 3 8 . 3 0 . 0 5 +', '38°30\'05"'),
        ]) {
          final back = press(const Tape(), '$keys ⌫');
          final text = switch (back.chips.last) {
            BracketChip(:final expression) => expression.substring(1),
            _ => activeText(back),
          };
          expect(text, reopened, reason: keys);
          expect(
            back.typeDigit('3'),
            const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
            reason: keys,
          );
        }
        final one = press(const Tape(), '3 8 DMS 3 0 . 5 +');
        expect(firstText(one), '38°30\'05"');
        expect(activeText(press(one, '⌫')), '38°30\'5"');
        expect(activeText(press(one, '⌫ 3')), '38°30\'53"');
        final zero = press(const Tape(), '3 8 DMS 3 0 . 0 +');
        expect(firstText(zero), '38°30\'00"');
        expect(activeText(press(zero, '⌫ 5')), '38°30\'05"');
      });

      test('a chip tapped open shows the seconds as typed too: 0 5 keeps its '
          '0 and refuses a third digit, 5 alone takes one (CA-1585; decision '
          'tree row 658)', () {
        final typedZero = changed(
          press(const Tape(), 'SIN 3 8 DMS 3 0 . 0 5 + 1').tapChip(0),
        );
        expect((typedZero.chips.first as ValueChip).entry.text, '38°30\'05"');
        expect(
          typedZero.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
        );
        final one = changed(
          press(const Tape(), 'SIN 3 8 DMS 3 0 . 5 + 1').tapChip(0),
        );
        expect((one.chips.first as ValueChip).entry.text, '38°30\'5"');
        expect(
          (changed(one.typeDigit('3')).chips.first as ValueChip).entry.text,
          '38°30\'53"',
        );
      });

      test('⌫ after an = that had nothing to compute takes the digit typed, '
          'not the padding (CA-1585; Section 6)', () {
        final closed = press(const Tape(), '3 8 DMS 3 0 . 5 =');
        expect(activeText(closed), '38°30\'05"');
        expect(
          closed.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
        );
        expect(activeText(press(closed, '⌫')), '38°30\'00"');
        expect(activeText(press(closed, '⌫ 7')), '38°30\'7"');
      });

      for (final (keys, shown) in [
        ('3 8 DMS 3 0 = ⌫', '38°3\'00"'),
        ('3 8 DMS 0 5 = ⌫', '38°0\'00"'),
        ('3 8 DMS 3 0 = ⌫ ⌫', '38°'),
        ('3 8 DMS = ⌫', '38°'),
        ('3 8 DMS 3 0 . ⌫', '38°30\'00"'),
        ('3 8 DMS 3 0 . ⌫ ⌫', '38°3\'00"'),
        ('3 8 DMS 3 0 + ⌫', '38°30\'00"'),
        ('3 8 DMS 3 0 + ⌫ ⌫', '38°30\'00"'),
      ]) {
        test('the first ⌫ after = shows on the screen, and a ⌫ after a point '
            'or an operator takes that key only (row 303; rule 4.10): '
            '$keys reads $shown', () {
          expect(activeText(press(const Tape(), keys)), shown);
        });
      }

      test('the first ⌫ shows on the screen also after = closed an edit of the '
          'angle (row 303)', () {
        final edited = changed(press(const Tape(), '3 8 DMS 3 0').tapChip(0));
        final closed = press(edited, '=');
        expect(closed.active, isNull);
        expect(activeText(press(closed, '⌫')), '38°3\'00"');
      });

      test('R2 (review of 3 Dec, F5): ⌫ after the point that closed the '
          'minutes keeps every digit typed in them, a 0 included, so a third '
          'digit is still refused (Section 6; rule 4.10)', () {
        final typed = press(const Tape(), '3 8 DMS 0 5 . ⌫');
        expect(activeText(typed), '38°05\'00"');
        expect(activeOf(typed).entry.tokens.single.seconds, isNull);
        expect(
          typed.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
        );
        final zeros = press(const Tape(), '3 8 DMS 0 0 . ⌫');
        expect(activeText(zeros), '38°00\'00"');
        expect(activeOf(zeros).entry.tokens.single.minutes, '00');
        expect(
          zeros.typeDigit('3'),
          const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
        );
      });

      test('the padding goes whichever chip ⌫ removes to get back: a result, '
          'an empty bracket or one it reopens', () {
        expect(
          activeText(press(const Tape(), '3 8 DMS 1 5 SIN ⌫ 5')),
          '38°15\'5"',
        );
        expect(
          activeText(press(const Tape(), '3 8 . 1 5 . ( ⌫ 5')),
          '38°15\'5"',
        );
        final reopened = press(const Tape(), '( 3 8 . 1 5 . ( ⌫ 5');
        expect((reopened.chips.last as BracketChip).expression, '(38°15\'5"');
        expect(
          activeText(press(const Tape(), '1 8 ft 8 in + ⌫')),
          '18ft 8in',
          reason: 'only an angle has padding to lose',
        );
      });
    });

    group('an angle answer converts in place', () {
      test('walkthrough 16.3: 12 ÷ 23 [ASIN] = 31.45° toggles to 31°26\'56" '
          'and back', () {
        var tape = press(const Tape(), '1 2 ÷ 2 3 ASIN');
        expect(lastResult(tape), 'Arcsine 31.45°');
        final stored = (tape.chips.last as ResultChip).value as Angle;
        tape = press(tape, 'DMS');
        expect(lastResult(tape), 'Arcsine 31°26\'56"');
        expect(
          (tape.chips.last as ResultChip).value,
          Angle(stored.degrees, spelling: AngleSpelling.degreesMinutesSeconds),
          reason: 'converted from the stored value, never the 2dp text',
        );
        tape = press(tape, 'DMS');
        expect(lastResult(tape), 'Arcsine 31.45°');
        expect((tape.chips.last as ResultChip).value, stored);
      });

      test('S107: a whole-degree answer keeps its minutes segment, and the '
          'round trip is lossless', () {
        expect(
          lastResult(press(const Tape(), '1 ACOS DMS')),
          'Arccosine 0°00\'00"',
        );
        expect(
          lastResult(press(const Tape(), '0 . 5 ASIN DMS')),
          'Arcsine 30°00\'00"',
        );
        final roof = press(const Tape(), '1 2 ÷ 2 3 ATAN');
        expect(lastResult(roof), 'Arctangent 27.55°');
        expect(lastResult(press(roof, 'DMS')), 'Arctangent 27°33\'10"');
        expect(lastResult(press(roof, 'DMS DMS')), 'Arctangent 27.55°');
      });

      test('Section 8: a pitch answer has no D:M:S, in any of its three '
          'spellings, and the key says why', () {
        const pitches = {
          DeterministicRules.pitchRiseKey: AngleSpelling.risePerFoot,
          DeterministicRules.pitchDegreesKey: AngleSpelling.degrees,
          DeterministicRules.pitchGradeKey: AngleSpelling.grade,
        };
        for (final MapEntry(:key, value: spelling) in pitches.entries) {
          final pitch = const Tape().append(
            ResultChip(
              key: key,
              value: Angle(26.57, spelling: spelling),
            ),
          );
          expect(
            pitch.pressDmsKey(),
            const TapeRefused(TapeRefusal.pitchHasNoDms),
            reason: key,
          );
        }
        final calc = press(const Tape(), '0 . 5 ASIN × 2 =');
        expect(lastResult(calc), 'Calc 60°');
        expect(
          lastResult(press(calc, 'DMS')),
          'Calc 60°00\'00"',
          reason: 'an angle answer under any other key still converts',
        );
      });
    });

    group('an angle typed as D:M:S is an angle in the arithmetic', () {
      test('S114: 60° + 12°01\'00" = 72.02°', () {
        final tape = press(const Tape(), '0 . 5 ACOS + 1 2 . 1 . =');
        expect(lastResult(tape), 'Calc 72.02°');
      });

      test('38°30\'00" × 2 is 77°, and × 2ft is a Dimension Error', () {
        expect(
          lastResult(press(const Tape(), '3 8 DMS 3 0 × 2 =')),
          'Calc 77°',
        );
        final error = press(const Tape(), '3 8 DMS 3 0 × 2 ft =');
        expect(
          error.chips.last,
          const ErrorChip(CalculationError.dimensionError),
        );
      });

      test('an inverse key refuses it, since a ratio has no minutes', () {
        expect(
          press(const Tape(), '0 . 3 0 .').pressTrigKey(TrigFunction.arcsine),
          const TapeRefused(TapeRefusal.ratioOutOfRange),
        );
      });

      test('inside a bracket the point promotes a bare number too', () {
        expect(
          lastResult(press(const Tape(), '( 3 8 . 3 0 . + 1 ( =')),
          'Calc 39.5°',
        );
      });
    });
  });
}
