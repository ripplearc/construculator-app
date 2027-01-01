import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const metric = Tape(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  /// A unit under a dimension key (Length, Width) takes lengths only, as the
  /// bloc tells the tape; a bare number takes any unit.
  TapeOutcome unit(Tape tape, Unit unit) => tape.pressUnit(
    unit,
    holdsLengthOnly: LengthOnlyKeys.all.contains(tape.beingTyped?.key),
  );

  TapeOutcome pressOnce(Tape tape, String key) => switch (key) {
    'ft' => unit(tape, Unit.foot),
    'in' => unit(tape, Unit.inch),
    'yd' => unit(tape, Unit.yard),
    'lbs' => unit(tape, Unit.pound),
    '+' => tape.pressOperator(Operator.add),
    '×' => tape.pressOperator(Operator.multiply),
    '÷' => tape.pressOperator(Operator.divide),
    '=' => tape.pressEquals(),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '(' => tape.pressBracket(),
    '[SIN]' => tape.pressTrigKey(TrigFunction.sine),
    '[ASIN]' => tape.pressTrigKey(TrigFunction.arcsine),
    '[ACOS]' => tape.pressTrigKey(TrigFunction.arccosine),
    '[TAN]' => tape.pressTrigKey(TrigFunction.tangent),
    _ when key.startsWith('tap:') => tape.tapChip(int.parse(key.substring(4))),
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
      if (key.isEmpty) continue;
      current = changed(pressOnce(current, key));
    }
    return current;
  }

  /// Lands the rules' answer named [key], as accepting its strip chip does.
  Tape land(Tape tape, String key) {
    final answer = const DeterministicRules()
        .answersFor(tape.namedValues)
        .firstWhere((answer) => answer.key == key);
    return changed(tape.landAnswer(key, answer.value));
  }

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final operator, :final entry) =>
          '${operator?.symbol ?? ''}${key ?? ''}${entry.text}',
        ResultChip(:final key, :final value) =>
          '$key${formatter.format(value)}',
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  /// Length 22ft, Width 18ft 8in and the Area they earn (walkthrough 11.1).
  Tape lengthWidthArea() =>
      land(press(const Tape(), '[Length] 2 2 ft [Width] 1 8 ft 8 in'), 'Area');

  group('Tape — a chip reopened by a tap (rule 4.8, Section 5.5)', () {
    test('a tap on a finished chip reopens it in place with its old value, '
        'and the chips after it stay (S64)', () {
      final tape = changed(lengthWidthArea().tapChip(0));

      expect(texts(tape), ['Length22ft', 'Width18ft 8in', 'Area410.67ft²']);
      expect(tape.editing!.index, 0);
      expect(tape.active!.key, 'Length');
      expect(tape.beingTyped!.key, 'Length');
      expect((tape.chips[1] as ValueChip).isActive, isFalse);
    });

    test('a chip being typed at the end is entry, not an edit', () {
      final tape = press(const Tape(), '[Length] 2 2 ft');

      expect(tape.editing, isNull);
      expect(tape.active, isNotNull);
    });

    test('the reopened last chip of the tape is an edit too: a unit that '
        'cannot continue it is refused in place and never split into a new '
        'chip, and a tap on another chip does not abandon it '
        '(rule 4.8; doc lines 726 and 3552)', () {
      final width = press(
        const Tape(),
        '[Length] 2 2 ft [Width] 1 8 ft 8 in tap:1 tap:1 tap:1',
      );
      expect(
        width.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 1),
      );
      expect(width.active, isNotNull);
      final seven = press(width, '7');
      expect(
        unit(seven, Unit.yard),
        const TapeEntryRefused(EntryRefusal.cannotAppendUnit),
      );
      expect(texts(seven), ['Length22ft', 'Width18ft 8in 7']);
      final emptied = press(width, '⌫ ⌫ ⌫ ⌫ ⌫');
      expect(texts(emptied), ['Length22ft', 'Width']);
      expect(
        emptied.tapChip(0),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
        reason: 'the emptied Width is an edit, not a chip a key just opened',
      );
      final middle = press(
        const Tape(),
        '[Length] 2 2 ft [Width] 1 8 ft [Height] 8 ft tap:1 ⌫ ⌫ ⌫',
      );
      expect(
        middle.tapChip(0),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
        reason: 'mid-tape the same tap is refused the same way',
      );
      expect(texts(press(emptied, '2 0 ft tap:1')), [
        'Length22ft',
        'Width20ft',
      ]);
    });

    test('⌫ after a tap sealed the last value reopens it and removes one '
        'step, never the whole value (B5; "⌫ removes the last token")', () {
      for (final (keys, chips) in [
        ('1 2 ft + 5 ft tap:1 tap:1 ⌫', ['12ft', '+5']),
        ('1 2 ft + 5 ft tap:0 tap:0 ⌫', ['12ft', '+5']),
        (
          '[Length] 2 2 ft [Width] 1 8 ft 8 in tap:1 tap:1 ⌫',
          ['Length22ft', 'Width18ft 8'],
        ),
        ('1 2 ft tap:0 tap:0 ⌫', ['12']),
      ]) {
        final sealed = press(const Tape(), keys.substring(0, keys.length - 2));
        expect(sealed.active, isNull, reason: keys);
        final tape = changed(sealed.backspace());
        expect(texts(tape), chips, reason: keys);
        expect(tape.editing, isNull, reason: keys);
        expect(tape.active, same(tape.chips.last), reason: keys);
      }
      expect(
        texts(press(const Tape(), '1 2 ft + 5 ft tap:1 tap:1 ⌫ in')),
        ['12ft', '+5in'],
        reason: 'the keys type into the value ⌫ reopened',
      );
      expect(
        texts(press(const Tape(), '1 2 ft + 5 ft tap:1 tap:1 ⌫ ⌫ ⌫')),
        ['12ft'],
        reason: 'with nothing left in it the chip goes, as an active one does',
      );
      final resealed = press(
        const Tape(),
        '1 2 ft + 5 ft tap:1 tap:1 tap:1 tap:1 ⌫',
      );
      expect(texts(resealed), ['12ft', '+5']);
      expect(
        resealed.editing,
        isNull,
        reason:
            'the seal of an edit clears its mark, so the chip ⌫ reopens '
            'after it is entry again',
      );
      final edited = press(const Tape(), '1 2 ft + 5 ft tap:1 tap:1 tap:1 ⌫');
      expect(texts(edited), ['12ft', '+5']);
      expect(
        edited.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 1),
        reason:
            'a tap on the sealed chip reopens it as an edit, and ⌫ '
            'removes one step there too',
      );
    });

    test('a chip ⌫ reopens at the end of the tape is entry again, once an '
        'edit of it has sealed', () {
      final tape = press(const Tape(), '1 8 ft × 4 ft tap:0 tap:0 ⌫');
      expect(texts(tape), ['18ft', '×4']);
      expect(tape.active, isNotNull);
      expect(tape.editing, isNull);
      expect(
        press(tape, '⌫').pressEquals(),
        const TapeRefused(TapeRefusal.operatorNeedsANumber),
        reason: 'an emptied edit would say "Finish this value first"',
      );
    });

    test('an edit that leaves a trig chip with a value it cannot answer '
        'seals all the same, so the result after it can be removed and '
        'named (B2; Section 5.5 "Arcsine removed"; decision tree row 274)', () {
      final edited = press(const Tape(), '0 . 5 [ASIN] × 2 = tap:0 ⌫ ⌫ ⌫ 2');
      expect(
        edited.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 0),
      );
      final sealed = changed(edited.tapChip(0));
      expect(sealed.editing, isNull);
      expect(sealed.active, isNull);
      expect(texts(sealed)[0], 'Arcsine2');
      expect(
        press(const Tape(), '[ASIN] 0 . 5 × 2 = tap:0 ⌫ ⌫ ⌫ 2').pressEquals(),
        isA<TapeChanged>(),
      );
      expect(
        press(const Tape(), '[ASIN] 2').pressOperator(Operator.multiply),
        const TapeRefused(TapeRefusal.trigCannotAnswer),
        reason: 'on fresh entry the chip still says why it cannot answer',
      );
    });

    test('a trig value its function cannot answer, typed and never '
        'answered, is not let out through a tap: every key that would close '
        'the edit says why and the chip stays open (Section 5.4 "Tangent '
        'can\'t answer that"; rule 4.8)', () {
      const refused = TapeRefused(TapeRefusal.trigCannotAnswer);

      final tangent = press(const Tape(), '[TAN] 9 0 tap:0');
      expect(tangent.pressEquals(), refused);
      expect(texts(tangent), ['Tangent90']);
      expect(tangent.editing!.index, 0);

      final arccosine = press(const Tape(), '[ACOS] 4 5 tap:0');
      expect(arccosine.tapChip(0), refused);
      expect(pressOnce(arccosine, '×'), refused);
      expect(press(arccosine, '5 3').pressEquals(), refused);
      expect(texts(arccosine), ['Arccosine45']);

      final arcsine = press(const Tape(), '[ASIN] 2 tap:0');
      expect(arcsine.tapChip(0), refused);
      expect(pressOnce(arcsine, '[Width]'), refused);
      expect(arcsine.editing!.index, 0);

      expect(
        press(const Tape(), '[ASIN] 0 . 5 tap:0 ⌫ ⌫ ⌫ 2').pressEquals(),
        refused,
        reason: 'opened while it could answer, edited to a value it cannot',
      );
      expect(
        press(
          const Tape(),
          '[ASIN] 0 . 5 tap:0 tap:0 tap:0 ⌫ ⌫ ⌫ 2',
        ).tapChip(0),
        refused,
        reason: 'a last chip has no step after it whose answer could be named',
      );
    });

    test('an undefined trig value in an edit is refused when a named value '
        'follows it, since Width does not use its answer: [ASIN] 0 . 5 '
        '[Width] 1 0 ft, a tap on Arcsine, ⌫ ⌫ ⌫ 2, then = or a second tap '
        'says Arcsine can\'t answer that and the chip stays open (R8, review '
        'of 16 December; Section 5.4, rule 4.8)', () {
      const refused = TapeRefused(TapeRefusal.trigCannotAnswer);
      final typed = press(const Tape(), '[ASIN] 0 . 5 [Width] 1 0 ft');
      expect(texts(typed), ['Arcsine0.5', 'Width10ft']);

      final edited = press(typed, 'tap:0 ⌫ ⌫ ⌫ 2');
      expect(texts(edited), ['Arcsine2', 'Width10ft']);
      expect(edited.pressEquals(), refused);
      expect(edited.tapChip(0), refused);
      expect(
        edited.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 0),
      );
    });

    test('an undefined trig value in an edit still closes when the Calc '
        'right after it uses its answer, so the Calc can be removed and '
        'named (R8; decision tree row 274)', () {
      final edited = press(const Tape(), '2 × [ASIN] 0 . 5 = tap:1 ⌫ ⌫ ⌫ 2');
      expect(
        edited.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 1),
      );
      expect(edited.tapChip(1), isA<TapeChanged>());
    });

    test('a digit typed into a reopened chip that ends in an inch fraction '
        'is refused, the refusal names the digit, and the edit stays open, '
        'where on fresh entry it starts a chip of its own (rule 4.8, rule '
        '4.5; decision tree rows 84 and 642)', () {
      const refused = TapeDigitRefused('5');

      final first = press(const Tape(), '3 / 4 in + 1 tap:0');
      expect(first.typeDigit('5'), refused);
      expect(texts(first), ['3/4in', '+1']);
      expect(
        first.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 0),
      );

      final second = press(const Tape(), '4 × 3 / 4 in tap:1');
      expect(second.typeDigit('5'), refused);
      expect(texts(second), ['4', '×3/4in']);
      expect(
        second.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 1),
      );

      final compound = press(const Tape(), '2 ft 3 / 4 in × 3 tap:0');
      expect(compound.typeDigit('1'), const TapeDigitRefused('1'));
      expect(
        texts(compound)[0],
        texts(press(const Tape(), '2 ft 3 / 4 in'))[0],
      );
      expect(
        compound.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 0),
      );

      expect(
        texts(press(const Tape(), '3 / 4 in 5')),
        ['3/4in', '5'],
        reason: 'on fresh entry a digit after the fraction starts its own chip',
      );
    });

    test('= that closes an edit of a tape with no result and nothing to '
        'compute says so, and over a result or a sum it does not (rule 4.8; '
        'decision tree row 644)', () {
      expect(
        press(const Tape(), '1 2 ft tap:0').pressEquals(),
        TapeChanged(
          press(const Tape(), '1 2 ft tap:0 tap:0'),
          notice: TapeNotice.entryClosedNothingToCompute,
        ),
      );
      expect(
        press(const Tape(), '5 + 3 = tap:0').pressEquals(),
        TapeChanged(press(const Tape(), '5 + 3 = tap:0 tap:0')),
      );
      expect(
        press(const Tape(), '5 + 3 tap:0').pressEquals(),
        TapeChanged(press(const Tape(), '5 + 3 =')),
      );
    });

    test('⌫ on an emptied middle step takes the step and its operator and '
        'opens no other chip (rule 4.8; decision tree row 643)', () {
      final tape = press(const Tape(), '1 2 ft + 5 ft + 3 ft tap:1 ⌫ ⌫ ⌫');

      expect(texts(tape), ['12ft', '+3ft']);
      expect(tape.active, isNull);
      expect(tape, press(const Tape(), '1 2 ft + 3 ft tap:1 tap:1'));
    });

    test('two refusals of different digits are different outcomes', () {
      expect(const TapeDigitRefused('5'), const TapeDigitRefused('5'));
      expect(const TapeDigitRefused('5'), isNot(const TapeDigitRefused('6')));
    });

    test('⌫ on the emptied first chip of a chain is refused and the empty '
        'chip stays, since a tape never starts with an operator; a value '
        'typed into it fills it (N1; rule 4.8 "Deleting the first value of '
        'a chain")', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final emptied = press(const Tape(), '1 2 ft + 5 ft = tap:0 ⌫ ⌫ ⌫');
      expect(texts(emptied), ['', '+5ft', 'Calc17ft 0in']);
      expect(emptied.backspace(), refused);
      expect(emptied.backspace(), refused, reason: 'and again');
      expect(texts(press(emptied, '1 2 ft')), ['12ft', '+5ft', 'Calc17ft 0in']);
      final named = press(lengthWidthArea(), 'tap:0 ⌫ ⌫ ⌫');
      expect(texts(press(named, '3 0 ft tap:0'))[0], 'Length30ft');
      expect(
        texts(press(named, '⌫')).first,
        startsWith('Width'),
        reason:
            'Width follows with no operator, so the emptied Length goes '
            '(N5)',
      );
      final alone = press(const Tape(), '1 2 ft tap:0 ⌫ ⌫ ⌫ ⌫');
      expect(alone.isEmpty, isTrue, reason: 'nothing follows, so it goes');
    });

    test('⌫ on the emptied first chip in front of the error chip of a ÷ 0 '
        'is refused too, so the error chip and the Calc after it are never '
        'left on their own; a value typed into it fills it (rule 4.8 '
        '"Deleting the first value of a chain")', () {
      final chain = press(const Tape(), '5 ÷ 0 = 4 × 2 =');
      expect(texts(chain), ['5', 'divisionByZero', '÷4', '×2', 'Calc2.5']);

      final emptied = press(chain, 'tap:0 ⌫');
      expect(texts(emptied), ['', 'divisionByZero', '÷4', '×2', 'Calc2.5']);
      expect(
        emptied.backspace(),
        const TapeRefused(TapeRefusal.typeANewFirstValue),
      );
      expect(texts(press(emptied, '8')).first, '8');
    });

    test('⌫ on an emptied first value in front of an error chip is refused '
        'at any place, after a Calc or after an error chip, and a value '
        'typed into it fills it (rule 4.8 "Deleting the first value of a '
        'chain")', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final afterCalc = press(const Tape(), '5 + 3 = 9 ÷ 0 = 4 = tap:3 ⌫');
      expect(texts(afterCalc), [
        '5',
        '+3',
        'Calc8',
        '',
        'divisionByZero',
        '÷4',
        'Calc2.25',
      ]);
      expect(afterCalc.backspace(), refused);
      expect(texts(press(afterCalc, '6'))[3], '6');

      final afterError = press(
        const Tape(),
        '7 8 lbs ÷ 1 2 ft = 9 ÷ 0 = 4 = tap:3 ⌫',
      );
      expect(texts(afterError).sublist(2, 5), [
        'dimensionError',
        '',
        'divisionByZero',
      ]);
      expect(afterError.backspace(), refused);

      final withOperator = press(const Tape(), '5 + 3 ÷ 0 = 4 = tap:1 ⌫');
      expect(texts(withOperator).sublist(0, 3), ['5', '+', 'divisionByZero']);
      expect(
        withOperator.backspace(),
        refused,
        reason: 'an emptied chip that carries an operator is kept too',
      );
    });

    test('⌫ on the emptied first value of a later chain is refused when the '
        'chip before it is not a Calc, so the next step never joins the '
        'chain before it (rule 4.8 "Deleting the first value of a chain")', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final plain = press(const Tape(), '5 + 3 / 4 in 4 + 2 tap:2 ⌫');
      expect(texts(plain), ['5', '+3/4in', '', '+2']);
      expect(plain.backspace(), refused);
      expect(texts(press(plain, '6')), ['5', '+3/4in', '6', '+2']);

      final named = press(
        const Tape(),
        '[Length] 2 2 ft [Width] 5 ft + 3 ft tap:1 ⌫ ⌫',
      );
      expect(texts(named), ['Length22ft', 'Width', '+3ft']);
      expect(named.backspace(), refused);
    });

    test('⌫ on the emptied first value of a chain that starts after an error '
        'chip is refused when the next chip carries an operator, as an error '
        'chip is not a Calc to chain off (rule 4.8 "Deleting the first value '
        'of a chain")', () {
      final tape = press(const Tape(), '7 8 lbs ÷ 1 2 ft = 4 + 2 tap:3 ⌫');
      expect(texts(tape), ['78lbs', '÷12ft', 'dimensionError', '', '+2']);

      expect(
        tape.backspace(),
        const TapeRefused(TapeRefusal.typeANewFirstValue),
      );
      expect(texts(press(tape, '6')).sublist(3), ['6', '+2']);
    });

    test('⌫ on the emptied first value of a chain right after a Calc is '
        'refused too, so the next step never joins the old Calc, and an '
        'emptied chip that carries an operator still goes (rule 4.8 '
        '"Deleting the first value of a chain"; Section 7)', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final open = press(const Tape(), '5 + 3 = 4 + 2 tap:3 ⌫');
      expect(texts(open), ['5', '+3', 'Calc8', '', '+2']);
      expect(open.backspace(), refused);
      expect(texts(press(open, '6')), ['5', '+3', 'Calc8', '6', '+2']);

      final landed = press(const Tape(), '5 + 3 = 4 + 2 = tap:3 ⌫');
      expect(texts(landed), ['5', '+3', 'Calc8', '', '+2', 'Calc6']);
      expect(landed.backspace(), refused);
      expect(landed.editing!.index, 3);

      expect(texts(press(const Tape(), '5 + 3 × 2 tap:1 ⌫ ⌫')), ['5', '×2']);
    });

    test('⌫ on the emptied divisor of a ÷ 0 that a tap reopened removes the '
        'error chip and keeps the ÷, as ⌫ ⌫ does with no tap, wherever the '
        '÷ sits (rule 4.12; Section 5 "Division by zero")', () {
      expect(texts(press(const Tape(), '5 ÷ 0 = 4 ⌫ ⌫')), ['5', '÷']);

      final last = press(const Tape(), '5 ÷ 0 = 4 tap:2 ⌫ ⌫');
      expect(texts(last), ['5', '÷']);
      expect(last.editing!.index, 1);
      expect(texts(press(last, '2 =')), ['5', '÷2', 'Calc2.5']);

      final middle = press(const Tape(), '5 ÷ 0 = 4 × 2 tap:2 ⌫ ⌫');
      expect(texts(middle), ['5', '÷', '×2']);
      expect(middle.editing!.index, 1);
      expect(texts(press(middle, '2')), ['5', '÷2', '×2']);
    });

    test('every key that would leave the emptied first value of a chain is '
        'refused with the words ⌫ gets there, not "Finish this value first", '
        'whose body offers the ⌫ that is refused (rule 4.8: "Width, + and '
        'every other refused key on the empty first chip get the same '
        'words"; decision tree row 581)', () {
      const refused = TapeRefused(TapeRefusal.typeANewFirstValue);
      final first = press(const Tape(), '1 2 ft + 5 ft = tap:0 ⌫ ⌫ ⌫');
      expect(texts(first), ['', '+5ft', 'Calc17ft 0in']);
      for (final key in ['+', '[Width]', '=', '[SIN]', 'tap:1', 'tap:0', '⌫']) {
        expect(pressOnce(first, key), refused, reason: key);
      }
      expect(first.editing!.index, 0);

      final later = press(const Tape(), '5 + 3 = 4 + 2 tap:3 ⌫');
      for (final key in ['=', '+', 'tap:0']) {
        expect(pressOnce(later, key), refused, reason: 'later chain, $key');
      }
    });

    test('= during an edit finishes the edit and lands the Calc when the '
        'tape has no result yet (N3; rule 4.8)', () {
      final tape = press(const Tape(), '1 8 ft × 4 ft tap:0');
      expect(
        tape.editing,
        isA<({int index, ValueChip chip})>().having((e) => e.index, 'index', 0),
      );
      final landed = changed(tape.pressEquals());
      expect(texts(landed), ['18ft', '×4ft', 'Calc72ft²']);
      expect(landed.active, isNull);
      final named = press(const Tape(), '[Length] 1 2 ft [Width] 5 ft tap:0');
      final sealed = changed(named.pressEquals());
      expect(texts(sealed), ['Length12ft', 'Width5ft']);
      expect(
        sealed.active,
        isNull,
        reason: 'nothing to compute, so = only seals',
      );
    });

    test('= during an edit over a result finishes the edit and lands nothing '
        'new (rule 4.8: "the equals key reads Update")', () {
      final tape = press(const Tape(), '5 + 3 = × 2 tap:1 ⌫ 4');
      expect(tape.editing, isNotNull);

      final updated = changed(tape.pressEquals());
      expect(texts(updated), ['5', '+4', 'Calc9', '×2']);
      expect(updated.editing, isNull);
      expect(updated.active, isNull);
    });

    test('= during an edit in a later chain lands nothing new while an older '
        'chain\'s Calc is on the tape, as the tape has a result (rule 4.8: '
        '"a press finishes the edit and lands nothing new"; decision tree row '
        '551)', () {
      final tape = press(const Tape(), '5 + 3 = × 2 tap:3 5');
      expect(tape.editing, isNotNull);

      final updated = changed(tape.pressEquals());
      expect(texts(updated), ['5', '+3', 'Calc8', '×25']);
      expect(updated.editing, isNull);
    });

    test('a unit key on an emptied edit says type a number first, not units '
        'apply while typing (N4; Section 5.1; decision tree row 162)', () {
      final emptied = press(const Tape(), '1 2 ft + 5 ft = tap:0 ⌫ ⌫ ⌫');
      expect(
        unit(emptied, Unit.foot),
        const TapeRefused(TapeRefusal.typeANumberFirst),
      );
    });

    test('digits typed into a reopened compound append to it, and the '
        'result after it stands as it was until the value reads (S65)', () {
      final tape = press(changed(lengthWidthArea().tapChip(1)), '7 8');

      expect(texts(tape), ['Length22ft', 'Width18ft 8in 78', 'Area410.67ft²']);
      expect(tape.editing!.index, 1);
    });

    test('a unit that cannot continue the compound is refused in place, '
        'never split into a new chip (S65: "Can\'t append yards here")', () {
      final tape = press(changed(lengthWidthArea().tapChip(1)), '7 8');

      expect(
        pressOnce(tape, 'yd'),
        const TapeEntryRefused(EntryRefusal.cannotAppendUnit),
      );
      expect(texts(tape), hasLength(3));
    });

    test('a saved tape whose lone bracket of yards was Too large, from before '
        'yards stayed yards, gets its Calc back as soon as the edited bracket '
        'closes, spelled as = lands it', () {
      final saved = Tape(
        chips: [
          press(const Tape(), '( 9 9 9 9 9 9 9 yd =').chips.first,
          const ErrorChip(CalculationError.outOfRange, replacesAResult: true),
        ],
      );
      expect(texts(saved), ['(9999999yd)', 'outOfRange']);

      expect(texts(press(saved, 'tap:0 ⌫ ⌫ yd (')), [
        '(999999yd)',
        'Calc999,999yd',
      ]);
      expect(texts(press(saved, 'tap:0 ⌫ ⌫ ft (')), [
        '(999999ft)',
        'Calc999999ft 0in',
      ]);
    });

    test('CA-1444: a yard factor reopened and changed to feet turns the '
        'Calc after it from 6yd² to 18ft², and back to yards it reads 15yd² '
        '(Q54)', () {
      final yardArea = press(const Tape(), '3 yd × 2 yd =');
      expect(texts(yardArea), ['3yd', '×2yd', 'Calc6yd²']);

      expect(texts(press(yardArea, 'tap:1 ⌫ ft tap:1')), [
        '3yd',
        '×2ft',
        'Calc18ft²',
      ]);
      expect(texts(press(yardArea, 'tap:1 ⌫ ⌫ 5 yd tap:1')), [
        '3yd',
        '×5yd',
        'Calc15yd²',
      ]);
    });

    test('tapping the reopened chip again finishes the edit: nothing '
        'changed, nothing recomputed (S66)', () {
      final tape = press(lengthWidthArea(), 'tap:1 tap:1');

      expect(texts(tape), ['Length22ft', 'Width18ft 8in', 'Area410.67ft²']);
      expect(tape.editing, isNull);
      expect(tape.active, isNull);
    });

    test('a tap on a chip whose value is broken keeps the edit open and '
        'says why; the unit then lets the tap close it (S66)', () {
      final open = press(lengthWidthArea(), 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫ 5');

      expect(
        pressOnce(open, 'tap:1'),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
      expect(open.editing!.index, 1);

      final closed = press(open, 'ft tap:1');
      expect(texts(closed)[1], 'Width5ft');
      expect(closed.active, isNull);
    });

    test(
      'no exit key abandons a broken edit: a function key, an operator '
      'and a tap on another chip are refused and nothing is removed (S67)',
      () {
        final tape = press(lengthWidthArea(), 'tap:1 5');

        for (final key in ['[Height]', '+', 'tap:0', '=', '[SIN]']) {
          expect(
            pressOnce(tape, key),
            const TapeRefused(TapeRefusal.finishThisValueFirst),
            reason: key,
          );
        }
        expect(
          tape.openNewBracket(),
          const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
          reason: '( has its own reason inside an edit (B3)',
        );
        expect(texts(tape), ['Length22ft', 'Width18ft 8in 5', 'Area410.67ft²']);
        expect(tape.editing!.index, 1);
      },
    );

    test('once the value reads the same key exits: the chip seals, the '
        'result stands and the new chip opens at the end (S67)', () {
      final tape = press(lengthWidthArea(), 'tap:1 5 ⌫ [Height]');

      expect(texts(tape), [
        'Length22ft',
        'Width18ft 8in',
        'Area410.67ft²',
        'Height',
      ]);
      expect(tape.editing, isNull);
      expect(tape.active!.key, 'Height');
    });

    test('a tap on a chip drops the empty chip a key had opened, and an '
        'emptied edit cannot be left (S67: "The value is empty")', () {
      var tape = press(lengthWidthArea(), '[Height] tap:1');
      expect(texts(tape), ['Length22ft', 'Width18ft 8in', 'Area410.67ft²']);
      expect(tape.editing!.index, 1);

      tape = press(tape, '⌫ ⌫ ⌫ ⌫ ⌫');
      expect(
        pressOnce(tape, '[Height]'),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );

      tape = press(tape, '2 0 ft [Height]');
      expect(texts(tape)[1], 'Width20ft');
      expect(tape.active!.key, 'Height');
    });

    test('a weight unit under a dimension key is refused mid-edit and the '
        'typed number survives; the length unit finishes it (S69)', () {
      final open = press(lengthWidthArea(), 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫ 5');

      expect(
        pressOnce(open, 'lbs'),
        const TapeEntryRefused(EntryRefusal.needsLength),
      );
      expect(texts(open)[1], 'Width5');

      final closed = press(open, 'ft tap:1');
      expect(texts(closed)[1], 'Width5ft');
      expect(closed.active, isNull);
    });

    test('= seals an edit with no second result, and is refused on a broken '
        'one like every other exit (S82)', () {
      final tape = press(const Tape(), '1 8 ft × 4 ft = tap:0');
      expect(tape.editing!.index, 0);

      final sealed = tape.pressEquals();
      expect(sealed, isA<TapeChanged>());
      expect((sealed as TapeChanged).notice, isNull);
      expect(sealed.tape.active, isNull);
      expect(texts(sealed.tape), ['18ft', '×4ft', 'Calc72ft²']);

      expect(
        press(tape, '8').pressEquals(),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
    });

    test('⌫ on an emptied edit deletes the chip', () {
      final tape = press(lengthWidthArea(), 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫ ⌫');

      expect(texts(tape)[0], 'Length22ft');
      expect(tape.chips.whereType<ValueChip>(), hasLength(1));
      expect(tape.active, isNull);
      expect(tape.editing, isNull);
    });

    test('⌫ while a chip before a closed bracket is edited steps through the '
        'chip, and does not reopen the bracket', () {
      final tape = press(const Tape(), '2 + ( 3 × 4 ( tap:0 ⌫');

      expect(texts(tape), ['', '+(3×4)']);
      expect(tape.editing!.index, 0);
      expect(tape.openBracket, isNull);
    });

    test('tapping another chip while the edited one reads seals it and '
        'reopens the other', () {
      final tape = press(lengthWidthArea(), 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫ 2 0 ft tap:0');

      expect(texts(tape).sublist(0, 2), ['Length22ft', 'Width20ft']);
      expect(tape.editing!.index, 0);
      expect((tape.chips[1] as ValueChip).isActive, isFalse);
    });

    test('an operator after a readable edit seals it and chains off the end '
        'of the tape', () {
      final tape = press(lengthWidthArea(), 'tap:1 +');

      expect(texts(tape), [
        'Length22ft',
        'Width18ft 8in',
        'Area410.67ft²',
        '+',
      ]);
      expect(tape.editing, isNull);
      expect(tape.active!.operator, Operator.add);
    });

    test('digits and a unit typed into a chip edited before a closed bracket '
        'go into the chip; the bracket at the end refuses them only with no '
        'edit open', () {
      final closed = press(const Tape(), '2 × ( 3 + 4 (');
      expect(
        closed.typeDigit('5'),
        const TapeRefused(TapeRefusal.addAnOperatorFirst),
      );
      expect(
        unit(closed, Unit.foot),
        const TapeRefused(TapeRefusal.groupCannotTakeUnit),
      );

      final edited = press(closed, 'tap:0 5 ft');

      expect(texts(edited), ['25ft', '×(3+4)']);
      expect(edited.editing!.index, 0);
    });

    test('a recalled angle reopened by a tap takes no digit, since it has no '
        'end to start a new chip at; ⌫ retypes it', () {
      const angle = RememberedAngle(
        entry: EntryBuffer([Token(digits: '38')]),
        value: Angle(38),
      );
      final recalled = changed(press(const Tape(), '[Pitch]').recall(angle));
      final tape = press(recalled, '[Length] 2 ft tap:0');

      expect(
        tape.typeDigit('5'),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      expect(texts(press(tape, '⌫ 3 0')), ['Pitch30', 'Length2ft']);
    });

    test('a chip that carries an operator keeps it through ⌫, a retype and '
        'the seal', () {
      final tape = press(const Tape(), '1 8 ft × 4 ft = tap:1 ⌫ ⌫ 5 ft tap:1');

      expect(texts(tape).sublist(0, 2), ['18ft', '×5ft']);
      expect((tape.chips[1] as ValueChip).operator, Operator.multiply);
      expect(tape.editing, isNull);
    });

    test('the strip\'s answer is kept out of an emptied edit, as every exit '
        'is, instead of dropping the chip', () {
      final area = lengthWidthArea();
      final areaValue = (area.chips[2] as ResultChip).value;
      final emptied = press(area, 'tap:1 ⌫ ⌫ ⌫ ⌫ ⌫');

      expect(
        emptied.landAnswer('Area', areaValue),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
      expect(texts(emptied)[1], 'Width');
    });

    test('a tap on an empty tape is refused like a place off the tape', () {
      expect(
        const Tape().tapChip(0),
        const TapeRefused(TapeRefusal.chipCannotBeEdited),
      );
    });

    test('a tap on the chip being typed opens it for edit with its value '
        'in the buffer, so the next digit goes on with it and never starts '
        'a chip of its own; a second tap finishes the edit (rule 4.8)', () {
      final tapped = press(const Tape(), '5 + 3 tap:1');
      expect(texts(tapped), ['5', '+3']);
      expect(tapped.editing!.index, 1);
      expect(tapped.active, same(tapped.chips[1]));
      expect(texts(press(tapped, '4')), ['5', '+34']);
      expect(texts(press(tapped, '4 =')), ['5', '+34', 'Calc39']);

      final cleared = press(const Tape(), '1 2 ft + 5 ft tap:1 ⌫ ⌫');
      expect(texts(cleared), ['12ft', '+']);
      expect(cleared.editing!.index, 1, reason: '⌫ empties it and it stays');

      final named = press(const Tape(), '[Length] 2 2 ft tap:0');
      expect(texts(named), ['Length22ft']);
      expect(named.editing!.index, 0);
      final sealed = press(named, 'tap:0');
      expect(texts(sealed), ['Length22ft']);
      expect(sealed.active, isNull);
      expect(sealed.editing, isNull);

      final compound = press(const Tape(), '1 8 ft 8 in tap:0 5');
      expect(texts(compound), ['18ft 8in 5']);
      expect(
        unit(compound, Unit.inch),
        const TapeEntryRefused(EntryRefusal.cannotAppendUnit),
        reason:
            'the digit goes on with the value and a unit that cannot '
            'continue it is refused in place, so 18ft 8in never drops out '
            'of the Calc behind a chip of its own',
      );
    });

    test('a tap on an empty chip a key opened is refused, since it has no '
        'value to edit', () {
      final opened = press(const Tape(), '[Length]');

      expect(
        opened.tapChip(0),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
      expect(opened.editing, isNull);
    });

    test('a result, an error chip and a place off the tape are not edited by '
        'a tap', () {
      final tape = press(const Tape(), '2 + ( 3 ( × 4 =');
      expect(texts(tape), ['2', '+(3)', '×4', 'Calc20']);

      for (final index in [3, 4, -1]) {
        expect(
          tape.tapChip(index),
          const TapeRefused(TapeRefusal.chipCannotBeEdited),
          reason: 'index $index',
        );
      }
      final error = press(const Tape(), '7 8 lbs ÷ 1 2 ft =');
      expect(
        error.tapChip(2),
        const TapeRefused(TapeRefusal.chipCannotBeEdited),
      );
    });

    test('( inside a chip edit is refused with its own reason, on a filled '
        'and on an emptied edit, and the edit stays open with its value (B3; '
        'product decision of 13 November 2026)', () {
      const refused = TapeRefused(TapeRefusal.noBracketInsideAnEdit);
      final filled = press(const Tape(), '2 + 3 × 4 = tap:1');
      expect(filled.openNewBracket(), refused);
      expect(filled.editing, isNotNull);
      expect(filled.editing!.index, 1);
      expect(texts(filled), ['2', '+3', '×4', 'Calc20']);
      final emptied = press(filled, '⌫');
      expect(emptied.openNewBracket(), refused);
      expect(texts(emptied), ['2', '+', '×4', 'Calc20']);
      expect(emptied.editing, isNotNull);
      expect(emptied.editing!.index, 1);
    });

    test('a chip tapped while ÷ waits for its divisor is refused with "Type '
        'a divisor first", and so is an operator key on the empty divisor '
        'of a reopened ÷ chip; the ÷ stays (B4; product decisions of 13 and '
        '14 November 2026)', () {
      const refused = TapeRefused(TapeRefusal.typeADivisorFirst);
      final repaired = press(const Tape(), '5 ÷ 0 =');
      expect(repaired.tapChip(0), refused);
      final waiting = press(const Tape(), '1 0 ÷');
      expect(waiting.tapChip(0), refused);
      expect(texts(waiting), ['10', '÷']);
      final edited = press(const Tape(), '1 0 ÷ 4 = tap:1 ⌫');
      expect(edited.editing, isNotNull);
      expect(edited.editing!.index, 1);
      expect(edited.pressOperator(Operator.add), refused);
      expect(texts(edited), ['10', '÷', 'Calc2.5']);
      expect(
        press(const Tape(), '1 8 ft +').tapChip(0),
        isA<TapeChanged>(),
        reason: 'only ÷ refuses the tap (decision tree rows 554 and 611)',
      );
    });

    test('on a Metric phone the Read-as pill is not offered while an edit '
        'is open', () {
      final alone = press(metric, '[Pitch] 6');
      expect(alone.readAsOffer, isNotNull);

      final editing = press(alone, '[Length] 2 ft tap:0');
      expect(editing.editing!.index, 0);
      expect(editing.readAsOffer, isNull);
    });

    test('while a bracket is open every other chip waits, so a tap is '
        'refused until it closes', () {
      final tape = press(const Tape(), '2 + ( 3');

      expect(
        tape.tapChip(0),
        const TapeRefused(TapeRefusal.chipCannotBeEdited),
      );
    });

    test('= after an edited trig value with no answer is refused with '
        '"Tangent can\'t answer that" on a tape with no Calc, and the chip '
        'stays open (R9, review of 18 December, nit 3; rule 4.12)', () {
      const refused = TapeRefused(TapeRefusal.trigCannotAnswer);
      final tangent = press(const Tape(), '[TAN] 4 5 + 1 tap:0 ⌫ ⌫ 9 0');
      expect(tangent.pressEquals(), refused);
      expect(tangent.editing!.index, 0);
      final arcsine = press(const Tape(), '[ASIN] 0 . 5 × 2 tap:0 ⌫ ⌫ ⌫ 2');
      expect(arcsine.pressEquals(), refused);
      expect(arcsine.editing!.index, 0);
      expect(
        texts(press(const Tape(), '[TAN] 4 5 + 1 tap:0 ⌫ ⌫ 3 0 =')).last,
        startsWith('Calc'),
        reason: 'a value the function answers still lands the Calc',
      );
    });

    test('⌫ on an emptied last step removes the Calc that came after it '
        '(R9, nit 4)', () {
      final emptied = press(const Tape(), '5 + 3 = × 3 = tap:3 ⌫');
      expect(texts(emptied), ['5', '+3', 'Calc8', '×', 'Calc24']);
      expect(texts(press(emptied, '⌫')), ['5', '+3', 'Calc8']);
      final removed = press(const Tape(), '5 + 3 = × 3 = tap:3 ⌫').backspace();
      expect((removed as TapeChanged).removed, ['Calc']);
      expect(
        texts(press(const Tape(), '5 + 3 = × 3 = tap:1 ⌫ ⌫')),
        ['5', '×3'],
        reason:
            'the results after a step in the middle are worked out again, '
            'and go when nothing is left to compute (#880)',
      );
    });

    test('a digit right after the second tap goes on the chip the tap '
        'closed: 5 + 3, a tap on +3 twice, 4 reads 5 | +34, = is Calc 39 '
        'and ⌫ takes the 4 back (R9, nit 1)', () {
      final closed = press(const Tape(), '5 + 3 tap:1 tap:1');
      expect(closed.active, isNull);
      final typed = press(closed, '4');
      expect(texts(typed), ['5', '+34']);
      expect(texts(press(typed, '=')), ['5', '+34', 'Calc39']);
      expect(texts(press(typed, '⌫')), ['5', '+3']);
      expect(
        texts(press(const Tape(), '3 / 4 in tap:0 tap:0 5')),
        ['3/4in', '5'],
        reason: 'a value that ends in an inch fraction still starts a chip',
      );
    });

    test('a tap on another chip does not leave an emptied last step, which '
        'is an open edit and no waiting operator (R9, nit 2; Section 5.5)', () {
      final emptied = press(const Tape(), '1 2 ft + 5 ft tap:1 ⌫ ⌫');
      expect(
        emptied.tapChip(0),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
    });
  });
}
