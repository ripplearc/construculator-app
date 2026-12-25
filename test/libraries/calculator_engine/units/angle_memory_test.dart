import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    'COS' => tape.pressTrigKey(TrigFunction.cosine),
    'TAN' => tape.pressTrigKey(TrigFunction.tangent),
    'ASIN' => tape.pressTrigKey(TrigFunction.arcsine),
    'ACOS' => tape.pressTrigKey(TrigFunction.arccosine),
    'ATAN' => tape.pressTrigKey(TrigFunction.arctangent),
    'ft' => tape.pressUnit(Unit.foot),
    'in' => tape.pressUnit(Unit.inch),
    'mm' => tape.pressUnit(Unit.millimetre),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '×' => tape.pressOperator(Operator.multiply),
    '+' => tape.pressOperator(Operator.add),
    '−' => tape.pressOperator(Operator.subtract),
    '÷' => tape.pressOperator(Operator.divide),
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

  ValueChip activeOf(Tape tape) {
    final chip = tape.active;
    if (chip == null) throw StateError('no active chip on ${tape.chips}');
    return chip;
  }

  // Lands the answer a prefix trig chip offers, as = does for the caller.
  Tape landed(Tape tape) {
    final answer = tape.trigAnswer;
    if (answer == null) throw StateError('no trig answer on ${tape.chips}');
    return tape.append(ResultChip(key: answer.key, value: answer.value));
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

  RememberedAngle? newest(AngleMemory memory, String key) =>
      memory.offeredFor(key, rowHasAnswers: true).firstOrNull;

  List<String> strip(Tape tape) => [
    for (final answer in rules.answersFor(tape.namedValues))
      '${answer.key}: ${formatter.format(answer.value)}',
  ];

  group('AngleMemory (F2b, rule 4.16)', () {
    test('S118: an angle typed under Sine is offered back to Pitch, D:M:S '
        'spelling intact', () {
      final sine = landed(press(const Tape(), 'SIN 3 8 DMS 0 3'));
      expect(texts(sine), ['Sine38°03\'00"', 'Sine 0.616349']);
      final memory = const AngleMemory().filed(
        sine.chips.first as ValueChip,
        parser: parser,
        formatter: formatter,
      );
      final offered = newest(memory, PlainNumberKeys.pitch);
      expect(offered!.entry.text, '38°03\'00"');
      expect(memory.remembered, hasLength(1), reason: 'one chip, never a menu');

      final pitch = changed(press(const Tape(), '[Pitch]').recall(offered));
      expect(texts(pitch), ['Pitch38°03\'00"']);
      expect(
        activeOf(pitch).value(parser),
        const Angle(38 + 3 / 60, spelling: AngleSpelling.degreesMinutesSeconds),
      );
      expect(strip(pitch).first, 'Pitch-degrees: 38.05°');
    });

    test('rule 4.16: an angle answer is filed when it renders and offered '
        'back at full precision', () {
      final roof = press(const Tape(), 'ATAN 1 6 ÷ 1 2 =');
      expect(texts(roof).last, 'Arctangent(16 ÷ 12) 53.13°');
      final answer = (roof.chips.last as ResultChip).value as Angle;
      final memory = const AngleMemory().filedAnswer(
        answer,
        formatter: formatter,
      );
      final offered = newest(memory, PlainNumberKeys.pitch);
      expect(offered!.entry.text, '53.13');

      final pitch = changed(press(const Tape(), '[Pitch]').recall(offered));
      expect(texts(pitch), ['Pitch53.13']);
      expect(activeOf(pitch).value(parser), answer);
      expect(strip(pitch), [
        'Pitch-degrees: 53.13°',
        'Pitch-rise per 12in run: 16in/12in',
        'Pitch-grade: 133.33%',
      ]);
    });

    test('an answer spelled as D:M:S comes back spelled that way', () {
      final angle =
          (press(const Tape(), '1 2 ÷ 2 3 ASIN DMS').chips.last as ResultChip)
                  .value
              as Angle;
      final memory = const AngleMemory().filedAnswer(
        angle,
        formatter: formatter,
      );
      expect(newest(memory, 'Sine')!.entry.text, '31°26\'56"');
      final whole = const AngleMemory().filedAnswer(
        const Angle(30, spelling: AngleSpelling.degreesMinutesSeconds),
        formatter: formatter,
      );
      expect(newest(whole, 'Sine')!.entry.text, '30°00\'00"');
      final big = const AngleMemory().filedAnswer(
        const Angle(1234.5),
        formatter: formatter,
      );
      expect(newest(big, 'Sine')!.entry.text, '1234.50');
    });

    test('a pitch answer is filed in degrees, and a recalled angle is '
        're-filed at its exact value', () {
      final pitch = const AngleMemory().filedAnswer(
        const Angle(53.1301, spelling: AngleSpelling.risePerFoot),
        formatter: formatter,
      );
      final offered = newest(pitch, PlainNumberKeys.pitch)!;
      expect(offered.entry.text, '53.13');
      expect(offered.value, const Angle(53.1301));
      final grade = const AngleMemory().filedAnswer(
        const Angle(4, spelling: AngleSpelling.grade),
        formatter: formatter,
      );
      expect(newest(grade, 'Sine')!.entry.text, '4.00');

      final recalled = activeOf(
        changed(press(const Tape(), '[Pitch]').recall(offered)),
      );
      expect(recalled.typedAngle, const Angle(53.1301));
      expect(
        newest(
          const AngleMemory().filed(
            recalled,
            parser: parser,
            formatter: formatter,
          ),
          'Sine',
        )!.value,
        const Angle(53.1301),
      );
    });

    test('rule 4.10: the key that seals a recalled angle keeps its exact '
        'value behind the sealed spelling', () {
      const answer = Angle(
        31.448981389379565,
        spelling: AngleSpelling.degreesMinutesSeconds,
      );
      final remembered = newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        'Sine',
      )!;
      expect(remembered.entry.text, '31°26\'56"');
      final sealed = press(
        changed(press(const Tape(), 'SIN').recall(remembered)),
        '+',
      );
      final operand = sealed.chips.first as ValueChip;
      expect(operand.isActive, isFalse);
      expect(operand.entry.text, '31°26\'56"');
      expect(operand.exactValue, answer);

      final open = RememberedAngle(
        entry: const EntryBuffer([Token(digits: '38', minutes: '5')]),
        value: Angle(
          38 + 5 / 60,
          spelling: AngleSpelling.degreesMinutesSeconds,
        ),
      );
      expect(
        open.entry.text,
        '38°5\'00"',
        reason: 'a stored entry from before',
      );
      final closed = press(
        changed(press(const Tape(), 'SIN').recall(open)),
        '+',
      );
      final reclosed = closed.chips.first as ValueChip;
      expect(reclosed.entry.text, '38°05\'00"');
      expect(reclosed.exactValue, open.value);

      final thirty = newest(
        const AngleMemory().filedAnswer(
          const Angle(30, spelling: AngleSpelling.degreesMinutesSeconds),
          formatter: formatter,
        ),
        'Sine',
      )!;
      final reopened = press(
        changed(press(const Tape(), 'SIN').recall(thirty)),
        '+ ⌫',
      );
      expect(activeOf(reopened).entry.text, '30°00\'00"');
      expect(
        activeOf(reopened).exactValue,
        thirty.value,
        reason: 'the padding the seal gave the seconds goes, not the value',
      );
      expect(
        activeOf(changed(reopened.backspace())).entry.isEmpty,
        isTrue,
        reason: 'still a recalled value, so ⌫ removes it whole',
      );

      final cleared = changed(
        changed(press(const Tape(), 'SIN').recall(remembered)).backspace(),
      );
      expect(activeOf(cleared).entry.isEmpty, isTrue);
      expect(
        activeOf(cleared).exactValue,
        isNull,
        reason: '⌫ removes a recalled value whole (rule 4.16)',
      );
      final retyped = press(cleared, '3 1 DMS 2 6 DMS 5 +');
      final digits = retyped.chips.first as ValueChip;
      expect(digits.entry.text, '31°26\'05"');
      expect(digits.exactValue, isNull, reason: 'typed, so worth its digits');
    });

    test('Section 6: a recalled angle under a forward trig key stays the '
        'function\'s operand, so × 10 after it is the sine times ten', () {
      final sine = landed(press(const Tape(), 'SIN 4 5'));
      final memory = const AngleMemory().filed(
        sine.chips.first as ValueChip,
        parser: parser,
        formatter: formatter,
      );
      final remembered = newest(memory, 'Sine')!;
      for (final (key, product) in [
        ('SIN', 'Calc 7.07'),
        ('COS', 'Calc 7.07'),
        ('TAN', 'Calc 10'),
      ]) {
        final recalled = changed(press(const Tape(), key).recall(remembered));
        expect(texts(press(recalled, '× 1 0 =')).last, product, reason: key);
        expect(
          texts(press(recalled, '× 1 0 =')).last,
          texts(press(const Tape(), '$key 4 5 × 1 0 =')).last,
          reason: 'the same as typing $key 45 by hand',
        );
      }
      final thirty = newest(
        const AngleMemory().filedAnswer(const Angle(30), formatter: formatter),
        'Sine',
      )!;
      final sum = changed(press(const Tape(), 'SIN').recall(thirty));
      expect(texts(press(sum, '+ 1 =')).last, 'Calc 1.5');
      final pitch = changed(
        press(const Tape(), '[Pitch]').recall(
          newest(
            const AngleMemory().filedAnswer(
              const Angle(53.1301),
              formatter: formatter,
            ),
            PlainNumberKeys.pitch,
          )!,
        ),
      );
      expect(texts(press(pitch, '× 2 =')).last, 'Calc 106.26°');
    });

    test('a recalled answer computes from its exact value, not from the two '
        'decimals on screen', () {
      final roof = press(const Tape(), 'ATAN 1 6 ÷ 1 2 =');
      final answer = (roof.chips.last as ResultChip).value as Angle;
      final memory = const AngleMemory().filedAnswer(
        answer,
        formatter: formatter,
      );
      for (final (key, name, ratio) in [
        ('SIN', 'Sine', '0.8'),
        ('COS', 'Cosine', '0.6'),
        ('TAN', 'Tangent', '1.333333'),
      ]) {
        final recalled = changed(
          press(const Tape(), key).recall(newest(memory, name)!),
        );
        expect(texts(recalled), ['${name}53.13'], reason: key);
        expect(
          formatter.format(recalled.trigAnswer!.value),
          ratio,
          reason: key,
        );
      }
    });

    test('rule 4.16: a recalled angle is a finished value: no Read-as pill '
        'under any key, and the D:M:S key converts it in place at its exact '
        'value', () {
      const answer = Angle(53.13010235415598);
      final remembered = newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        'Sine',
      )!;
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(sine.readAsOffer, isNull);
      expect(landed(sine).readAsOffer, isNull);
      expect(
        changed(press(const Tape(), '[Pitch]').recall(remembered)).readAsOffer,
        isNull,
      );
      final dms = changed(sine.pressDmsKey());
      expect(activeOf(dms).entry.text, '53°07\'48"');
      expect(
        activeOf(dms).exactValue,
        Angle(answer.degrees, spelling: AngleSpelling.degreesMinutesSeconds),
      );
      expect(dms.readAsOffer, isNull);
      expect(texts(landed(dms)).last, 'Sine 0.8');
      final back = changed(dms.pressDmsKey());
      expect(activeOf(back).entry.text, '53.13');
      expect(activeOf(back).exactValue, answer);
    });

    test('rule 4.16: Pitch refuses a recalled angle of 90° or more at the '
        'tap, takes 89.99°, and a forward trig key takes 90°', () {
      RememberedAngle filed(double degrees) => newest(
        const AngleMemory().filedAnswer(Angle(degrees), formatter: formatter),
        'Sine',
      )!;
      final pitch = press(const Tape(), '[Pitch]');
      expect(
        pitch.recall(filed(90)),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleUnderARightAngle),
      );
      expect(
        pitch.recall(filed(120)),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleUnderARightAngle),
      );
      expect(activeOf(changed(pitch.recall(filed(89.99)))).entry.text, '89.99');
      expect(
        activeOf(
          changed(press(const Tape(), 'SIN').recall(filed(90))),
        ).entry.text,
        '90.00',
      );
    });

    test('rule 4.10: a chip filed while still active is filed as it reads '
        'once sealed, 38 [D:M:S] 5 as 38°05\'00", never as 38°5\'00"', () {
      final typed = activeOf(press(const Tape(), '3 8 DMS 5'));
      expect(typed.entry.text, '38°5\'00"', reason: 'still open');
      final memory = const AngleMemory().filed(
        typed,
        parser: parser,
        formatter: formatter,
      );
      expect(newest(memory, 'Sine')!.entry.text, '38°05\'00"');
      expect(
        newest(memory, 'Sine')!.value,
        Angle(38 + 5 / 60, spelling: AngleSpelling.degreesMinutesSeconds),
      );
      final answer = memory.filedAnswer(
        const Angle(38 + 5 / 60, spelling: AngleSpelling.degreesMinutesSeconds),
        formatter: formatter,
      );
      expect(
        answer.remembered,
        hasLength(1),
        reason:
            'the answer reads the same, 38°05\'00", so it is one entry '
            'though its minutes are spelled 05 and the typed ones 5',
      );
    });

    test('rule 4.16: the drawer keeps the minus sign, a forward trig key '
        'takes the angle, and Pitch refuses it at the tap', () {
      final arcsine = press(const Tape(), '1 − 1 . 5 = ASIN');
      expect(texts(arcsine).last, 'Arcsine -30.00°');
      final answer = (arcsine.chips.last as ResultChip).value as Angle;
      final degrees = const AngleMemory().filedAnswer(
        answer,
        formatter: formatter,
      );
      expect(newest(degrees, 'Sine')!.entry.text, '-30.00');
      final dms = const AngleMemory().filedAnswer(
        answer.spelledAs(AngleSpelling.degreesMinutesSeconds),
        formatter: formatter,
      );
      final remembered = newest(dms, 'Sine')!;
      expect(remembered.entry.text, '-30°00\'00"');
      expect(remembered.entry.tokens.single.value, -30);
      expect(
        remembered.value,
        answer.spelledAs(AngleSpelling.degreesMinutesSeconds),
      );
      final halved = const AngleMemory().filedAnswer(
        const Angle(-30.5, spelling: AngleSpelling.degreesMinutesSeconds),
        formatter: formatter,
      );
      expect(newest(halved, 'Sine')!.entry.text, '-30°30\'00"');
      expect(newest(halved, 'Sine')!.entry.tokens.single.value, -30.5);

      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(texts(sine), ['Sine-30°00\'00"']);
      expect(formatter.format(sine.trigAnswer!.value), '-0.5');
      final pitch = press(const Tape(), '[Pitch]');
      expect(
        pitch.recall(remembered),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleAboveZero),
      );
      expect(
        pitch.recall(
          newest(
            const AngleMemory().filedAnswer(
              const Angle(0),
              formatter: formatter,
            ),
            PlainNumberKeys.pitch,
          )!,
        ),
        const TapeRefused(TapeRefusal.pitchNeedsAnAngleAboveZero),
        reason: 'above 0°, so 0° is refused too',
      );
      expect(
        dms.offeredFor(PlainNumberKeys.pitch, rowHasAnswers: false),
        [remembered],
        reason: 'offered to Pitch, refused at the tap',
      );
    });

    test('Section 1.2: three are offered on an empty row, one beside the '
        'answers of a live row, none to a key that takes no angle', () {
      var memory = const AngleMemory();
      for (final degrees in ['3 0', '4 5', '6 0']) {
        memory = memory.filed(
          activeOf(press(const Tape(), '[Pitch] $degrees')),
          parser: parser,
          formatter: formatter,
        );
      }
      List<String> offered(String key, {required bool rowHasAnswers}) => [
        for (final angle in memory.offeredFor(
          key,
          rowHasAnswers: rowHasAnswers,
        ))
          angle.entry.text,
      ];
      expect(offered(PlainNumberKeys.pitch, rowHasAnswers: false), [
        '60',
        '45',
        '30',
      ]);
      expect(offered('Sine', rowHasAnswers: true), ['60']);
      expect(offered('Arcsine', rowHasAnswers: false), isEmpty);
      expect(offered('Width', rowHasAnswers: false), isEmpty);
    });

    test(
      'rule 4.16: a typed 38°03\'00" and the answer 38.05° rendered as D:M:S '
      'are one entry',
      () {
        final answer = const Angle(
          38.05,
          spelling: AngleSpelling.degreesMinutesSeconds,
        );
        final chip = activeOf(press(const Tape(), '[Pitch] 3 8 DMS 0 3'));
        final memory = const AngleMemory()
            .filed(chip, parser: parser, formatter: formatter)
            .filedAnswer(answer, formatter: formatter);
        expect(memory.remembered, hasLength(1));
        expect(memory.remembered.single.entry.text, '38°03\'00"');
        expect(
          memory.remembered.single.entry.tokens.single,
          isNot(chip.entry.tokens.single),
          reason:
              'the tokens differ (the typed chip has empty seconds, the '
              'answer 00); the text is what makes them one value',
        );
      },
    );

    test('a D:M:S answer is filed as the formatter writes it: rounded to the '
        'second, the degrees never cut', () {
      String filed(double degrees) => newest(
        const AngleMemory().filedAnswer(
          Angle(degrees, spelling: AngleSpelling.degreesMinutesSeconds),
          formatter: formatter,
        ),
        'Sine',
      )!.entry.text;
      expect(filed(38.5), '38°30\'00"');
      expect(filed(59.99999), '60°00\'00"');
      expect(filed(31.4542), '31°27\'15"');
      expect(filed(1234.5), '1234°30\'00"');
      final grade = newest(
        const AngleMemory().filedAnswer(
          const Angle(4, spelling: AngleSpelling.grade),
          formatter: formatter,
        ),
        'Sine',
      )!;
      expect(grade.value, const Angle(4), reason: 'respelled in degrees');
    });

    test('a drawer built from a list keeps the rules: three deep, no two '
        'reading the same, and a copy of the list', () {
      RememberedAngle angle(String digits) => RememberedAngle(
        entry: EntryBuffer([Token(digits: digits)]),
        value: Angle(double.parse(digits)),
      );
      final source = [
        angle('1'),
        angle('2'),
        angle('2'),
        angle('3'),
        angle('4'),
        angle('5'),
      ];
      final memory = AngleMemory.of(source);
      expect(
        [for (final kept in memory.remembered) kept.entry.text],
        ['1', '2', '3'],
      );
      source.clear();
      expect(memory.remembered, hasLength(3));
      expect(() => memory.remembered.add(angle('9')), throwsUnsupportedError);
    });

    test('inverse trig keys never offer an angle, nor does a length key', () {
      final memory = const AngleMemory().filedAnswer(
        const Angle(53.13),
        formatter: formatter,
      );
      expect(newest(memory, 'Arcsine'), isNull);
      expect(newest(memory, 'Arctangent'), isNull);
      expect(newest(memory, 'Width'), isNull);
      expect(newest(memory, 'Sine'), isNotNull);
      expect(newest(memory, 'Cosine'), isNotNull);
      expect(newest(memory, 'Tangent'), isNotNull);
      expect(newest(const AngleMemory(), PlainNumberKeys.pitch), isNull);
    });

    test('a count, a grade, a length and a ratio are not angles and are '
        'not filed', () {
      const memory = AngleMemory();
      for (final keys in [
        '6',
        '[Sides] 6',
        '[Slope] 7',
        '[Width] 8 ft',
        'ASIN 0 . 5',
      ]) {
        final chip = activeOf(press(const Tape(), keys));
        expect(
          memory.filed(chip, parser: parser, formatter: formatter),
          memory,
          reason: keys,
        );
        expect(chip.typedAngle, isNull, reason: keys);
      }
      expect(
        activeOf(press(const Tape(), '[Pitch] 3 0')).typedAngle,
        const Angle(30),
      );
      expect(
        activeOf(press(const Tape(), '3 8 . 3 0 .')).typedAngle,
        const Angle(38.5, spelling: AngleSpelling.degreesMinutesSeconds),
      );
    });

    test('newest first, three deep, no duplicates; re-filing moves a value '
        'to the front', () {
      var memory = const AngleMemory();
      for (final degrees in ['3 0', '4 5', '6 0', '7 5']) {
        memory = memory.filed(
          activeOf(press(const Tape(), '[Pitch] $degrees')),
          parser: parser,
          formatter: formatter,
        );
      }
      expect(
        [for (final angle in memory.remembered) angle.entry.text],
        ['75', '60', '45'],
      );
      expect(newest(memory, PlainNumberKeys.pitch)!.entry.text, '75');
      memory = memory.filed(
        activeOf(press(const Tape(), '[Pitch] 4 5')),
        parser: parser,
        formatter: formatter,
      );
      expect(
        [for (final angle in memory.remembered) angle.entry.text],
        ['45', '75', '60'],
      );
      memory = memory.filed(
        activeOf(press(const Tape(), '[Pitch] 4 5')),
        parser: parser,
        formatter: formatter,
      );
      expect(memory.remembered, hasLength(3));
      var two = const AngleMemory();
      for (final degrees in ['3 0', '4 5', '3 0']) {
        two = two.filed(
          activeOf(press(const Tape(), '[Pitch] $degrees')),
          parser: parser,
          formatter: formatter,
        );
      }
      expect(
        [for (final angle in two.remembered) angle.entry.text],
        ['30', '45'],
        reason: 'a value enters the drawer once',
      );
      expect(
        memory.filedAnswer(const Angle(45), formatter: formatter).remembered,
        hasLength(3),
        reason: 'an answer that spells like a typed value is the same value',
      );
    });

    group('rule 4.16: two spellings of one angle are one entry, and the '
        'newest spelling is kept (CA-1368)', () {
      List<String> entries(AngleMemory memory) => [
        for (final angle in memory.remembered) angle.entry.text,
      ];

      AngleMemory filedTyped(AngleMemory memory, String keys) => memory.filed(
        activeOf(press(const Tape(), keys)),
        parser: parser,
        formatter: formatter,
      );

      Angle angleAnswer(TrigFunction function, double ratio) {
        final answer = function.answerTo(Scalar(ratio));
        if (answer is Angle) return answer;
        throw StateError('$function has no angle for $ratio');
      }

      test('decision tree row 282: SIN 30 = then 30 [D:M:S] 00 00 = then '
          'Pitch offers one entry, 30°00\'00"', () {
        final memory = filedTyped(
          filedTyped(const AngleMemory(), 'SIN 3 0'),
          '3 0 . 0 0 . 0 0',
        );
        expect(entries(memory), ['30°00\'00"']);
        expect(
          memory.offeredFor(PlainNumberKeys.pitch, rowHasAnswers: false),
          hasLength(1),
        );
        expect(
          memory.remembered.single.value,
          const Angle(30, spelling: AngleSpelling.degreesMinutesSeconds),
          reason: 'the value comes with the newest spelling too',
        );
      });

      test('two entries that read the same are one, whatever the second '
          'is worth: a typed 38.05 and an answer that renders 38.05', () {
        final typed = AngleMemory.of(const [
          RememberedAngle(
            entry: EntryBuffer([Token(digits: '38.05')]),
            value: Angle(38.05),
          ),
        ]);
        final memory = typed.filedAnswer(
          const Angle(38.0523),
          formatter: formatter,
        );
        expect(entries(memory), ['38.05']);
        expect(memory.remembered.single.value, const Angle(38.0523));
      });

      test('the other way round keeps 30, the newer spelling', () {
        final memory = filedTyped(
          filedTyped(const AngleMemory(), '3 0 . 0 0 . 0 0'),
          'SIN 3 0',
        );
        expect(entries(memory), ['30']);
      });

      test('an answer a double computes a hair off 30° is the same entry as '
          'a typed 30°00\'00", in either order', () {
        final arcsine = angleAnswer(TrigFunction.arcsine, 0.5);
        expect(arcsine.degrees, isNot(30), reason: 'the premise');
        expect(arcsine.degrees, closeTo(30, 1e-12));
        final answerFirst = filedTyped(
          const AngleMemory().filedAnswer(arcsine, formatter: formatter),
          '3 0 . 0 0 . 0 0',
        );
        expect(entries(answerFirst), ['30°00\'00"']);
        final typedFirst = filedTyped(
          const AngleMemory(),
          '3 0 . 0 0 . 0 0',
        ).filedAnswer(arcsine, formatter: formatter);
        expect(entries(typedFirst), ['30.00']);
        expect(typedFirst.remembered.single.value, arcsine);
      });

      test('38.05 and 38°03\'00" are one entry; 33.68 and 33°41\'00" are '
          'two, and so are 38.05 and 38°03\'01"', () {
        expect(
          entries(
            filedTyped(
              filedTyped(const AngleMemory(), '[Pitch] 3 8 . 0 5'),
              '3 8 . 0 3 . 0 0',
            ),
          ),
          ['38°03\'00"'],
        );
        expect(
          entries(
            filedTyped(
              filedTyped(const AngleMemory(), '[Pitch] 3 3 . 6 8'),
              '3 3 . 4 1 . 0 0',
            ),
          ),
          ['33°41\'00"', '33.68'],
        );
        expect(
          entries(
            filedTyped(
              filedTyped(const AngleMemory(), '[Pitch] 3 8 . 0 5'),
              '3 8 . 0 3 . 0 1',
            ),
          ),
          ['38°03\'01"', '38.05'],
        );
      });

      test('re-filing the oldest of three in a new spelling moves it to the '
          'front and drops nothing else', () {
        var memory = const AngleMemory();
        for (final degrees in ['3 0', '4 5', '6 0']) {
          memory = filedTyped(memory, '[Pitch] $degrees');
        }
        expect(entries(memory), ['60', '45', '30']);
        memory = filedTyped(memory, '3 0 . 0 0 . 0 0');
        expect(entries(memory), ['30°00\'00"', '60', '45']);
      });

      test('a drawer built from a list holding both spellings keeps the '
          'first one, which is the newest', () {
        final typed = activeOf(press(const Tape(), '3 0 . 0 0 . 0 0'));
        final memory = AngleMemory.of([
          RememberedAngle(entry: typed.entry.sealed, value: typed.typedAngle!),
          const RememberedAngle(
            entry: EntryBuffer([Token(digits: '30')]),
            value: Angle(30),
          ),
          const RememberedAngle(
            entry: EntryBuffer([Token(digits: '45')]),
            value: Angle(45),
          ),
        ]);
        expect(entries(memory), ['30°00\'00"', '45']);
      });

      test('a sign or a full turn makes another angle: 30 and -30 are two, '
          '-30 and -30°00\'00" are one, 0 and 360 are two', () {
        final signed = filedTyped(
          const AngleMemory(),
          '[Pitch] 3 0',
        ).filedAnswer(const Angle(-30), formatter: formatter);
        expect(entries(signed), ['-30.00', '30']);
        final negative = const AngleMemory()
            .filedAnswer(const Angle(-30), formatter: formatter)
            .filedAnswer(
              const Angle(-30, spelling: AngleSpelling.degreesMinutesSeconds),
              formatter: formatter,
            );
        expect(entries(negative), ['-30°00\'00"']);
        final turn = filedTyped(
          filedTyped(const AngleMemory(), '[Pitch] 0'),
          '[Pitch] 3 6 0',
        );
        expect(entries(turn), ['360', '0']);
      });

      test('R1: a typed 30, an answer shown as 30 and a typed 30°00\'00" are '
          'one entry, kept in the newest spelling, whichever order they are '
          'filed in', () {
        final arctangent = angleAnswer(TrigFunction.arctangent, 0.5774);
        expect(
          entries(
            const AngleMemory().filedAnswer(arctangent, formatter: formatter),
          ),
          ['30.00'],
          reason: 'the premise: the answer reads 30.00',
        );
        expect(
          (arctangent.degrees - 30).abs(),
          greaterThan(AngleMemory.sameAngleTolerance),
          reason: 'the premise: the answer is worth more than 30',
        );
        final answerBetween = filedTyped(
          filedTyped(
            const AngleMemory(),
            'SIN 3 0',
          ).filedAnswer(arctangent, formatter: formatter),
          '3 0 . 0 0 . 0 0',
        );
        expect(entries(answerBetween), ['30°00\'00"']);
        expect(
          answerBetween.remembered.single.value,
          const Angle(30, spelling: AngleSpelling.degreesMinutesSeconds),
        );
        final answerFirst = filedTyped(
          filedTyped(
            const AngleMemory().filedAnswer(arctangent, formatter: formatter),
            '3 0 . 0 0 . 0 0',
          ),
          'SIN 3 0',
        );
        expect(entries(answerFirst), ['30']);
      });

      test('R1: an answer a little under 30 that reads 30 and a typed '
          '30°00\'00" are one entry, in either order', () {
        final arctangent = angleAnswer(TrigFunction.arctangent, 0.57735);
        expect(arctangent.degrees, lessThan(30), reason: 'the premise');
        final answerFirst = filedTyped(
          const AngleMemory().filedAnswer(arctangent, formatter: formatter),
          '3 0 . 0 0 . 0 0',
        );
        expect(entries(answerFirst), ['30°00\'00"']);
        final typedFirst = filedTyped(
          const AngleMemory(),
          '3 0 . 0 0 . 0 0',
        ).filedAnswer(arctangent, formatter: formatter);
        expect(entries(typedFirst), ['30.00']);
        expect(typedFirst.remembered.single.value, arctangent);
      });

      test('R1: an answer shown as 38.05 and a typed 38°03\'00" are one '
          'entry, though the answer is worth 38.0523', () {
        final memory = filedTyped(
          const AngleMemory().filedAnswer(
            const Angle(38.0523),
            formatter: formatter,
          ),
          '3 8 . 0 3 . 0 0',
        );
        expect(entries(memory), ['38°03\'00"']);
      });

      test('R1: one answer filed in two spellings that read differently is '
          'one entry: 31.45 and 31°26\'56" are both 31.4489', () {
        final memory = const AngleMemory()
            .filedAnswer(const Angle(31.4489), formatter: formatter)
            .filedAnswer(
              const Angle(
                31.4489,
                spelling: AngleSpelling.degreesMinutesSeconds,
              ),
              formatter: formatter,
            );
        expect(entries(memory), ['31°26\'56"']);
      });

      test('R1: 38.02 and 38°01\'12" are one entry, though a double reads the '
          'second as a hair under 38.02', () {
        final dms = activeOf(press(const Tape(), '3 8 . 0 1 . 1 2'));
        expect(dms.entry.sealed.tokens.single.value, isNot(38.02));
        expect(dms.entry.sealed.tokens.single.value, closeTo(38.02, 1e-12));
        final memory = filedTyped(
          filedTyped(const AngleMemory(), '[Pitch] 3 8 . 0 2'),
          '3 8 . 0 1 . 1 2',
        );
        expect(entries(memory), ['38°01\'12"']);
      });

      test('R1: an entry with no digits reads as the angle it is worth, so it '
          'is not the same entry as a 0 beside it', () {
        final memory = AngleMemory.of(const [
          RememberedAngle(entry: EntryBuffer(), value: Angle(45)),
          RememberedAngle(
            entry: EntryBuffer([Token(digits: '0')]),
            value: Angle(0),
          ),
        ]);
        expect(memory.remembered, hasLength(2));
      });

      test('the D:M:S key on a recalled 30, sealed and filed again, leaves '
          'the one entry 30°00\'00"', () {
        final memory = filedTyped(const AngleMemory(), '[Pitch] 3 0');
        final recalled = changed(
          press(
            const Tape(),
            '[Pitch]',
          ).recall(newest(memory, PlainNumberKeys.pitch)!),
        );
        final respelled = changed(recalled.pressDmsKey());
        expect(activeOf(respelled).entry.text, '30°00\'00"');
        expect(
          entries(
            memory.filed(
              activeOf(respelled),
              parser: parser,
              formatter: formatter,
            ),
          ),
          ['30°00\'00"'],
        );
      });
    });

    group('rule 4.16 (CA-1367): a remembered angle that would read 0 or 90 '
        'shows more digits (product manager, 17 November 2026)', () {
      RememberedAngle filedAnswerOf(Angle answer) => newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        'Sine',
      )!;

      String spelled(double degrees) =>
          filedAnswerOf(Angle(degrees)).entry.text;

      test('from the keys: ASIN 0.00001 files as 0.00057, ACOS 0.00001 as '
          '89.999 and Pitch 9999999 Inch as 89.9999, each over its exact '
          'angle', () {
        final arcsine = press(const Tape(), '0 . 0 0 0 0 1 ASIN');
        final small = (arcsine.chips.last as ResultChip).value as Angle;
        final memory = const AngleMemory().filedAnswer(
          small,
          formatter: formatter,
        );
        expect(newest(memory, 'Sine')!.entry.text, '0.00057');
        expect(newest(memory, 'Sine')!.value, small);
        expect(newest(memory, 'Sine')!.limit, isNull);

        // ACOS x is 90° − ASIN x, so the same key path gives the other end.
        final large = Angle(90 - small.degrees);
        expect(large.degrees, closeTo(89.99943, 1e-5));
        expect(filedAnswerOf(large).entry.text, '89.999');

        final pitch = const AngleMemory().filed(
          activeOf(press(const Tape(), '[Pitch] 9 9 9 9 9 9 9 in')),
          parser: parser,
          formatter: formatter,
        );
        expect(newest(pitch, PlainNumberKeys.pitch)!.entry.text, '89.9999');
        expect(
          newest(pitch, PlainNumberKeys.pitch)!.value.degrees,
          closeTo(89.99993, 1e-5),
        );
      });

      test('one decimal at a time: the fewest that make the angle read as '
          'itself, two to six, none of them a limit, and a negative keeps '
          'its sign', () {
        const cases = [
          (0.004, '0.004'),
          (0.0004, '0.0004'),
          (0.00004, '0.00004'),
          (0.000004, '0.000004'),
          (89.9996, '89.9996'),
          (89.999996, '89.999996'),
          (-0.0001, '-0.0001'),
          (-89.99996, '-89.99996'),
        ];
        for (final (degrees, text) in cases) {
          final filed = filedAnswerOf(Angle(degrees));
          expect(filed.entry.text, text);
          expect(filed.limit, isNull, reason: '$degrees reads as itself');
        }
      });

      test('an angle that still reads 0 or 90 at six decimals keeps that '
          'spelling and names the limit it fell past: "Under 0.000001°" '
          'or "Over 89.999999°"', () {
        final tiny = filedAnswerOf(const Angle(0.0000001));
        expect(tiny.entry.text, '0.00');
        expect(tiny.limit, AngleDrawerLimit.belowSmallest);
        expect(tiny.value, const Angle(0.0000001), reason: 'exact value kept');
        final nearlyRight = filedAnswerOf(const Angle(89.9999999));
        expect(nearlyRight.entry.text, '90.00');
        expect(nearlyRight.limit, AngleDrawerLimit.aboveLargest);
        expect(
          filedAnswerOf(const Angle(-0.0000001)).limit,
          AngleDrawerLimit.belowSmallest,
        );
      });

      test('an angle a billionth of a degree off 0 or 90 is not exact '
          '(review of 19 Nov, nit 4): ASIN 0.00000000001 and ACOS '
          '0.00000000001 name their limits, and as D:M:S its seconds read '
          'it', () {
        Angle answerOf(String keys) =>
            (press(const Tape(), keys).chips.last as ResultChip).value as Angle;
        final arcsine = answerOf('0 . 0 0 0 0 0 0 0 0 0 0 1 ASIN');
        expect(arcsine.degrees, closeTo(5.729577951308232e-10, 1e-22));
        final tiny = filedAnswerOf(arcsine);
        expect(tiny.entry.text, '0.00');
        expect(tiny.limit, AngleDrawerLimit.belowSmallest);

        final arccosine = answerOf('0 . 0 0 0 0 0 0 0 0 0 0 1 ACOS');
        expect(arccosine.degrees, closeTo(89.99999999942705, 1e-12));
        final nearlyRight = filedAnswerOf(arccosine);
        expect(nearlyRight.entry.text, '90.00');
        expect(nearlyRight.limit, AngleDrawerLimit.aboveLargest);

        final asSeconds = filedAnswerOf(
          Angle(arcsine.degrees, spelling: AngleSpelling.degreesMinutesSeconds),
        );
        expect(asSeconds.entry.text, '0°00\'00.000002"');
        expect(asSeconds.limit, isNull);
      });

      test('a negative angle names a limit by its size (review of 19 Nov, '
          'nit 1): ATAN of -1000000000 is -89.999999943° and files as -90.00 '
          'Over 89.999999°', () {
        final negative = filedAnswerOf(const Angle(-89.999999943));
        expect(negative.entry.text, '-90.00');
        expect(negative.limit, AngleDrawerLimit.aboveLargest);
        expect(
          filedAnswerOf(const Angle(90.0000001)).limit,
          AngleDrawerLimit.aboveLargest,
          reason: 'just over 90 is within 0.000001° of it too',
        );
      });

      test('a limit angle and an angle that is exactly 0 or 90 are two '
          'entries, whichever is filed first (review of 19 Nov, nit 5)', () {
        List<String> drawer(List<Angle> answersOldestFirst) {
          var memory = const AngleMemory();
          for (final answer in answersOldestFirst) {
            memory = memory.filedAnswer(answer, formatter: formatter);
          }
          return [
            for (final angle in memory.remembered)
              '${angle.entry.text} ${switch (angle.limit) {
                final limit? => limit.name,
                null => 'exact',
              }}',
          ];
        }

        const asinOfABillionth = Angle(5.729577951308232e-8);
        const acosOfATenBillionth = Angle(89.9999999942704);
        const asinOfAHundredBillionth = Angle(5.729577951308232e-10);
        expect(drawer([asinOfABillionth, const Angle(0)]), [
          '0.00 exact',
          '0.00 belowSmallest',
        ]);
        expect(drawer([const Angle(0), asinOfABillionth]), [
          '0.00 belowSmallest',
          '0.00 exact',
        ]);
        expect(drawer([acosOfATenBillionth, const Angle(90)]), [
          '90.00 exact',
          '90.00 aboveLargest',
        ]);
        expect(
          drawer([const Angle(0), asinOfAHundredBillionth]),
          ['0.00 belowSmallest', '0.00 exact'],
          reason: 'within the drawer\'s billionth of 0, still two angles',
        );
        expect(
          drawer([
            const Angle(0),
            const Angle(0, spelling: AngleSpelling.degreesMinutesSeconds),
          ]),
          ['0°00\'00" exact'],
          reason: 'two spellings of an exact 0 are still one entry',
        );
      });

      test('a limit angle is still one entry with the same angle typed out, '
          'and two limit angles that read alike are one entry', () {
        const tenMillionth = Angle(0.0000001);
        final limit = filedAnswerOf(tenMillionth);
        const typed = RememberedAngle(
          entry: EntryBuffer([Token(digits: '0.0000001')]),
          value: tenMillionth,
        );
        expect(AngleMemory.of([typed, limit]).remembered, [typed]);
        expect(AngleMemory.of([limit, typed]).remembered, [limit]);
        final otherLimit = filedAnswerOf(const Angle(0.0000002));
        expect(AngleMemory.of([otherLimit, limit]).remembered, [otherLimit]);
      });

      test('an angle that is 0 or 90 reads so, with no limit, and a double '
          'a hair off 30 reads 30.00', () {
        for (final exact in [0.0, 90.0, -90.0]) {
          final filed = filedAnswerOf(Angle(exact));
          expect(filed.limit, isNull, reason: '$exact');
          expect(
            filed.entry.text,
            formatter.format(Angle(exact)).replaceFirst('°', ''),
          );
        }
        expect(spelled(29.999999999999996), '30.00');
        expect(spelled(45.123456789), '45.12');
      });

      test('a D:M:S answer keeps its three fields and only the seconds take '
          'the decimals, by the same rule: 0.00001° files as 0°00\'00.04", '
          '89.99999° as 89°59\'59.96"', () {
        String dms(double degrees) => filedAnswerOf(
          Angle(degrees, spelling: AngleSpelling.degreesMinutesSeconds),
        ).entry.text;
        expect(dms(0.00001), '0°00\'00.04"');
        expect(dms(89.99999), '89°59\'59.96"');
        expect(dms(0.000573), '0°00\'02"');
        expect(dms(38.5), '38°30\'00"');
        expect(dms(90), '90°00\'00"');
        final filed = filedAnswerOf(
          const Angle(0.00001, spelling: AngleSpelling.degreesMinutesSeconds),
        );
        expect(filed.entry.tokens.single.value, closeTo(0.0000111, 1e-7));
        expect(filed.limit, isNull);
      });

      test('a recalled limit angle computes from its exact value, and the '
          'spelling the tape converts to is the one a result shows', () {
        final tiny = filedAnswerOf(const Angle(0.0000001));
        final sine = changed(press(const Tape(), 'SIN').recall(tiny));
        expect(activeOf(sine).exactValue, const Angle(0.0000001));
        expect(
          AngleMemory.spelledAnswer(
            const Angle(89.99993),
            formatter: formatter,
          )!.text,
          '89.9999',
        );
        expect(
          AngleMemory.spelledAnswer(
            const Angle(1234.5, spelling: AngleSpelling.degreesMinutesSeconds),
            formatter: formatter,
          )!.text,
          '1234°30\'00"',
          reason: 'the display spelling is read ungrouped, never 1,234°',
        );
        expect(
          AngleMemory.spelledAnswer(
            const Angle(16000),
            formatter: formatter,
          )!.text,
          '16000.00',
        );
      });

      test('drawers compare by the limit too', () {
        const entry = EntryBuffer([Token(digits: '0')]);
        expect(
          const RememberedAngle(
            entry: entry,
            value: Angle(0.0000001),
            limit: AngleDrawerLimit.belowSmallest,
          ),
          isNot(const RememberedAngle(entry: entry, value: Angle(0.0000001))),
        );
      });
    });

    group('rule 4.16: a pitch typed in inches of rise is filed, stored as '
        'the degrees it is worth (CA-1366)', () {
      List<String> entries(AngleMemory memory) => [
        for (final angle in memory.remembered) angle.entry.text,
      ];

      AngleMemory filedTyped(AngleMemory memory, String keys) => memory.filed(
        activeOf(press(const Tape(), keys)),
        parser: parser,
        formatter: formatter,
      );

      test('[Pitch] 6 [Inch] files 26.57 over the exact angle, offered back '
          'to Pitch and the forward trig keys, never to an inverse key', () {
        final memory = filedTyped(const AngleMemory(), '[Pitch] 6 in');
        expect(entries(memory), ['26.57']);
        final remembered = memory.remembered.single;
        expect(remembered.value.spelling, AngleSpelling.degrees);
        expect(remembered.value.degrees, closeTo(26.565051177077994, 1e-12));
        expect(newest(memory, PlainNumberKeys.pitch), remembered);
        expect(newest(memory, 'Sine'), remembered);
        expect(newest(memory, 'Arcsine'), isNull);
      });

      test('a number typed as degrees is still filed as typed: 30.50', () {
        expect(entries(filedTyped(const AngleMemory(), '[Pitch] 3 0 . 5 0')), [
          '30.50',
        ]);
      });

      test('recalled under Pitch it is the exact pitch again, so the Pitch '
          'key reads it as 6in/12in; recalled under Tangent it answers '
          '0.5', () {
        final memory = filedTyped(const AngleMemory(), '[Pitch] 6 in');
        final remembered = newest(memory, PlainNumberKeys.pitch)!;
        final pitch = changed(
          press(const Tape(), '[Pitch]').recall(remembered),
        );
        expect(activeOf(pitch).entry.text, '26.57');
        expect(activeOf(pitch).exactValue, remembered.value);
        expect(
          texts(press(pitch, '[Pitch]')).last,
          'Pitch-rise per 12in run 6in/12in',
        );
        final tangent = changed(press(const Tape(), 'TAN').recall(remembered));
        expect(
          tangent.trigAnswer!.value,
          isA<Scalar>().having((s) => s.value, 'value', closeTo(0.5, 1e-12)),
        );
      });

      test('12in is 45.00, 16in is 53.13, 30in past the roof is 68.20, and a '
          'rise of 0in is 0.00', () {
        expect(entries(filedTyped(const AngleMemory(), '[Pitch] 1 2 in')), [
          '45.00',
        ]);
        expect(entries(filedTyped(const AngleMemory(), '[Pitch] 1 6 in')), [
          '53.13',
        ]);
        expect(entries(filedTyped(const AngleMemory(), '[Pitch] 3 0 in')), [
          '68.20',
        ]);
        expect(entries(filedTyped(const AngleMemory(), '[Pitch] 0 in')), [
          '0.00',
        ]);
      });

      test('every spelling of a rise files: a bare fraction over twelve, a '
          'mixed number, a bare fraction of an inch, a compound, whole '
          'feet and a metric length', () {
        for (final (keys, degrees) in const [
          ('[Pitch] 6 / 1 2', '26.57'),
          ('[Pitch] 6 / 1 2 in', '26.57'),
          ('[Pitch] 6 in 1 / 2 in', '28.44'),
          ('[Pitch] 1 / 2 in', '2.39'),
          ('[Pitch] 1 ft 4 in', '53.13'),
          ('[Pitch] 1 ft', '45.00'),
          ('[Pitch] 1 5 2 . 4 mm', '26.57'),
        ]) {
          expect(entries(filedTyped(const AngleMemory(), keys)), [
            degrees,
          ], reason: keys);
        }
      });

      test('a rise filed when the chip seals and again when its answer '
          'renders is one entry', () {
        final sealed = press(const Tape(), '[Pitch] 6 in +').chips.first;
        final memory = const AngleMemory()
            .filed(sealed as ValueChip, parser: parser, formatter: formatter)
            .filedAnswer(Angle.ofRisePerFoot(6), formatter: formatter);
        expect(entries(memory), ['26.57']);
      });

      test('R1: a rise ending in a fraction after whole inches is filed when '
          'C is pressed on it, as the Inch key would close it: [Pitch] 6 '
          '[Inch] 1 [/] 2 files 28.44', () {
        final active = activeOf(press(const Tape(), '[Pitch] 6 in 1 / 2'));
        expect(active.entry.endsWithFractionAfterWholeInches, isTrue);
        final closed = filedTyped(const AngleMemory(), '[Pitch] 6 in 1 / 2 in');
        final memory = const AngleMemory().filed(
          active,
          parser: parser,
          formatter: formatter,
        );
        expect(entries(memory), ['28.44']);
        expect(memory, closed);
        expect(
          memory.remembered.single.value.degrees,
          closeTo(28.442928624363347, 1e-12),
        );
      });

      test('R1: a fraction after feet still wants its unit, so [Pitch] 6 '
          '[Feet] 1 [/] 2 with C pressed files nothing', () {
        final active = activeOf(press(const Tape(), '[Pitch] 6 ft 1 / 2'));
        expect(active.entry.endsWithFractionAfterWholeInches, isFalse);
        expect(active.filedAngle(parser), isNull);
        expect(
          const AngleMemory().filed(
            active,
            parser: parser,
            formatter: formatter,
          ),
          const AngleMemory(),
        );
      });

      test('R1: the drawer reads a rise as the strip does: Angle.ofRise is '
          'the pitch of that many inches over 12in of run', () {
        const rise = Length(6 * Length.ticksPerInch, unit: Unit.inch);
        expect(Angle.ofRise(rise), Angle.ofRisePerFoot(6));
        expect(Angle.ofRise(rise).spelling, AngleSpelling.risePerFoot);
        expect(
          activeOf(press(const Tape(), '[Pitch] 6 in')).filedAngle(parser),
          Angle.ofRise(rise),
        );
      });

      test('a length under any other key, and a fraction over twelve under '
          'a key that does not read degrees, are not filed', () {
        for (final keys in ['[Width] 8 ft', '[Length] 1 2 in', '[Sides] 6']) {
          final chip = activeOf(press(const Tape(), keys));
          expect(chip.filedAngle(parser), isNull, reason: keys);
          expect(
            const AngleMemory().filed(
              chip,
              parser: parser,
              formatter: formatter,
            ),
            const AngleMemory(),
            reason: keys,
          );
        }
      });
    });

    test('a recalled angle needs an empty chip under a key that takes one', () {
      final remembered = newest(
        const AngleMemory().filedAnswer(const Angle(45), formatter: formatter),
        PlainNumberKeys.pitch,
      )!;
      for (final tape in [
        const Tape(),
        press(const Tape(), '[Pitch] 3'),
        press(const Tape(), '[Width]'),
        press(const Tape(), '[Slope]'),
        press(const Tape(), 'ASIN'),
        press(const Tape(), '3 0'),
      ]) {
        expect(
          tape.recall(remembered),
          const TapeRefused(TapeRefusal.noChipToRecallInto),
          reason: '${tape.chips}',
        );
      }
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(texts(sine), ['Sine45.00']);
      expect(formatter.format(sine.trigAnswer!.value), '0.707107');
    });

    test('rule 4.16: a negative D:M:S answer with seconds keeps its minus and '
        'its fields on the chip, and the recalled chip reads as the answer '
        'did', () {
      final arcsine = press(const Tape(), '1 − 1 . 2 = ASIN DMS');
      expect(texts(arcsine).last, 'Arcsine -11°32\'13"');
      final answer = (arcsine.chips.last as ResultChip).value as Angle;
      final remembered = newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        'Sine',
      )!;
      expect(remembered.entry.text, '-11°32\'13"');
      expect(remembered.entry.tokens.single.value, closeTo(-11.53694, 1e-5));
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(texts(sine), ['Sine-11°32\'13"']);
      expect(formatter.format(sine.trigAnswer!.value), '-0.2');
      for (final (degrees, text) in [
        (-4 / 3600, '-0°00\'04"'),
        (-(30 + 30 / 60 + 15 / 3600), '-30°30\'15"'),
        (-(12 + 20 / 60 + 44 / 3600), '-12°20\'44"'),
        (-(1 + 2 / 3600), '-1°00\'02"'),
        (38 + 30 / 60 + 4 / 3600, '38°30\'04"'),
      ]) {
        final filed = newest(
          const AngleMemory().filedAnswer(
            Angle(degrees, spelling: AngleSpelling.degreesMinutesSeconds),
            formatter: formatter,
          ),
          'Sine',
        )!;
        expect(filed.entry.text, text);
        expect(texts(changed(press(const Tape(), 'SIN').recall(filed))), [
          'Sine$text',
        ]);
      }
    });

    test('rule 4.16: a unit key is refused on a recalled angle in either '
        'spelling and under any key, and the angle keeps its value', () {
      const answer = Angle(53.13010235415598);
      final remembered = newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        PlainNumberKeys.pitch,
      )!;
      final pitch = changed(press(const Tape(), '[Pitch]').recall(remembered));
      expect(
        pitch.pressUnit(Unit.inch),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      expect(
        pitch.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      expect(activeOf(pitch).value(parser), answer);
      expect(strip(pitch).first, 'Pitch-degrees: 53.13°');
      final dms = changed(pitch.pressDmsKey());
      expect(
        dms.pressUnit(Unit.inch),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(
        sine.pressUnit(Unit.inch),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
    });

    test('rule 4.16: the fraction key is refused on a recalled whole-number '
        'angle under Pitch and under Sine, and the angle keeps its value', () {
      const answer = Angle(45);
      final remembered = newest(
        const AngleMemory().filedAnswer(answer, formatter: formatter),
        PlainNumberKeys.pitch,
      )!;
      final pitch = changed(press(const Tape(), '[Pitch]').recall(remembered));
      expect(
        pitch.typeFraction(),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      expect(activeOf(pitch).value(parser), answer);
      expect(texts(pitch), ['Pitch45.00']);
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(
        sine.typeFraction(),
        const TapeEntryRefused(EntryRefusal.alreadyAnAngle),
      );
      expect(texts(sine), ['Sine45.00']);
    });

    test('rule 4.16: ⌫ removes a recalled value whole, so the chip is empty '
        'under its key again, a digit after it is a typed start, and the '
        'drawer can be recalled once more', () {
      final remembered = newest(
        const AngleMemory().filedAnswer(
          const Angle(53.1301),
          formatter: formatter,
        ),
        PlainNumberKeys.pitch,
      )!;
      final pitch = changed(press(const Tape(), '[Pitch]').recall(remembered));
      final cleared = press(pitch, '⌫');
      expect(texts(cleared), ['Pitch']);
      expect(activeOf(cleared).entry.isEmpty, isTrue);
      expect(activeOf(cleared).exactValue, isNull);
      expect(texts(press(cleared, '5')), ['Pitch5']);
      expect(texts(changed(cleared.recall(remembered))), ['Pitch53.13']);
      final negative = newest(
        const AngleMemory().filedAnswer(const Angle(-30), formatter: formatter),
        'Sine',
      )!;
      final sine = changed(press(const Tape(), 'SIN').recall(negative));
      expect(texts(press(sine, '⌫ 5')), ['Sine5'], reason: 'never Sine-5');
      final typed = landed(press(const Tape(), 'SIN 3 8 DMS 0 3'));
      final dms = newest(
        const AngleMemory().filed(
          typed.chips.first as ValueChip,
          parser: parser,
          formatter: formatter,
        ),
        PlainNumberKeys.pitch,
      )!;
      final recalled = changed(press(const Tape(), '[Pitch]').recall(dms));
      expect(texts(press(recalled, '⌫ 5')), [
        'Pitch5',
      ], reason: "never 38°035'");
    });

    test('rule 4.16: a recalled value is finished, so a digit after it '
        'starts a chip of its own and never joins it', () {
      final remembered = newest(
        const AngleMemory().filedAnswer(
          const Angle(53.1301),
          formatter: formatter,
        ),
        PlainNumberKeys.pitch,
      )!;
      final pitch = changed(press(const Tape(), '[Pitch]').recall(remembered));
      expect(activeOf(pitch).value(parser), const Angle(53.1301));
      final typed = press(pitch, '5');
      expect(texts(typed), ['Pitch53.13', '5']);
      expect(
        typed.chips.first,
        isA<ValueChip>().having((c) => c.isActive, 'isActive', isFalse),
      );
      expect(
        (typed.chips.first as ValueChip).value(parser),
        const Angle(53.1301),
      );
      final sine = changed(press(const Tape(), 'SIN').recall(remembered));
      expect(texts(press(sine, '2')), ['Sine53.13', '2']);
    });

    test('drawers and remembered angles compare by what they carry', () {
      const angle = RememberedAngle(
        entry: EntryBuffer([Token(digits: '45')]),
        value: Angle(45),
      );
      expect(AngleMemory.of([angle]), AngleMemory.of([angle]));
      expect(AngleMemory.of([angle]), isNot(const AngleMemory()));
      expect(
        angle,
        isNot(
          const RememberedAngle(
            entry: EntryBuffer([Token(digits: '45')]),
            value: Angle(45.5),
          ),
        ),
      );
    });
  });
}
