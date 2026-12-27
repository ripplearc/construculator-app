import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape press(Tape tape, String keys) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = changed(switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'cm' => current.pressUnit(Unit.centimetre),
        'm' => current.pressUnit(Unit.metre),
        '/' => current.typeFraction(),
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
        ValueChip(:final key, :final entry) => '${key ?? ''}${entry.text}',
        ResultChip(:final key) => key,
        ErrorChip(:final error) => error.name,
        BracketChip(:final expression) => expression,
      },
  ];

  group('a number typed after feet waits for Inch or = (rule 4.5; '
      'decision tree rows 77, 101, 337 and 547; CA-1581)', () {
    EntryBuffer typedIn(Tape tape) => switch (tape.active) {
      final chip? => chip.entry,
      null => throw StateError('no chip is being typed'),
    };

    test('row 101: 12 Feet 5 then Feet is refused with the part waiting '
        'for Inch, and 12ft 5 stays; = still lands Calc 12ft 5in (row '
        '79)', () {
      final five = press(const Tape(), '1 2 ft 5');
      expect(
        five.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
      );
      expect(texts(five), ['12ft 5']);
      expect(typedIn(five).openPartUnit, Unit.inch);
      expect(typedIn(five).openInchPartFitsAFoot, isTrue);
      expect(texts(changed(five.pressEquals())), ['12ft 5in', 'Calc']);
    });

    test('row 337: Length 12 Feet Width 10 Feet 8 then Feet is refused '
        'with no new chip, and = lands Width 10ft 8in (row 79)', () {
      final width = press(const Tape(), '[Length] 1 2 ft [Width] 1 0 ft 8');
      expect(
        width.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
      );
      expect(texts(width), ['Length12ft', 'Width10ft 8']);
      expect(typedIn(width).openInchPartFitsAFoot, isTrue);
      expect(texts(changed(width.pressEquals())), [
        'Length12ft',
        'Width10ft 8in',
      ]);
    });

    test('row 547: Length 20 Feet Height 9 Feet 50 then Feet is refused '
        'and 9ft 50 stays; Inch then carries it to Height 13ft 2in, and '
        'no loose 50ft² is made', () {
      final height = press(const Tape(), '[Length] 2 0 ft [Height] 9 ft 5 0');
      expect(
        height.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
      );
      expect(texts(height), ['Length20ft', 'Height9ft 50']);
      expect(typedIn(height).openInchPartFitsAFoot, isFalse);
      final carried = height.pressUnit(Unit.inch);
      expect(
        carried,
        isA<TapeChanged>()
            .having((outcome) => texts(outcome.tape), 'texts', [
              'Length20ft',
              'Height13ft 2in',
            ])
            .having(
              (outcome) => outcome.notice,
              'notice',
              TapeNotice.carriedOver,
            ),
      );
      expect(changed(carried).namedSizes, hasLength(2));
    });

    test('row 77: 12 Feet 55 then = is refused as a part too large to '
        'close, and 12ft 55 stays; an inch part of exactly 12 the same', () {
      final fiftyFive = press(const Tape(), '1 2 ft 5 5');
      expect(
        fiftyFive.pressEquals(),
        const TapeRefused(TapeRefusal.partTooLargeToClose),
      );
      expect(texts(fiftyFive), ['12ft 55']);
      expect(
        press(const Tape(), '[Width] 1 2 ft 1 2').pressEquals(),
        const TapeRefused(TapeRefusal.partTooLargeToClose),
      );
      expect(
        press(const Tape(), '1 2 ft 1 1 . 9 9').pressEquals(),
        isA<TapeChanged>(),
        reason: 'under a foot the part closes',
      );
      expect(
        press(const Tape(), '1 2 . 5 ft 5 5').pressEquals(),
        const TapeRefused(TapeRefusal.partTooLargeToClose),
        reason:
            'after decimal feet the typed number decides, as in the '
            'prototype',
      );
      expect(
        press(const Tape(), '[Width] 1 0 . 5 ft 1 2').pressEquals(),
        const TapeRefused(TapeRefusal.partTooLargeToClose),
      );
    });

    test('the part waits for the unit below its own: Feet after yards, cm '
        'after metres, mm after centimetres; nothing waits on a bare '
        'number, a finished value, a fraction or a decimal foot alone', () {
      Unit? waits(String keys) =>
          typedIn(press(const Tape(), keys)).openPartUnit;
      expect(waits('3 yd 2'), Unit.foot);
      expect(waits('1 m 5'), Unit.centimetre);
      expect(waits('1 m 5 cm 3'), Unit.millimetre);
      expect(waits('1 2 . 5 ft 3'), Unit.inch);
      expect(waits('1 2'), isNull);
      expect(waits('1 2 ft'), isNull);
      expect(waits('1 2 ft 5 in'), isNull);
      expect(waits('1 2 ft 1 / 2'), isNull);
      expect(waits('5 in 3'), isNull, reason: 'inches take no part');
      expect(waits('1 m 5').toString(), 'Unit.centimetre');
      expect(
        typedIn(press(const Tape(), '1 m 5')).openInchPartFitsAFoot,
        isFalse,
        reason: 'only an inch part under a foot closes on =',
      );
    });

    test('a metre part is refused the same way under every other key, and '
        '= does not close it; inside a bracket = leaves 12ft 5 as typed '
        '(row 28)', () {
      final metres = press(const Tape(), '1 m 5');
      expect(
        metres.pressUnit(Unit.foot),
        const TapeEntryRefused(EntryRefusal.compoundPartNeedsItsUnit),
      );
      expect(
        metres.pressEquals(),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
      final inBracket = press(changed(const Tape().pressBracket()), '1 2 ft 5');
      expect(
        inBracket.pressEquals(),
        const TapeRefused(TapeRefusal.finishThisValueFirst),
      );
      expect(texts(inBracket), ['(12ft 5']);
    });
  });
}
