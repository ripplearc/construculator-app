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
      if (key.isEmpty) continue;
      current = changed(switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'm' => current.pressUnit(Unit.metre),
        'lbs' => current.pressUnit(Unit.pound),
        'kg' => current.pressUnit(Unit.kilogram),
        'ton' => current.pressUnit(Unit.ton),
        'bf' => current.pressUnit(Unit.boardFoot),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '=' => current.pressEquals(),
        '/' => current.typeFraction(),
        '⌫' => current.backspace(),
        _ when key.startsWith('tap:') => current.tapChip(
          int.parse(key.substring(4)),
        ),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
          keyWantsUnit: !PlainNumberKeys.all.contains(
            key.substring(1, key.length - 1),
          ),
          readsDegrees: key == '[${PlainNumberKeys.pitch}]',
        ),
        _ => current.typeDigit(key),
      });
    }
    return current;
  }

  String shown(Tape tape) => switch (tape.chips.last) {
    ResultChip(:final value) => tape.formatter.format(value),
    ErrorChip(:final error) => error.name,
    final chip => fail('$chip is no result'),
  };

  group('an edit that gives a result another kind of value writes it in the '
      'default unit for that kind (decision tree rows 413 and 575)', () {
    test('row 575: 10 Feet × 2 = then Inch is 240in; ×2 emptied and typed '
        'as 2 Feet, then tapped again, gives 20ft², never 2,880in²', () {
      final inches = press(const Tape(), '1 0 ft × 2 = in');
      expect(shown(inches), '240in');

      expect(shown(press(inches, 'tap:1 ⌫ 2 ft tap:1')), '20ft²');
    });

    for (final (made, unit, edit, text) in const [
      ('1 2 × 5 ft =', 'in', 'tap:0 ft tap:0', '60ft²'),
      ('1 0 ft × 2 =', 'yd', 'tap:1 ft tap:1', '20ft²'),
      ('1 0 ft ft × 2 =', 'in', 'tap:1 ft tap:1', '20ft³'),
      ('1 0 0 ft ft × 2 =', 'in', 'tap:1 ft tap:1', '7.41yd³'),
      ('1 0 ft × 2 ft =', 'in', 'tap:1 ⌫ tap:1', '20ft 0in'),
      ('5 lbs × 2 =', 'kg', 'tap:0 ⌫ ft tap:0', '10ft 0in'),
      ('5 lbs × 2 =', 'kg', 'tap:0 ⌫ tap:0', '10'),
    ]) {
      test('$made then $unit, then $edit reads $text, and leaves the tape as '
          'if $unit had never been pressed', () {
        final edited = press(const Tape(), '$made $unit $edit');

        expect(shown(edited), text);
        expect(edited, press(const Tape(), '$made $edit'));
      });
    }

    test('the unit is forgotten for good: a second edit that stays an area '
        'reads in ft² too, and one that goes back to a length in feet', () {
      final area = press(const Tape(), '1 0 ft × 2 = in tap:1 ft tap:1');

      expect(shown(press(area, 'tap:0 ⌫ ⌫ 2 ft tap:0')), '24ft²');
      expect(shown(press(area, 'tap:1 ⌫ tap:1')), '20ft 0in');
    });

    test('a unit key pressed on the new kind of value counts for it, and '
        'the next edit keeps it', () {
      final yards = press(const Tape(), '1 0 ft × 9 = in tap:1 ft tap:1 yd');
      expect(shown(yards), '10yd²');

      expect(shown(press(yards, 'tap:0 ⌫ ⌫ ⌫ 2 0 ft tap:0')), '20yd²');
    });

    test('a value half typed is not the end of the edit: 100ft² ÷ 5 Feet in '
        'inches, with the 5 Feet typed again as 4 Feet, reads 25ft² at the '
        '4 and 300in at the Feet', () {
      final inches = press(const Tape(), '1 0 0 ft ft ÷ 5 ft = in');
      expect(shown(inches), '240in');

      final half = press(inches, 'tap:1 ⌫ ⌫ 4');
      expect(shown(half), '25ft²');
      final halfTyped = half.chips.last as ResultChip;
      expect(halfTyped.readIn, Unit.inch);
      expect(halfTyped.readInDimension, Dimension.length);
      expect(press(inches, 'tap:1 tap:1'), inches);

      final plain = press(const Tape(), '1 0 0 ft ft ÷ 5 ft = tap:1 ⌫ ⌫ 4');
      expect((plain.chips.last as ResultChip).readInDimension, isNull);

      expect(shown(press(half, 'ft')), '300in');
      expect(shown(press(half, 'ft tap:1')), '300in');
    });

    test('a new System of units moves the new value as it moves any result '
        'whose unit it picked: 12 Feet × 3 in yards, the 3 made 3 metres', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      const edit = 'tap:1 m tap:1';
      final picked = press(const Tape(), '1 2 ft × 3 = yd $edit');
      final plain = press(const Tape(), '1 2 ft × 3 = $edit');

      expect(shown(picked), endsWith('ft²'));
      expect(shown(picked.withPreferences(metric)), endsWith('m²'));
      expect(picked.withPreferences(metric), plain.withPreferences(metric));
    });

    test('row 413: 60in with ÷2 made ÷0 is Division by zero, and ÷4 after '
        'it is 30in, never 2ft 6in', () {
      final broken = press(const Tape(), '1 0 ft ÷ 2 = in tap:1 ⌫ 0 tap:1');
      expect(broken.chips[1], isA<ErrorChip>());

      expect(shown(press(broken, '4 tap:2')), '30in');
    });

    test('÷ 0 typed twice keeps the kind as well: 10ft² ÷ 2 Feet in inches, '
        'made ÷ 0, ÷ 0 again and then ÷ 2, reads 5ft²', () {
      final mended = press(
        const Tape(),
        '1 0 ft ft ÷ 2 ft = in tap:1 ⌫ ⌫ 0 = 0 = 2 =',
      );

      expect(shown(mended), '5ft²');
    });

    test('an error chip that does not say the kind keeps its unit for every '
        'kind the unit can write', () {
      const broken = Tape(
        chips: [
          ValueChip(
            entry: EntryBuffer([
              Token(digits: '10', unit: Unit.foot, power: 2),
            ]),
          ),
          ErrorChip(CalculationError.divisionByZero, readIn: Unit.inch),
          ValueChip(operator: Operator.divide, isActive: true, isEditing: true),
        ],
      );

      expect(shown(press(broken, '2 =')), '720in²');
    });

    test('chips that differ only in the kind the unit was picked for are not '
        'the same', () {
      const area = Area(1);
      expect(
        const ResultChip(key: 'Calc', value: area, readIn: Unit.inch),
        isNot(
          const ResultChip(
            key: 'Calc',
            value: area,
            readIn: Unit.inch,
            readInDimension: Dimension.length,
          ),
        ),
      );
      expect(
        const ErrorChip(CalculationError.dimensionError, readIn: Unit.inch),
        isNot(
          const ErrorChip(
            CalculationError.dimensionError,
            readIn: Unit.inch,
            readInDimension: Dimension.length,
          ),
        ),
      );
    });

    for (final (made, unit, repair, text) in const [
      ('1 0 ft ft ÷ 2 ft =', 'in', '2', '5ft²'),
      ('1 0 ft ft ft ÷ 2 ft =', 'in', '2', '5ft³'),
      ('1 0 ft ÷ 2 =', 'in', '4 ft', '2.5'),
    ]) {
      test('row 413: $made then $unit, ÷ 0 and then ÷ $repair reads $text: '
          'an error keeps the kind the unit was picked for', () {
        final zero = made.contains('÷ 2 ft') ? '⌫ ⌫ 0' : '⌫ 0';
        final edit = 'tap:1 $zero = $repair =';
        final mended = press(const Tape(), '$made $unit $edit');

        expect(shown(mended), text);
        expect(mended, press(const Tape(), '$made $edit'));
      });
    }

    test('an error an edit left in the place of the result keeps the kind '
        'too: 10 Feet + 2 Feet in inches, broken, comes back as 156in for a '
        'length and as a plain 12 for a number', () {
      const breaking = 'tap:1 ⌫ tap:1';
      final broken = press(const Tape(), '1 0 ft + 2 ft = in $breaking');
      expect(shown(broken), 'dimensionError');
      expect(shown(press(broken, 'tap:1 ⌫ 3 ft tap:1')), '156in');

      const toNumbers = 'tap:0 ⌫ tap:0';
      final number = press(broken, toNumbers);
      expect(shown(number), '12');
      expect(
        number,
        press(const Tape(), '1 0 ft + 2 ft = $breaking $toNumbers'),
      );
      expect(press(broken, 'tap:0 tap:0'), broken);
    });

    test('a result an edit made too large for inches keeps the kind too: 1,000 '
        'Feet × 2 in inches, made × 2000, reads 2000000ft 0in (CA-1571), then '
        '2,000,000ft² for × 2000 Feet and 24,000in for × 2', () {
      final moved = press(
        const Tape(),
        '1 0 0 0 ft × 2 = in tap:1 0 0 0 tap:1',
      );
      expect(shown(moved), '2000000ft 0in');

      expect(shown(press(moved, 'tap:1 ft tap:1')), '2,000,000ft²');
      expect(shown(press(moved, 'tap:1 ⌫ ⌫ ⌫ tap:1')), '24,000in');
    });
  });
}
