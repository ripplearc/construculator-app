import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  bool holdsLengthOnly(Tape tape) => switch (tape.beingTyped) {
    ValueChip(:final key?) => LengthOnlyKeys.all.contains(key),
    _ => false,
  };

  TapeOutcome press(Tape tape, String key) => switch (key) {
    'ft' => tape.pressUnit(Unit.foot, holdsLengthOnly: holdsLengthOnly(tape)),
    'in' => tape.pressUnit(Unit.inch, holdsLengthOnly: holdsLengthOnly(tape)),
    'm' => tape.pressUnit(Unit.metre, holdsLengthOnly: holdsLengthOnly(tape)),
    'yd' => tape.pressUnit(Unit.yard, holdsLengthOnly: holdsLengthOnly(tape)),
    'bf' => tape.pressUnit(Unit.boardFoot),
    '×' => tape.pressOperator(Operator.multiply),
    '÷' => tape.pressOperator(Operator.divide),
    '+' => tape.pressOperator(Operator.add),
    '−' => tape.pressOperator(Operator.subtract),
    '=' => tape.pressEquals(),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '(' => tape.pressBracket(),
    _ when key.startsWith('[') => tape.pressFunctionKey(
      key.substring(1, key.length - 1),
      keyWantsUnit: !PlainNumberKeys.all.contains(
        key.substring(1, key.length - 1),
      ),
    ),
    _ => tape.typeDigit(key),
  };

  /// The tape after [keys], each pressed on the engine as the keyboard
  /// presses it.
  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(press(current, key));
    }
    return current;
  }

  List<String> texts(Tape tape) => [
    for (final chip in tape.chips)
      switch (chip) {
        ValueChip(:final key, :final operator, :final entry) =>
          '${switch (operator) {
            final operator? => operator.symbol,
            null => '',
          }}${switch (key) {
            final key? => key,
            null => '',
          }}${entry.text}',
        ResultChip(:final key, :final value) =>
          '$key${formatter.format(value)}',
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  String areaOnItsOwn(Tape tape) => switch (tape.typedAreaOnItsOwn) {
    final chip? => chip.entry.text,
    null => 'none',
  };

  TypeMatcher<ValueChip> readsAs(String text) =>
      isA<ValueChip>().having((chip) => chip.entry.text, 'entry.text', text);

  const area = TapeRefused(TapeRefusal.areaBesideNamedSizes);
  const volume = TapeRefused(TapeRefusal.volumeBesideHeight);
  const onlyHeight = TapeRefusal.onlyHeightGoesWithAnArea;
  const noSize = TapeRefusal.noSizeGoesWithAVolume;

  group('Tape: a typed area or volume does not sit next to named sizes '
      '(rule 4.5; decision tree rows 585, 586, 597 and 619; CA-1581)', () {
    test('Length 20 Inch Height 9 Inch 50 Inch, then Inch: refused at the '
        'second Inch, and 50in stays as its own chip (acceptance criterion '
        '5)', () {
      final tape = pressed('[Length] 2 0 in [Height] 9 in 5 0 in');

      expect(press(tape, 'in'), area);
      expect(texts(tape), ['Length20in', 'Height9in', '50in']);
      expect(tape.namedSizes.map((chip) => chip.key), ['Length', 'Height']);
    });

    test('Length 3 Inch 2 Inch, then Inch: refused the same way next to the '
        'one named size that is not Height (row 619, Case 1)', () {
      final tape = pressed('[Length] 3 in 2 in');

      expect(press(tape, 'in'), area);
      expect(texts(tape), ['Length3in', '2in']);
    });

    test('in feet the area cannot be typed after the sizes: Length 20 Feet '
        'Height 9 Feet 50 then Feet is refused as the inch part (rows 101 '
        'and 547), while 50 Feet Feet after inch sizes is refused at its '
        'raise', () {
      expect(
        press(pressed('[Length] 2 0 ft [Height] 9 ft 5 0'), 'ft'),
        const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
      );
      expect(
        press(pressed('[Length] 2 0 in [Height] 9 in 5 0 ft'), 'ft'),
        area,
      );
    });

    test('the same key twice is one size: Length 20 Inch Length 30 Inch '
        '50 Inch, then Inch, sits beside one Length, and with Height 9 Inch '
        'too the two sizes are Length 30in and Height 9in', () {
      expect(
        press(pressed('[Length] 2 0 in [Length] 3 0 in 5 0 in'), 'in'),
        area,
      );
      final tape = pressed(
        '[Length] 2 0 in [Length] 3 0 in [Height] 9 in 5 0 in',
      );

      expect(press(tape, 'in'), area);
      expect(tape.namedSizes.map((chip) => '${chip.key}${chip.entry.text}'), [
        'Length30in',
        'Height9in',
      ]);
    });

    test('a result before the sizes adds no size: 5 × 3 = Length 20 Inch '
        'Height 9 Inch 50 Inch, then Inch, sits beside the two sizes only '
        '(the bloc opens a new tape for a number after a result, so an older '
        'chain with sizes never reaches here; the bloc test pins that)', () {
      final tape = pressed('5 × 3 = [Length] 2 0 in [Height] 9 in 5 0 in');

      expect(press(tape, 'in'), area);
      expect(tape.namedSizes.map((chip) => chip.key), ['Length', 'Height']);
    });

    test('next to Height alone the area is accepted (row 586), and a third '
        'press for a volume is refused and 50in² stays (row 619, Case 2)', () {
      final tape = pressed('[Height] 9 in 5 0 in in');

      expect(texts(tape), ['Height9in', '50in²']);
      expect(press(tape, 'in'), volume);
      expect(texts(pressed('5 0 ft ft [Height] 9 ft')), ['50ft²', 'Height9ft']);
    });

    test('row 619, Case 2 at its edges: a feet area next to an inch Height, '
        'a zero area and the largest area are refused at the third press; '
        'beside Height and a second size the second press is already '
        'refused (row 585)', () {
      for (final keys in [
        '[Height] 9 in 5 0 ft ft',
        '[Height] 9 in 0 in in',
        '[Height] 9 in 1 9 9 9 9 9 9 9 in in',
      ]) {
        expect(
          press(pressed(keys), keys.endsWith('ft') ? 'ft' : 'in'),
          volume,
          reason: keys,
        );
      }
      expect(press(pressed('[Height] 9 in [Rise] 3 in 5 0 in'), 'in'), area);
    });

    test('with no named size the press still makes an area or a volume: '
        '180 Feet Feet is 180ft², 2 Inch Inch × 3 = lands a result, and '
        'Inch three times a volume (acceptance criterion 8)', () {
      expect(texts(pressed('1 8 0 ft ft')), ['180ft²']);
      expect(pressed('1 8 0 ft ft').countedArea, isA<Area>());
      // row 336 reads this Calc as 0.04ft²; the base lands 6in², a value
      // rule outside this change (rows 336, 589), so only the result is
      // pinned here
      expect(texts(pressed('2 in in × 3')), ['2in²', '×3']);
      expect(pressed('2 in in × 3 =').chips.last, isA<ResultChip>());
      expect(texts(pressed('2 in in in')), ['2in³']);
    });

    test('a conversion is not a raise: Feet on 24in beside two named sizes '
        'still converts, and a named size raised under its own key keeps '
        'the key\'s own refusal', () {
      final sides = pressed('[Length] 2 0 in [Height] 9 in');

      expect(texts(pressed('2 4 in ft', tape: sides)), [
        'Length20in',
        'Height9in',
        '2ft 0in',
      ]);
      expect(
        press(pressed('[Width] 5 in', tape: sides), 'in'),
        isA<TapeUnitRefused>(),
      );
    });

    test('a bare chip reopened by a tap is refused as a fresh one is (rule '
        '4.5; review of 24 December): 2in beside Length, 50in beside Length '
        'and Height, 50in² beside Height, and 2in before Length', () {
      for (final (keys, index, refused) in [
        ('[Length] 3 in 2 in', 1, area),
        ('[Length] 2 0 in [Height] 9 in 5 0 in', 2, area),
        ('[Height] 9 in 5 0 in in', 1, volume),
        ('2 in [Length] 3 in', 0, area),
      ]) {
        final reopened = changed(pressed(keys).tapChip(index));

        expect(press(reopened, 'in'), refused, reason: keys);
      }
    });

    test('a reopened chip still goes on where a fresh one does: 50in beside '
        'Height alone becomes 50in², and 2in beside no size 2in²', () {
      for (final (keys, index, after) in [
        ('[Height] 9 in 5 0 in', 1, ['Height9in', '50in²']),
        ('2 in', 0, ['2in²']),
      ]) {
        final reopened = changed(pressed(keys).tapChip(index));

        expect(texts(changed(press(reopened, 'in'))), after, reason: keys);
      }
    });

    test('no named size goes with a volume on its own (rule 4.5; review of '
        '24 December): typed, converted, in board feet or from a bracket, '
        'and each of the eight keys is refused', () {
      for (final keys in [
        '2 in in in',
        '0 in in in',
        '2 in in in ft',
        '2 bf',
        '( 2 in in in (',
        '( 2 in × 2 in × 2 in (',
        '2 in in in 3 in in',
        '2 in in in 5 in × 3',
      ]) {
        expect(
          pressed(keys).pressFunctionKey('Length'),
          const TapeKeyRefused(noSize, 'Length'),
          reason: keys,
        );
      }
      for (final key in [
        'Length',
        'Width',
        'Height',
        'Rise',
        'Run',
        'Radius',
        'Diameter',
        'Diag',
      ]) {
        final volume = pressed('2 in in in');

        expect(volume.pressFunctionKey(key), TapeKeyRefused(noSize, key));
      }
    });

    test('a volume worked into a chain or before a result, one under a key, '
        'and a key that names no size go on', () {
      for (final (keys, key) in [
        ('2 in in in × 3', 'Length'),
        ('5 × 2 in in in', 'Length'),
        ('2 in in in × 3 =', 'Height'),
        ('[Cost] 2 in in in', 'Length'),
        ('2 in in in', 'Sides'),
        ('2 in in in', 'Chord'),
        ('( 2 + 3 (', 'Length'),
        ('5 × ( 2 in × 2 in × 2 in (', 'Length'),
      ]) {
        final outcome = switch (press(pressed(keys), '[$key]')) {
          TapeChanged() => 'goes on',
          final refusal => '$refusal',
        };
        expect(outcome, 'goes on', reason: '$keys, then $key');
      }
    });

    test('a value half typed after a volume is finished first: Length after '
        '2in³ and 5 Feet 3 is told what the 3 needs', () {
      expect(
        pressed('2 in in in 5 ft 3').pressFunctionKey('Length'),
        isNot(isA<TapeKeyRefused>()),
      );
    });

    test('areaOneBackspaceAway is the area ⌫ makes of the volume on its own, '
        'and Height goes on after that ⌫', () {
      for (final (keys, area) in [
        ('5 0 in in in', '50in²'),
        ('2 ft ft ft', '2ft²'),
        ('2 in in in × 3 = 5 0 in in in', '50in²'),
      ]) {
        final tape = pressed(keys);
        expect(tape.areaOneBackspaceAway, readsAs(area), reason: keys);
      }
      final lowered = pressed('5 0 in in in ⌫');
      expect(texts(lowered), ['50in²']);
      expect(texts(pressed('[Height] 9 in', tape: lowered)), [
        '50in²',
        'Height9in',
      ]);
    });

    test('areaOneBackspaceAway is null for a volume from a bracket or a '
        'converted unit, for board feet, when ⌫ reaches another chip, and when '
        'another volume stands on its own', () {
      for (final keys in [
        '( 5 0 in in in (',
        '2 7 ft ft ft yd',
        '2 bf',
        '5 0 in in in 2 in in',
        '5 0 in in',
        '5 0 in in in × 3',
        '[Cost] 5 0 in in in',
        '2 in in in 5 0 in in in',
        '2 in in in [Cost] 5 0 in in in',
      ]) {
        expect(pressed(keys).areaOneBackspaceAway, isNull, reason: keys);
      }
      expect(const Tape().areaOneBackspaceAway, isNull);
      final two = pressed('2 in in in 5 0 in in in');
      expect(changed(two.tapChip(0)).areaOneBackspaceAway, isNull);
      final areaFirst = pressed('5 0 in in 2 in in in');
      expect(areaFirst.areaOneBackspaceAway, readsAs('2in²'));
      expect(changed(areaFirst.tapChip(0)).areaOneBackspaceAway, isNull);
      final reopened = changed(pressed('5 0 in in in').tapChip(0));
      expect(reopened.areaOneBackspaceAway, readsAs('50in²'));
    });

    test('areaOneBackspaceAway reads a last chip that a tap closed, since ⌫ '
        'opens it again, and Height goes on after that ⌫', () {
      Tape closed(String keys, int index) =>
          changed(changed(pressed(keys).tapChip(index)).tapChip(index));

      final volume = closed('5 0 in in in', 0);
      expect(volume.active, isNull);
      expect(volume.areaOneBackspaceAway, readsAs('50in²'));
      expect(texts(pressed('⌫ [Height] 9 in', tape: volume)), [
        '50in²',
        'Height9in',
      ]);
      expect(closed('5 0 in in in 2 in in', 0).areaOneBackspaceAway, isNull);
    });

    test('2 Inch Inch, then Length or Width: refused at once and 2in² '
        'stays; Height 9 Inch then goes on beside it (acceptance criterion '
        '6; row 597)', () {
      final area = pressed('2 in in');

      expect(
        area.pressFunctionKey('Length'),
        const TapeKeyRefused(onlyHeight, 'Length'),
      );
      expect(
        area.pressFunctionKey('Width'),
        const TapeKeyRefused(onlyHeight, 'Width'),
      );
      expect(areaOnItsOwn(area), '2in²');
      expect(texts(pressed('2 in in [Height] 9 in')), ['2in²', 'Height9in']);
    });

    test('row 597 reads the typed area on its own wherever it stands after '
        'the last result: Length after 2in² Height 9in, after an empty '
        'Height chip renamed, after a zero area and after the largest area '
        'is refused the same way', () {
      for (final keys in [
        '2 in in [Height] 9 in',
        '2 in in [Height]',
        '0 in in',
        '1 9 9 9 9 9 9 9 ft ft',
      ]) {
        expect(
          pressed(keys).pressFunctionKey('Length'),
          const TapeKeyRefused(onlyHeight, 'Length'),
          reason: keys,
        );
      }
      expect(areaOnItsOwn(pressed('0 in in')), '0in²');
      expect(areaOnItsOwn(pressed('1 9 9 9 9 9 9 9 ft ft')), '19999999ft²');
    });

    test('a Height still half typed is finished first: Length after 50ft² '
        'and Height 9 Feet 5 is told what the 5 needs, as Pitch is, while '
        'Length on an empty Height chip is refused for the area', () {
      final halfTyped = pressed('5 0 ft ft [Height] 9 ft 5');

      expect(
        halfTyped.pressFunctionKey(DimensionKey.length.id),
        isA<TapeOutcome>()
            .having(
              (outcome) => outcome,
              'as Pitch is refused',
              halfTyped.pressFunctionKey(PlainNumberKeys.pitch),
            )
            .having(
              (outcome) => outcome,
              'not for the area',
              isNot(isA<TapeKeyRefused>()),
            ),
      );
      expect(
        pressed('5 0 ft ft [Height]').pressFunctionKey(DimensionKey.length.id),
        TapeKeyRefused(onlyHeight, DimensionKey.length.id),
      );
      expect(
        pressed(
          '5 0 in in [Height] 9 in 1 / 2',
        ).pressFunctionKey(DimensionKey.length.id),
        TapeKeyRefused(onlyHeight, DimensionKey.length.id),
      );
    });

    test('an area worked into a chain, one before a result, and one ⌫ took '
        'back to a length are not a typed area on its own: Length goes on '
        'after each', () {
      for (final keys in [
        '2 in in × 3 =',
        '2 in in × 3',
        '2 in in ⌫',
        '5 × 3 =',
        '2 in in 5 in × 3 =',
        '2 in in 5 in ÷ 0 =',
      ]) {
        final tape = pressed(keys);

        expect(tape.typedAreaOnItsOwn, isNull, reason: keys);
        expect(tape.pressFunctionKey('Length'), isA<TapeChanged>());
      }
    });

    test('a reopened area chip leaves its edit first, and Length is then '
        'refused for the area it leaves on its own', () {
      final reopened = changed(pressed('2 in in [Height] 9 in').tapChip(0));

      expect(
        reopened.pressFunctionKey('Length'),
        const TapeKeyRefused(onlyHeight, 'Length'),
      );
    });

    test('only a bare value is read: an area under a key, or one an '
        'operator leads, is not a typed area on its own, and a value under a '
        'key that takes any unit keeps its own rule beside the sizes', () {
      for (final keys in ['[Cost] 2 in in', '5 × 2 in in']) {
        expect(areaOnItsOwn(pressed(keys)), 'none', reason: keys);
      }
      expect(
        press(pressed('[Length] 2 0 in [Height] 9 in [Cost] 5 0 in'), 'in'),
        isNot(area),
      );
    });

    test('Rise, Run, Radius, Diameter and Diag are named sizes too (row '
        '619, Case 3): one of them alone, then 2 Inch Inch, is refused at '
        'the second Inch, and Length 20 Inch Radius 5 Inch sits beside two '
        'sizes', () {
      for (final key in ['Rise', 'Run', 'Radius', 'Diameter', 'Diag']) {
        final tape = pressed('[$key] 3 in 2 in');

        expect(press(tape, 'in'), area, reason: key);
        expect(texts(tape), ['${key}3in', '2in'], reason: key);
      }
      final tape = pressed('[Length] 2 0 in [Radius] 5 in 5 0 in');

      expect(press(tape, 'in'), area);
      expect(tape.namedSizes.map((chip) => chip.key), ['Length', 'Radius']);
    });

    test('Chord is not among the keys row 619 names: Chord 3 Inch, then 2 '
        'Inch Inch, still makes 2in², and Chord adds no named size', () {
      expect(texts(pressed('[Chord] 3 in 2 in in')), ['Chord3in', '2in²']);
      expect(pressed('[Chord] 3 in [Length] 2 0 in').namedSizes.length, 1);
    });

    test('a value an operator leads is multiplied, not refused: Length 3 '
        'Inch × 2 Inch Inch, Length 20 Inch Height 9 Inch × 50 Inch Inch '
        'and Height 9 Inch × 50 Inch Inch Inch all go on', () {
      expect(texts(pressed('[Length] 3 in × 2 in in')), ['Length3in', '×2in²']);
      expect(texts(pressed('[Length] 2 0 in [Height] 9 in × 5 0 in in')), [
        'Length20in',
        'Height9in',
        '×50in²',
      ]);
      expect(texts(pressed('[Height] 9 in × 5 0 in in in')), [
        'Height9in',
        '×50in³',
      ]);
    });

    for (final key in ['Rise', 'Run', 'Radius', 'Diameter', 'Diag']) {
      test('2 Inch Inch, then $key: refused at once as Length is, and 2in² '
          'stays, since only Height goes with a typed area (row 619, Case 3 '
          'names $key a named size; R2, review of 17 December)', () {
        final area = pressed('2 in in');

        expect(area.pressFunctionKey(key), TapeKeyRefused(onlyHeight, key));
        expect(areaOnItsOwn(area), '2in²');
      });
    }

    test('Height after a typed area still goes on, and Sides, a plain '
        'number, is no named size: both are accepted after 2 Inch Inch', () {
      for (final key in ['Height', 'Sides']) {
        expect(
          pressed('2 in in').pressFunctionKey(key),
          isA<TapeChanged>(),
          reason: key,
        );
      }
    });

    test('sidesOfAnArea keeps Length, Width and Height of the named sizes, '
        'in tape order (row 585): Rise, Run, Radius, Diameter and Diag make '
        'no area', () {
      String sides(String keys) =>
          pressed(keys).sidesOfAnArea.map((chip) => chip.key).join(' ');

      expect(const Tape().sidesOfAnArea, isEmpty);
      expect(
        sides('[Rise] 3 in [Height] 9 in [Run] 4 in [Width] 2 in'),
        'Height Width',
      );
      expect(sides('[Length] 2 in [Diag] 5 in'), 'Length');
      expect(sides('[Radius] 3 in [Diameter] 5 in'), '');
    });

    String volumeOf(Tape tape) => switch (tape.volumeWithHeight) {
      (:final volume, :final typed) => formatter.format(volume, typed: typed),
      null => 'none',
    };

    test('volumeWithHeight is the typed area times Height, in either order '
        'and in the unit it lands in: in³ from inches (row 589), ft³ when '
        'one of the two is in feet and yd³ from 27ft³ on, m³ from metres, '
        'with the most decimals typed in either of the two (CA-1640)', () {
      for (final (keys, made) in [
        ('[Height] 9 in 5 0 in in', '450in³'),
        ('2 in in [Height] 9 in', '18in³'),
        ('5 0 in in [Height] 9 in 1 / 2 in', '475in³'),
        ('5 0 in in [Height] 1 / 2 in', '25in³'),
        ('5 0 in in [Height] 1 ft 2 in', '0.41ft³'),
        ('5 0 ft ft [Height] 9 ft', '16.67yd³'),
        ('[Height] 9 in 5 0 ft ft', '1.39yd³'),
        ('2 ft ft [Height] 1 3 ft', '26ft³'),
        ('3 ft ft [Height] 9 ft', '1yd³'),
        ('5 0 in in [Height] 9 ft', '3.13ft³'),
        ('2 m m [Height] 3 m', '6m³'),
        ('1 m m [Height] 1 . 1 2 5 m', '1.125m³'),
        ('1 . 1 2 5 m m [Height] 1 . 5 m', '1.688m³'),
        ('5 0 ft ft [Height] 1 . 1 2 5 ft', '2.083yd³'),
        ('0 in in [Height] 9 in', '0in³'),
      ]) {
        expect(volumeOf(pressed(keys)), made, reason: keys);
      }
    });

    test(
      'volumeWithHeight names a volume up to the limit, and none above it, '
      'since no number above the limit is shown (Section 5, "Too large")',
      () {
        for (final (keys, made) in [
          ('1 9 9 9 9 9 9 9 ft ft [Height] 2 7 ft', '19,999,999yd³'),
          ('1 0 0 0 0 0 0 in in [Height] 1 9 in', '19,000,000in³'),
          ('9 9 9 9 9 9 9 . 9 9 5 m m [Height] 2 m', '19,999,999.99m³'),
        ]) {
          expect(volumeOf(pressed(keys)), made, reason: keys);
        }
        for (final keys in [
          '1 9 9 9 9 9 9 9 ft ft [Height] 2 8 ft',
          '1 0 0 0 0 0 0 in in [Height] 2 0 in',
          '1 9 9 9 9 9 9 9 m m [Height] 1 9 9 9 9 9 9 9 m',
          '9 9 9 9 9 9 9 . 9 9 7 m m [Height] 2 m',
        ]) {
          expect(pressed(keys).volumeWithHeight, isNull, reason: keys);
        }
      },
    );

    test('volumeWithHeight needs a typed area on its own and a finished '
        'Height, and nothing else on the tape', () {
      for (final keys in [
        '[Height] 9 in',
        '2 in in',
        '2 in in [Height]',
        '2 in in [Height] 9',
        '2 in in × 3 [Height] 9 in',
        '[Chord] 9 in 2 in in',
        '2 in in [Height] 9 in × 3',
        '[Height] 9 in + 3 in 5 0 in in',
        '3 in − [Height] 9 in 2 in in',
        '2 in in [Height] 9 in 5 in × 3',
        '2 in in [Height] 9 in 5 in ×',
        '[Height] 9 in 2 in in 7 in + 1 in',
        '7 in in [Height] 2 0 in ( 2 + 3 (',
        '5 0 ft ft [Height] 9 ft [SIN] 3 0',
        '5 0 ft ft [Height] 9 ft [Pitch] 6',
        '2 ft × 3 ft = + 1 ft ft 5 0 ft ft [Height] 9 ft',
        '5 0 ft ft [Sides] 6 . 5 [Height] 9 ft',
      ]) {
        expect(pressed(keys).volumeWithHeight, isNull, reason: keys);
      }
      final besideASecondSize = Tape(
        chips: [
          ...pressed('[Height] 9 in').chips,
          ...pressed('[Rise] 3 in').chips,
          ...pressed('2 in in').chips,
        ],
      );
      expect(areaOnItsOwn(besideASecondSize), '2in²');
      expect(besideASecondSize.volumeWithHeight, isNull);
      final besideRiseAlone = Tape(
        chips: [...pressed('[Rise] 3 in').chips, ...pressed('2 in in').chips],
      );
      expect(areaOnItsOwn(besideRiseAlone), '2in²');
      expect(besideRiseAlone.volumeWithHeight, isNull);
    });

    test('readForANewChip closes 9in 1/2 as 9-1/2in and seals an open edit, so '
        'an answer the edit made stale is gone', () {
      final halfInch = pressed('5 0 in in [Height] 9 in 1 / 2');
      expect(halfInch.volumeWithHeight, isNull);
      expect(texts(halfInch.readForANewChip), ['50in²', 'Height9-1/2in']);
      expect(halfInch.readForANewChip.volumeWithHeight, isNotNull);

      final waiting = pressed('2 in in [Height] 9 in 5 in ×');
      expect(waiting.readForANewChip.volumeWithHeight, isNull);

      final pitched = pressed('2 in in [Height] 9 in [Pitch] 6 [Pitch]');
      final stale = pressed('⌫ 9 9', tape: changed(pitched.tapChip(2)));
      expect(stale.chips.last, isA<ResultChip>());
      expect(stale.typedAreaOnItsOwn, isNull);
      final sealed = stale.readForANewChip;
      expect(sealed.editing, isNull);
      expect(areaOnItsOwn(sealed), '2in²');
    });

    test('namedSizes lists the finished length under each key, the last '
        'one winning, in the order the keys first appear, and leaves out a '
        'bare value, a count and a value still typed', () {
      expect(const Tape().namedSizes, isEmpty);
      String named(String keys, {Tape tape = const Tape()}) => pressed(
        keys,
        tape: tape,
      ).namedSizes.map((chip) => '${chip.key}${chip.entry.text}').join(' ');

      expect(named('5 in [Width] 1 0 ft [Length] 2'), 'Width10ft');
      expect(named('[Width] 1 0 ft [Sides] 6'), 'Width10ft');
      expect(
        named('[Width] 1 0 ft [Sides] 6 [Length] 2 ft'),
        'Width10ft Length2ft',
      );
      expect(named('[Width] 1 0 ft [Length] 1 2 ft 5'), 'Width10ft');
      final plainNumberUnderLength = changed(
        changed(
          const Tape().pressFunctionKey('Length', keyWantsUnit: false),
        ).typeDigit('5'),
      );
      expect(
        named('[Width] 1 0 ft', tape: plainNumberUnderLength),
        'Width10ft',
      );
      expect(named('[Height] 9 in [Length] 2 0 in'), 'Height9in Length20in');
      expect(named('[Diag] 5 in [Run] 4 ft'), 'Diag5in Run4ft');
      expect(
        named('[Length] 2 0 in [Height] 9 in [Length] 3 0 in'),
        'Length30in Height9in',
      );
    });
  });
}
