import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();
  const arbiter = Arbiter();

  PieceSize inches(int width, int height) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
  );

  /// Appendix B's sheet sizes and masonry sizes.
  final stores = TradeStores(
    sheetSizes: [inches(48, 96), inches(48, 108), inches(48, 120)],
    masonrySizes: [inches(8, 16), inches(4, 8)],
  );

  Tape changed(TapeOutcome? outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  /// The tape after [keys], each pressed on the engine as the keyboard
  /// presses it.
  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(switch (key) {
        'ft' => current.pressUnit(
          Unit.foot,
          holdsLengthOnly: LengthOnlyKeys.all.contains(current.beingTyped?.key),
        ),
        'in' => current.pressUnit(
          Unit.inch,
          holdsLengthOnly: LengthOnlyKeys.all.contains(current.beingTyped?.key),
        ),
        'yd' => current.pressUnit(Unit.yard),
        'lbs' => current.pressUnit(Unit.pound),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        '⌫' => current.backspace(),
        '[Drywal]' => current.pressTradeKey(Trade.drywall),
        '[Msnry]' => current.pressTradeKey(Trade.masonry),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('accept:') => current.landAnswer(
          key.substring(7),
          const DeterministicRules()
              .answersFor(current.namedValues)
              .firstWhere((answer) => answer.key == key.substring(7))
              .value,
        ),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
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

  List<String> row(Tape tape) => [
    for (final offer in arbiter.arbitrate(tape, stores).offers)
      switch (offer.count) {
        final count? =>
          '${offer.key}: ${formatter.format(offer.value)} '
              '(${formatter.formatPieceSize(count.size)})',
        null => '${offer.key}: ${formatter.format(offer.value)}',
      },
  ];

  /// [tape] with the rules' answer named [key] accepted, as a tap on its
  /// strip chip lands it.
  Tape accepted(Tape tape, String key) {
    final answer = const DeterministicRules()
        .answersFor(tape.namedValues)
        .firstWhere((answer) => answer.key == key);
    return changed(tape.landAnswer(key, answer.value));
  }

  /// [tape] with the first count on row 1 accepted, as a tap lands it.
  Tape counted(Tape tape) {
    final count = arbiter
        .arbitrate(tape, stores)
        .offers
        .firstWhere((offer) => offer.count != null)
        .count!;
    return changed(
      tape.landAnswer(count.trade.resultKey, count.value, size: count.size),
    );
  }

  const wall = '[Length] 2 0 ft [Height] 9 ft';

  group('Tape.pressTradeKey: the Drywal and Msnry keys name the area on the '
      'tape (Section 3.3; walkthroughs 19.1 and 19.2; Section 9)', () {
    test('Drywal on an accepted Area names it Drywall covered area in '
        'place, and the sheet counts stay with the rule answers behind them '
        '(walkthrough 19.1, step 9: "strip unchanged")', () {
      final area = pressed('$wall accept:Area');

      final named = pressed('[Drywal]', tape: area);

      expect(texts(named), [
        'Length20ft',
        'Height9ft',
        'Drywall covered area180ft²',
      ]);
      expect(named.countedAreaTrade, Trade.drywall);
      expect(row(named), row(area));
      expect(row(named).first, 'Drywall: 5.63 (48in x 96in)');
      expect(row(named), isNot(contains(startsWith('Area'))));
    });

    test('a covered area an edit makes too large for the unit it is read in '
        'reads in the larger unit that shows it, and in its own again once '
        'the edit is taken back (CA-1571; rule 4.8)', () {
      for (final (keys, edit, moved, back, again) in const [
        (
          '5 ft × 5 ft = [Drywal] in',
          'tap:0 ⌫ ⌫ 9 9 9 9 9 ft tap:0',
          '99999ft|×5ft|Drywall covered area499,995ft²',
          'tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 5 ft tap:0',
          '5ft|×5ft|Drywall covered area3,600in²',
        ),
        (
          '5 ft ft [Drywal] in',
          'tap:0 ⌫ ⌫ ⌫ 1 9 9 9 9 9 9 9 ft ft tap:0',
          '19999999ft²|Drywall covered area19,999,999ft²',
          'tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ ⌫ 5 ft ft tap:0',
          '5ft²|Drywall covered area720in²',
        ),
      ]) {
        final large = pressed(edit, tape: pressed(keys));
        expect(texts(large).join('|'), moved, reason: keys);
        expect(texts(pressed(back, tape: large)).join('|'), again);
      }
    });

    test('a covered area an edit takes above the limit in acres too stays '
        'in its place as Too large, and nothing is named as removed '
        '(CA-1571; Section 5.3)', () {
      final named = pressed(
        '5 ft × 5 ft = [Drywal] tap:0 ⌫ ⌫ 9 9 9 9 9 9 9 ft tap:0',
      );
      expect(texts(named).last, startsWith('Drywall covered area'));

      final sealed =
          pressed('tap:1 ⌫ ⌫ 9 9 9 9 9 9 9 ft', tape: named).tapChip(1)
              as TapeChanged;

      expect(texts(sealed.tape), ['9999999ft', '×9999999ft', 'outOfRange']);
      expect(sealed.removed, isEmpty);
    });

    test('a covered area of two sides an edit widens reads in the acres that '
        'show it, and Too large in its place where none does (CA-1571)', () {
      final named = pressed('[Length] 9 ft [Width] 2 ft [Drywal]');
      for (final (side, last) in const [
        ('9 9 9 9 9', 'Drywall covered area229,563.82acre'),
        ('9 9 9 9 9 9 9', 'outOfRange'),
      ]) {
        final wide = pressed(
          'tap:0 ⌫ ⌫ $side ft = tap:1 ⌫ ⌫ $side ft =',
          tape: named,
        );
        expect(texts(wide).last, last, reason: side);
      }
    });

    test('an Area the sides make above the limit in square feet is named in '
        'the acres that show it (CA-1571; decision tree row 368)', () {
      final sides = pressed('[Length] 1 9 9 9 9 9 9 9 ft [Width] 2 ft');
      for (final trade in Trade.values) {
        final named = changed(sides.pressTradeKey(trade)!);
        expect(texts(named).last, '${trade.coveredAreaKey}918.2736acre');
        expect(
          (named.chips.last as ResultChip).namedFrom,
          DeterministicRules.areaKey,
        );
      }
    });

    test('a typed area above the limit, on a tape saved before there was '
        'one, is not named by either key and not counted (Section 5.3)', () {
      for (final digits in ['30000000', '9223372036854776']) {
        final saved = Tape(
          chips: [
            ValueChip(
              entry: EntryBuffer([
                Token(digits: digits, unit: Unit.centimetre, power: 2),
              ]),
              isActive: false,
            ),
          ],
        );

        expect(saved.countedArea, isNull, reason: digits);
        for (final trade in Trade.values) {
          expect(
            saved.pressTradeKey(trade),
            const TapeEntryRefused(EntryRefusal.tooLarge),
            reason: digits,
          );
        }
      }
    });

    test('an Area the named values make above the limit in acres too is '
        'refused as Too large, and a length that goes on a chain has no area '
        'to name', () {
      const sides = '[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft';
      for (final trade in Trade.values) {
        expect(
          pressed(sides).pressTradeKey(trade),
          const TapeEntryRefused(EntryRefusal.tooLarge),
        );
        expect(pressed('$sides + 1 ft').pressTradeKey(trade), isNull);
        expect(pressed('[Length] 2 ft').pressTradeKey(trade), isNull);
      }
    });

    test('Msnry names it Masonry covered area, which is counted in pieces; '
        'the other key names it again', () {
      final masonry = pressed('$wall accept:Area [Msnry]');

      final drywall = pressed('[Drywal]', tape: masonry);

      expect(texts(masonry).last, 'Masonry covered area180ft²');
      expect(masonry.countedAreaTrade, Trade.masonry);
      expect(row(masonry).take(2), [
        'Masonry: 202.50 (8in x 16in)',
        'Masonry: 810.00 (4in x 8in)',
      ]);
      expect(texts(drywall).last, 'Drywall covered area180ft²');
      expect(drywall.countedAreaTrade, Trade.drywall);
    });

    test(
      'with no area landed yet Msnry lands the one Area the two sides '
      'make, no = needed: Length 22ft and Height 6ft 6in give Masonry '
      'covered area 143ft² and 160.88 pieces (walkthrough 19.2, step 10)',
      () {
        final named = pressed('[Length] 2 2 ft [Height] 6 ft 6 in [Msnry]');

        expect(texts(named), [
          'Length22ft',
          'Height6ft 6in',
          'Masonry covered area143ft²',
        ]);
        expect(row(named).take(2), [
          'Masonry: 160.88 (8in x 16in)',
          'Masonry: 643.50 (4in x 8in)',
        ]);
      },
    );

    test('a typed area lands as the covered area after it (Section 9: "A '
        'typed area is as good as a computed one")', () {
      final named = pressed('1 8 0 ft ft [Drywal]');

      expect(texts(named), ['180ft²', 'Drywall covered area180ft²']);
      expect(row(named).first, 'Drywall: 5.63 (48in x 96in)');
    });

    test('a Calc that is an area takes the name too, and is counted from '
        'then on', () {
      final calc = pressed('1 2 ft × 1 5 ft =');

      final named = pressed('[Drywal]', tape: calc);

      expect(calc.countedArea, isNull);
      expect(texts(named), ['12ft', '×15ft', 'Drywall covered area180ft²']);
      expect(named.countedArea, isNotNull);
    });

    test('any accepted area takes the name and remembers which answer it '
        'was: a Wall area and a Circle area are named like an Area, the '
        'strip does not offer that answer again, and the other key names '
        'it again with the same answer behind it (Section 3.3: "Takes: An '
        'area on the tape")', () {
      final wallArea = accepted(
        pressed('[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft'),
        DeterministicRules.wallAreaKey,
      );
      final circleArea = accepted(
        pressed('[Radius] 6 ft'),
        DeterministicRules.circleAreaKey,
      );

      final namedWall = pressed('[Drywal]', tape: wallArea);
      final namedCircle = pressed('[Msnry]', tape: circleArea);
      final renamed = pressed('[Msnry]', tape: namedWall);

      expect(texts(namedWall).last, 'Drywall covered area352ft²');
      expect(
        (namedWall.chips.last as ResultChip).namedFrom,
        DeterministicRules.wallAreaKey,
      );
      expect(row(namedWall), isNot(contains(startsWith('Wall area'))));
      expect(row(namedWall).first, 'Drywall: 11.00 (48in x 96in)');
      expect(texts(namedCircle).last, 'Masonry covered area113.1ft²');
      expect(
        (namedCircle.chips.last as ResultChip).namedFrom,
        DeterministicRules.circleAreaKey,
      );
      expect(texts(renamed).last, 'Masonry covered area352ft²');
      expect(
        (renamed.chips.last as ResultChip).namedFrom,
        DeterministicRules.wallAreaKey,
      );
    });

    test('the key has nothing to name on an empty tape, a length, a count, '
        'a room whose sides make a floor and walls, an area an operator '
        'leads, an open bracket or a reopened chip', () {
      final room = pressed('[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft');
      for (final (why, tape) in [
        ('an empty tape', const Tape()),
        ('a length', pressed('[Length] 2 0 ft')),
        ('a count', counted(pressed('1 8 0 ft ft'))),
        ('a room', room),
        (
          'a room whose walls are above the limit',
          pressed('[Length] 1 ft [Width] 1 ft [Height] 1 9 9 9 9 9 9 9 ft'),
        ),
        (
          'a room whose floor is above the limit',
          pressed('[Length] 5 0 0 0 ft [Width] 5 0 0 0 ft [Height] 8 ft'),
        ),
        ('an area an operator leads', pressed('5 ft ft + 1 8 0 ft ft')),
        ('an open bracket', pressed('( 1 8 0 ft ft')),
        ('a reopened chip', pressed('$wall accept:Area tap:0')),
      ]) {
        expect(tape.pressTradeKey(Trade.drywall), isNull, reason: why);
        expect(tape.pressTradeKey(Trade.masonry), isNull, reason: why);
      }
    });
  });

  group('Tape.pressTradeKey says why it cannot count (CA-1478; Section '
      '21.3, "Keys that must also answer"; Section 1.4, "A store may be '
      'empty")', () {
    test('an area of zero or less is refused with "Area must be more than '
        'zero" by either key: a negative Calc, a zero Calc and a typed 0ft² '
        '(rows 457, 458, 460)', () {
      for (final keys in [
        '( 0 ft − 1 2 ft ( × 1 0 ft =',
        '0 ft × 1 0 ft =',
        '0 ft ft',
      ]) {
        final tape = pressed(keys);

        for (final trade in Trade.values) {
          expect(
            tape.pressTradeKey(trade),
            const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
            reason: '$keys, $trade',
          );
        }
      }
    });

    test('with its store empty the key is refused on an area it would '
        'name: "No sheet sizes" for Drywal and "No block or brick sizes" for '
        'Msnry, '
        'on an accepted Area, a typed area and two sides alike (row 411)', () {
      for (final keys in ['$wall accept:Area', '1 0 0 ft ft', wall]) {
        final tape = pressed(keys);

        expect(
          tape.pressTradeKey(Trade.drywall, storeIsEmpty: true),
          const TapeRefused(TapeRefusal.noSheetSizes),
          reason: keys,
        );
        expect(
          tape.pressTradeKey(Trade.masonry, storeIsEmpty: true),
          const TapeRefused(TapeRefusal.noPieceSizes),
          reason: keys,
        );
      }
    });

    test('an area of zero or less is told first, and a tape with nothing '
        'to name is still not the key\'s to answer, store empty or not', () {
      expect(
        pressed('0 ft ft').pressTradeKey(Trade.drywall, storeIsEmpty: true),
        const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
      );
      expect(
        pressed(
          '[Length] 2 0 ft',
        ).pressTradeKey(Trade.drywall, storeIsEmpty: true),
        isNull,
      );
    });
  });

  group('Tape: a covered area is made again after an edit before it (rule '
      '4.8; rule 4.7, "recomputes in place")', () {
    test('landed by the key straight from two sides, with no = pressed, it '
        'remembers the Area and follows the sides (walkthrough 19.2)', () {
      final named = pressed('[Length] 2 2 ft [Height] 6 ft 6 in [Msnry]');

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ 2 0 ft tap:0', tape: named);

      expect(
        (named.chips.last as ResultChip).namedFrom,
        DeterministicRules.areaKey,
      );
      expect(texts(edited).last, 'Masonry covered area130ft²');
    });

    test('named from a Wall area, it is made again as the Wall area of the '
        'new sides, never as the floor', () {
      final named = pressed(
        '[Drywal]',
        tape: accepted(
          pressed('[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft'),
          DeterministicRules.wallAreaKey,
        ),
      );

      final edited = pressed('tap:2 ⌫ ⌫ 9 ft tap:2', tape: named);

      expect(texts(edited).last, 'Drywall covered area396ft²');
      expect(
        (edited.chips.last as ResultChip).namedFrom,
        DeterministicRules.wallAreaKey,
      );
    });

    test('named from the Area two sides make, it follows the sides and '
        'keeps its name, and its count follows it', () {
      final named = counted(pressed('$wall accept:Area [Drywal]'));

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ 3 0 ft tap:0', tape: named);

      expect(texts(edited), [
        'Length30ft',
        'Height9ft',
        'Drywall covered area270ft²',
        'Number of sheets8.44',
      ]);
    });

    test('it is made again from the Area, not from whatever answer leads '
        'the rules: with a third side present Volume leads, and the covered '
        'area still follows the floor', () {
      final named = pressed(
        '[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft accept:Area [Msnry]',
      );
      expect(
        const DeterministicRules().answersFor(named.namedValues).first.key,
        DeterministicRules.volumeKey,
      );

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ 2 0 ft tap:0', tape: named);

      expect(texts(edited)[3], 'Masonry covered area200ft²');
    });

    test('a unit key keeps what it was named from, and an edit keeps the '
        'unit it was read in: the 20yd² of a 20ft by 9ft wall follows the '
        'wall to 30yd²', () {
      final read = pressed('yd', tape: pressed('$wall [Drywal]'));

      final untouched = pressed('tap:0 tap:0', tape: read);
      final edited = pressed('tap:0 ⌫ ⌫ ⌫ 3 0 ft tap:0', tape: read);

      expect(texts(read).last, 'Drywall covered area20yd²');
      expect(untouched.chips, read.chips);
      expect(texts(edited).last, 'Drywall covered area30yd²');
    });

    test('named from a typed area, it follows what is typed there', () {
      final named = counted(pressed('1 8 0 ft ft [Drywal]'));

      final edited = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ 2 0 0 ft ft tap:0', tape: named);

      expect(texts(edited), [
        '200ft²',
        'Drywall covered area200ft²',
        'Number of sheets6.25',
      ]);
    });

    test('named from a Calc, it follows the calculation', () {
      final named = pressed('1 2 ft × 1 5 ft = [Drywal]');

      final edited = pressed('tap:1 ⌫ ⌫ ⌫ 2 0 ft tap:1', tape: named);

      expect(texts(edited).last, 'Drywall covered area240ft²');
    });

    test('with no area left to name, it goes with the seal and is named '
        'for its message', () {
      final named = pressed('1 8 0 ft ft [Drywal]');

      final sealed = pressed('tap:0 ⌫ ⌫ ⌫ ⌫ ⌫ 3 ft', tape: named).tapChip(0);

      expect(
        sealed,
        isA<TapeChanged>()
            .having((c) => c.removed, 'removed', ['Drywall covered area'])
            .having((c) => c.tape.chips, 'chips', hasLength(1)),
      );
    });
  });

  group('Tape.pressMaterialsKey says why Footng, Fence, Qty@OC, Weight and '
      'Cost cannot answer (CA-1582; Section 21.3, "Keys that must also '
      'answer")', () {
    const lengthKeys = [
      MaterialsKey.footing,
      MaterialsKey.fence,
      MaterialsKey.quantityAtSpacing,
    ];

    test('a length of zero or less is refused with "Length must be more '
        'than zero" by Footng, Fence and Qty@OC: a typed 0ft and a negative '
        'Calc (rows 407 and 466)', () {
      for (final keys in ['0 ft', '5 ft − 1 0 ft =']) {
        final tape = pressed(keys);

        for (final key in lengthKeys) {
          expect(
            tape.pressMaterialsKey(key),
            const TapeRefused(TapeRefusal.lengthMustBeMoreThanZero),
            reason: '$keys, $key',
          );
        }
      }
    });

    test('a closed bracket ending the tape is read as its value, as a Calc '
        'is: ( 0 Feet − 5 Feet ) is refused with "Length must be more than '
        'zero" by Footng, Fence and Qty@OC, ( 2 Feet + 3 Feet ) reads 5ft and '
        'is not refused, a bracket an operator leads is not read, and inside '
        'an open bracket the chip being typed is read (rows 407 and 466)', () {
      final negative = pressed('( 0 ft − 5 ft (');
      final positive = pressed('( 2 ft + 3 ft (');
      final led = pressed('2 ft + ( 0 ft − 5 ft (');
      final open = pressed('( 0 ft − 5 ft');
      final typedInside = pressed('( 5 ft');

      for (final key in lengthKeys) {
        expect(
          negative.pressMaterialsKey(key),
          const TapeRefused(TapeRefusal.lengthMustBeMoreThanZero),
          reason: '$key',
        );
        expect(
          (positive.quantityAMaterialsKeyReads(key) as Length).preciseTicks,
          5 * Length.ticksPerFoot,
          reason: '$key',
        );
        expect(positive.pressMaterialsKey(key), isNull, reason: '$key');
        expect(led.quantityAMaterialsKeyReads(key), isNull, reason: '$key');
        expect(open.quantityAMaterialsKeyReads(key), isNull, reason: '$key');
        expect(
          (typedInside.quantityAMaterialsKeyReads(key) as Length).preciseTicks,
          5 * Length.ticksPerFoot,
          reason: '$key',
        );
      }
    });

    test('a closed bracket of zero volume is refused with "Volume must be '
        'more than zero" by Weight and Cost (row 407)', () {
      final zero = pressed('( 2 ft × 1 ft × 1 ft − 2 ft ft ft (');

      for (final key in const [MaterialsKey.weight, MaterialsKey.cost]) {
        expect(
          zero.pressMaterialsKey(key),
          const TapeRefused(TapeRefusal.volumeMustBeMoreThanZero),
          reason: '$key',
        );
      }
    });

    test('a length above zero is not refused, typed bare, under Length or '
        'as a Calc (rows 425 and 446)', () {
      for (final keys in ['2 0 ft', '[Length] 2 0 ft', '1 0 ft × 2 =']) {
        final tape = pressed(keys);

        for (final key in lengthKeys) {
          expect(tape.pressMaterialsKey(key), isNull, reason: '$keys, $key');
        }
      }
    });

    test('the length keys read the Length named value behind another named '
        'side, never the side on the display (row 485), and nothing from a '
        'tape without one', () {
      final sides = pressed('[Length] 2 0 ft [Width] 1 0 ft');
      expect(
        sides.quantityAMaterialsKeyReads(MaterialsKey.fence),
        sides.namedValues[DimensionKey.length.id],
      );
      expect(
        (sides.quantityAMaterialsKeyReads(MaterialsKey.fence) as Length)
            .preciseTicks,
        20 * Length.ticksPerFoot,
      );

      for (final keys in ['[Height] 9 ft', '1 8 0 ft ft', '1 2', '']) {
        final tape = keys.isEmpty ? const Tape() : pressed(keys);

        for (final key in lengthKeys) {
          expect(
            tape.quantityAMaterialsKeyReads(key),
            isNull,
            reason: '"$keys", $key',
          );
        }
      }
      for (final keys in ['[Height] 9 ft', '1 2']) {
        for (final key in lengthKeys) {
          expect(
            pressed(keys).pressMaterialsKey(key),
            isNull,
            reason:
                'a length or a bare number is not refused for its kind: '
                '"$keys", $key',
          );
        }
      }
    });

    test('the Length on the tape is read only behind another named side: '
        'behind an operator, a bare number or an area nothing is read, so '
        '[Length] 0ft + 5ft, [Length] 0ft +, [Length] 0ft × 2 and [Length] '
        '0ft × 10ft² are not refused, and [Length] 20ft − 20ft is not read '
        'as 20ft (row 485; point 9)', () {
      for (final keys in [
        '[Length] 0 ft + 5 ft',
        '[Length] 0 ft +',
        '[Length] 0 ft × 2',
        '[Length] 0 ft × 1 0 ft ft',
        '[Length] 2 0 ft − 2 0 ft',
      ]) {
        final tape = pressed(keys);

        for (final key in lengthKeys) {
          expect(
            tape.quantityAMaterialsKeyReads(key),
            isNull,
            reason: '$keys, $key',
          );
          expect(tape.pressMaterialsKey(key), isNull, reason: '$keys, $key');
        }
      }
    });

    test('a volume of zero or less is refused with "Volume must be more '
        'than zero" by Weight and Cost, typed, as a zero Calc and as a '
        'negative Calc (row 407)', () {
      for (final keys in [
        '0 ft ft ft',
        '0 ft × 1 ft × 1 ft =',
        '( 0 ft − 2 ft ( × 1 ft × 1 ft =',
      ]) {
        final tape = pressed(keys);

        for (final key in const [MaterialsKey.weight, MaterialsKey.cost]) {
          expect(
            tape.pressMaterialsKey(key),
            const TapeRefused(TapeRefusal.volumeMustBeMoreThanZero),
            reason: '$keys, $key',
          );
        }
      }
    });

    test('Cost on an area of zero or less is refused with "Area must be '
        'more than zero": the negative area of F10 (row 459), a zero Calc and a '
        'typed 0ft² (row 460); Weight reads no area', () {
      for (final keys in [
        '( 0 ft − 1 2 ft ( × 1 0 ft =',
        '0 ft ft',
        '0 ft × 1 0 ft =',
      ]) {
        final tape = pressed(keys);

        expect(
          tape.pressMaterialsKey(MaterialsKey.cost),
          const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
          reason: keys,
        );
        expect(
          tape.pressMaterialsKey(MaterialsKey.weight),
          isA<TapeMaterialsKeyRefused>(),
          reason: 'Weight needs a volume (row 623): $keys',
        );
        expect(
          tape.quantityAMaterialsKeyReads(MaterialsKey.weight),
          isNull,
          reason: keys,
        );
      }
    });

    test('a volume or an area above zero, a length, a bare number and an '
        'empty tape are not Cost\'s to refuse, and a volume above zero or a '
        'bare number not Weight\'s', () {
      for (final keys in ['2 ft ft ft', '1 8 0 ft ft', '2 0 ft', '1 2', '']) {
        final tape = keys.isEmpty ? const Tape() : pressed(keys);

        expect(
          tape.pressMaterialsKey(MaterialsKey.cost),
          isNull,
          reason: '"$keys"',
        );
      }
      for (final keys in ['2 ft ft ft', '1 2']) {
        expect(
          pressed(keys).pressMaterialsKey(MaterialsKey.weight),
          isNull,
          reason: '"$keys"',
        );
      }
    });

    group('a key that reads nothing is refused for its kind when the display '
        'shows another kind or nothing (K13; decision tree row 623)', () {
      test('5 Lbs then Footng, Fence or Qty@OC: the length keys need a length, '
          'and the refusal carries the 5lbs on the display', () {
        final tape = pressed('5 lbs');
        for (final key in lengthKeys) {
          expect(
            tape.pressMaterialsKey(key),
            TapeMaterialsKeyRefused(
              key,
              shown: tape.beingTyped,
              value: const Weight(500, unit: Unit.pound),
            ),
            reason: '$key',
          );
        }
      });

      test('5 Feet then Msnry or Drywal: the area keys need an area, and a '
          'length shown with no area to name is refused', () {
        final tape = pressed('5 ft');
        for (final key in const [MaterialsKey.masonry, MaterialsKey.drywall]) {
          expect(
            tape.pressMaterialsKey(key),
            isA<TapeMaterialsKeyRefused>()
                .having((refused) => refused.key, 'key', key)
                .having((refused) => refused.value, 'value', isA<Length>()),
          );
        }
        for (final key in const [MaterialsKey.masonry, MaterialsKey.drywall]) {
          final named = pressed('[Length] 2 2 ft [Height] 6 ft');
          expect(
            named.pressMaterialsKey(key),
            isNull,
            reason: 'Length and Height name an area, which $key reads',
          );
          expect(named.quantityAMaterialsKeyReads(key), isA<Area>());
        }
      });

      test('a closed bracket is read as its value, as a Calc is: ( 2 Lbs + 3 '
          'Lbs ) then Fence, Weight or Msnry, and ( 2 Feet × 3 Feet ) then '
          'Fence, are refused with the bracket and its value', () {
        final weights = pressed('( 2 lbs + 3 lbs (');
        for (final key in const [
          MaterialsKey.fence,
          MaterialsKey.weight,
          MaterialsKey.masonry,
        ]) {
          expect(
            weights.pressMaterialsKey(key),
            TapeMaterialsKeyRefused(
              key,
              shown: weights.chips.last,
              value: const Weight(500, unit: Unit.pound),
            ),
            reason: '$key',
          );
        }
        final area = pressed('( 2 ft × 3 ft (');
        expect(
          area.pressMaterialsKey(MaterialsKey.fence),
          isA<TapeMaterialsKeyRefused>()
              .having((refused) => refused.shown, 'shown', area.chips.last)
              .having((refused) => refused.value, 'value', isA<Area>()),
        );
      });

      test('row 649: 5 ÷ 0 = then a Materials key is refused after the '
          'division by zero, never "÷Fence", and the reopened divisor still '
          'takes a number', () {
        final divided = pressed('5 ÷ 0 =');
        expect(texts(divided), ['5', 'divisionByZero', '÷']);
        for (final key in MaterialsKey.values) {
          expect(
            divided.pressMaterialsKey(key),
            TapeMaterialsKeyRefused(key, afterDivisionByZero: true),
            reason: '$key',
          );
        }
        expect(texts(pressed('2 =', tape: divided)), [
          '5',
          'divisionByZero',
          '÷2',
          'Calc2.5',
        ]);
      });

      test('row 649: a Length on the tape does not change it: the divisor '
          'named Width still waits for a number', () {
        final named = pressed('[Length] 2 0 ft ÷ 0 = [Width]');
        expect(texts(named).last, '÷Width');
        for (final key in MaterialsKey.values) {
          expect(
            named.pressMaterialsKey(key),
            TapeMaterialsKeyRefused(key, afterDivisionByZero: true),
            reason: '$key',
          );
        }
      });

      test('row 649: the divisor emptied again by ⌫ is refused the same way, '
          'and a divisor typed again, or an operator with no error before it, '
          'is not', () {
        expect(
          pressed('5 ÷ 0 = 2 ⌫').pressMaterialsKey(MaterialsKey.fence),
          const TapeMaterialsKeyRefused(
            MaterialsKey.fence,
            afterDivisionByZero: true,
          ),
        );
        for (final keys in ['5 ÷ 0 = 2', '5 ÷']) {
          for (final key in const [MaterialsKey.fence, MaterialsKey.cost]) {
            expect(
              pressed(keys).pressMaterialsKey(key),
              isNull,
              reason: '$keys, $key',
            );
          }
        }
      });

      test('5 Feet Feet then Weight: Weight needs a volume, and a Calc of '
          'another kind is refused with the Calc', () {
        expect(
          pressed('5 ft ft').pressMaterialsKey(MaterialsKey.weight),
          isA<TapeMaterialsKeyRefused>().having(
            (refused) => refused.value,
            'value',
            isA<Area>(),
          ),
        );
        final calc = pressed('5 lbs + 5 lbs =');
        expect(
          calc.pressMaterialsKey(MaterialsKey.fence),
          isA<TapeMaterialsKeyRefused>().having(
            (refused) => refused.shown,
            'shown',
            calc.chips.last,
          ),
        );
      });

      test(
        'an empty screen refuses every key that takes a kind, with nothing '
        'shown; Cost, whose kinds come with the cost rule, is not refused',
        () {
          for (final key in MaterialsKey.values) {
            expect(
              const Tape().pressMaterialsKey(key),
              key == MaterialsKey.cost ? isNull : TapeMaterialsKeyRefused(key),
              reason: '$key',
            );
          }
          expect(pressed('5 lbs').pressMaterialsKey(MaterialsKey.cost), isNull);
        },
      );

      test('a value behind an operator, a value of the kind the key takes and '
          'an error chip are not refused for their kind', () {
        for (final (keys, key) in const [
          ('5 lbs + 3 lbs', MaterialsKey.fence),
          ('5 lbs +', MaterialsKey.fence),
          ('[Width] 5 ft', MaterialsKey.fence),
          ('5 ft ft', MaterialsKey.masonry),
          ('2 ft ft ft', MaterialsKey.weight),
          ('7 8 lbs × 1 2 ft ft ft =', MaterialsKey.fence),
        ]) {
          expect(pressed(keys).pressMaterialsKey(key), isNull, reason: keys);
        }
      });

      test('each key takes its kind: a length for Footng, Fence and Qty@OC, an '
          'area for Msnry and Drywal, a volume for Weight, none decided for '
          'Cost', () {
        expect(
          {for (final key in MaterialsKey.values) key: key.takes},
          {
            MaterialsKey.footing: Dimension.length,
            MaterialsKey.fence: Dimension.length,
            MaterialsKey.quantityAtSpacing: Dimension.length,
            MaterialsKey.weight: Dimension.volume,
            MaterialsKey.cost: null,
            MaterialsKey.masonry: Dimension.area,
            MaterialsKey.drywall: Dimension.area,
          },
        );
      });
    });

    test('a chip reopened or a bracket open is not the key\'s to refuse, '
        'even on a zero', () {
      for (final keys in ['0 ft tap:0', '( 0 ft']) {
        final tape = pressed(keys);

        for (final key in MaterialsKey.values) {
          expect(tape.pressMaterialsKey(key), isNull, reason: '$keys, $key');
        }
      }
    });

    test('a Dimension Error chip ends what the keys read: the Length 0ft '
        'before it is not refused, as a key after an error starts a clean '
        'tape (Section 5.3, "Dimension Error (chip)")', () {
      final tape = pressed('[Length] 0 ft + 5 lbs =');
      expect(tape.endsWithError, isTrue);

      for (final key in MaterialsKey.values) {
        expect(tape.quantityAMaterialsKeyReads(key), isNull, reason: '$key');
        expect(tape.pressMaterialsKey(key), isNull, reason: '$key');
      }
    });

    test('a length that shows as 0in is above zero and not refused, as '
        'Drywal does not refuse an area that shows as 0ft² (row 407 refuses '
        'zero or less)', () {
      final tape = pressed('0 . 0 0 0 1 in');

      for (final key in const [
        MaterialsKey.footing,
        MaterialsKey.fence,
        MaterialsKey.quantityAtSpacing,
      ]) {
        expect(tape.pressMaterialsKey(key), isNull, reason: '$key');
      }
    });

    test('the largest length and the largest volume the entry takes, '
        '19999999.99ft and 19999999ft³, are read and not refused', () {
      final length = pressed('1 9 9 9 9 9 9 9 . 9 9 ft');
      final volume = pressed('1 9 9 9 9 9 9 9 ft ft ft');

      expect(
        length.quantityAMaterialsKeyReads(MaterialsKey.footing),
        isA<Length>(),
      );
      expect(length.pressMaterialsKey(MaterialsKey.footing), isNull);
      expect(
        volume.quantityAMaterialsKeyReads(MaterialsKey.weight),
        isA<Volume>(),
      );
      expect(volume.pressMaterialsKey(MaterialsKey.weight), isNull);
      expect(volume.pressMaterialsKey(MaterialsKey.cost), isNull);
    });

    test('an edit that makes the Calc zero is read after the edit closes: '
        '5ft − 2ft = edited to 2ft − 2ft = is refused; a ⌫ right after '
        'the edit reads the chip it leaves on the display', () {
      final edited = pressed('5 ft − 2 ft = tap:0 ⌫ ⌫ 2 ft tap:0');
      final afterBackspace = changed(edited.backspace());

      expect(texts(edited), ['2ft', '−2ft', 'Calc0ft 0in']);
      expect(
        edited.pressMaterialsKey(MaterialsKey.fence),
        const TapeRefused(TapeRefusal.lengthMustBeMoreThanZero),
      );
      expect(texts(afterBackspace), ['2ft', '−2ft']);
      expect(afterBackspace.pressMaterialsKey(MaterialsKey.fence), isNull);
    });

    test('the length keys read the Length on the tape, not only on the '
        'display: Length 0ft before a Width is refused, and a Length above '
        'zero in an earlier chain is read behind a later Width (point 9)', () {
      expect(
        pressed(
          '[Length] 0 ft [Width] 1 0 ft',
        ).pressMaterialsKey(MaterialsKey.footing),
        const TapeRefused(TapeRefusal.lengthMustBeMoreThanZero),
      );
      final laterChain = pressed('[Length] 2 0 ft × 2 = [Width] 0 ft');
      expect(
        (laterChain.quantityAMaterialsKeyReads(MaterialsKey.fence) as Length)
            .preciseTicks,
        20 * Length.ticksPerFoot,
      );
      expect(laterChain.pressMaterialsKey(MaterialsKey.fence), isNull);
    });

    test('Msnry on an area of zero or less is refused with "Area must be '
        'more than zero", as Drywal is (row 458): a negative Calc, a zero '
        'Calc and a typed 0ft²', () {
      for (final keys in [
        '( 0 ft − 1 2 ft ( × 1 0 ft =',
        '0 ft × 1 0 ft =',
        '0 ft ft',
      ]) {
        expect(
          pressed(keys).pressMaterialsKey(MaterialsKey.masonry),
          const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
          reason: keys,
        );
      }
    });

    test('Drywal, Msnry and Cost on a closed bracket worth an area of zero or '
        'less are refused with "Area must be more than zero", with no = '
        'pressed (row 641)', () {
      for (final keys in [
        '( 0 ft ft − 1 2 ft ft (',
        '( 1 2 ft ft − 1 2 ft ft (',
        '( 0 ft × 1 0 ft (',
      ]) {
        final tape = pressed(keys);

        expect(tape.pressTradeKey(Trade.drywall), isNull, reason: keys);
        expect(tape.pressTradeKey(Trade.masonry), isNull, reason: keys);
        for (final key in const [
          MaterialsKey.drywall,
          MaterialsKey.masonry,
          MaterialsKey.cost,
        ]) {
          expect(
            tape.pressMaterialsKey(key),
            const TapeRefused(TapeRefusal.areaMustBeMoreThanZero),
            reason: '$keys, $key',
          );
        }
      }
    });

    test('Drywal and Msnry refuse no closed bracket worth an area above zero, '
        'and read none that an operator leads or that is still open (row '
        '641)', () {
      final positive = pressed('( 1 8 ft × 1 0 ft (');
      final led = pressed('5 ft ft + ( 0 ft ft − 1 2 ft ft (');
      final open = pressed('( 0 ft ft − 1 2 ft ft');

      for (final key in const [MaterialsKey.drywall, MaterialsKey.masonry]) {
        expect(
          (positive.quantityAMaterialsKeyReads(key) as Area).squareTicks,
          180 * Length.ticksPerFoot * Length.ticksPerFoot,
          reason: '$key',
        );
        expect(positive.pressMaterialsKey(key), isNull, reason: '$key');
        expect(led.pressMaterialsKey(key), isNull, reason: '$key');
        expect(open.pressMaterialsKey(key), isNull, reason: '$key');
      }
    });

    test('Msnry reads the area Drywal would name, and refuses nothing above '
        'zero, two sides included: what it lands there is not built here '
        '(rows 239 and 513 are held)', () {
      final sides = pressed('[Length] 2 2 ft [Height] 6 ft 6 in');

      expect(
        (sides.quantityAMaterialsKeyReads(MaterialsKey.masonry) as Area)
            .squareTicks,
        143 * Length.ticksPerFoot * Length.ticksPerFoot,
      );
      for (final keys in [
        '1 8 0 ft ft',
        '[Length] 2 2 ft [Height] 6 ft 6 in',
      ]) {
        expect(
          pressed(keys).pressMaterialsKey(MaterialsKey.masonry),
          isNull,
          reason: keys,
        );
      }
      for (final keys in ['2 0 ft', '1 2', '']) {
        final tape = keys.isEmpty ? const Tape() : pressed(keys);
        expect(
          tape.quantityAMaterialsKeyReads(MaterialsKey.masonry),
          isNull,
          reason: '"$keys"',
        );
      }
    });
  });
}
