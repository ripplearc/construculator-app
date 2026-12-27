import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    'm' => unit(tape, Unit.metre),
    'mm' => unit(tape, Unit.millimetre),
    'ton' => unit(tape, Unit.ton),
    'lbs' => unit(tape, Unit.pound),
    '+' => tape.pressOperator(Operator.add),
    '×' => tape.pressOperator(Operator.multiply),
    '÷' => tape.pressOperator(Operator.divide),
    '=' => tape.pressEquals(),
    '/' => tape.typeFraction(),
    '⌫' => tape.backspace(),
    '(' => tape.pressBracket(),
    '[SIN]' => tape.pressTrigKey(TrigFunction.sine),
    '[COS]' => tape.pressTrigKey(TrigFunction.cosine),
    '[TAN]' => tape.pressTrigKey(TrigFunction.tangent),
    '[ASIN]' => tape.pressTrigKey(TrigFunction.arcsine),
    '[ACOS]' => tape.pressTrigKey(TrigFunction.arccosine),
    '[DMS]' => tape.pressDmsKey(),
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

  PieceSize sheet(int width, int height) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
  );

  /// [tape] with the count of its counted area at [size] accepted, as a
  /// tap on the strip's chip lands it.
  Tape count(Tape tape, PieceSize size, {Trade trade = Trade.drywall}) {
    final made = const Trades().countsFor(trade, tape.countedArea!, [size]);
    return changed(
      tape.landAnswer(trade.resultKey, made.single.value, size: size),
    );
  }

  group('No result above 19,999,999.99 on the tape (CA-1201)', () {
    test(
      'a result converted past the limit in the new unit is refused as '
      'Too large and stays in the unit it had (Section 5.1; CA-1201 X01)',
      () {
        const tooLarge = TapeEntryRefused(EntryRefusal.tooLarge);
        final feet = press(const Tape(), '2000000 ft × 1 =');
        expect(feet.pressUnit(Unit.inch), tooLarge);
        expect(feet.chips.last, isA<ResultChip>());
        final cubic = press(const Tape(), '9007200 m m m × 1 =');
        expect(cubic.pressUnit(Unit.millimetre), tooLarge);
        expect(
          (cubic.chips.last as ResultChip).value,
          isA<Volume>().having((v) => v.unit, 'unit', Unit.metre),
        );
        final edge = press(const Tape(), '1666666 ft × 1 =');
        expect(edge.pressUnit(Unit.inch), isA<TapeChanged>());
        expect(
          press(const Tape(), '1666667 ft × 1 =').pressUnit(Unit.inch),
          tooLarge,
          reason: '1,666,667ft is 20,000,004in, one step past the limit',
        );
        final small = press(const Tape(), '100 m × 1 = mm');
        expect(
          (small.chips.last as ResultChip).value,
          isA<Length>().having((l) => l.unit, 'unit', Unit.millimetre),
        );
      },
    );

    test('a rule answer read in a smaller unit, or a pitch in its spelling, '
        'stands while the edit is open, and is removed and named when it is '
        'above the limit there', () {
      final area = press(
        land(press(const Tape(), '[Length] 1 0 0 ft [Width] 1 0 0 ft'), 'Area'),
        'in',
      );
      expect(texts(area).last, 'Area1,440,000in²');
      const steep = '⌫ ⌫ 8 9 . 9 9 9 9 9 9 9';
      const steeper = '$steep 9 9 9 9 9';
      for (final (name, landed, edit) in [
        ('Area', area, 'tap:0 ⌫ 0 0 ft'),
        for (final edit in [steep, steeper]) ...[
          (
            'Pitch-grade',
            press(const Tape(), '[Pitch] 4 5 [Pitch] [Pitch] [Pitch]'),
            'tap:0 $edit',
          ),
          (
            'Pitch-rise per 12in run',
            press(const Tape(), '[Pitch] 4 5 [Pitch]'),
            'tap:0 $edit',
          ),
        ],
        (
          'Pitch-grade',
          press(const Tape(), '[Rise] 1 in [Run] 1 in [Pitch] [Pitch] [Pitch]'),
          'tap:0 ⌫ ⌫ 1 9 9 9 9 9 9 9 ft',
        ),
      ]) {
        expect((landed.chips.last as ResultChip).key, name);
        final open = press(landed, edit);
        final shown = (open.chips.last as ResultChip).value;
        expect(formatter.isTooLarge(shown), isFalse, reason: '$name $edit');
        final sealed = open.tapChip(0) as TapeChanged;
        expect(
          sealed.tape.chips.whereType<ResultChip>(),
          isEmpty,
          reason: '$name $edit',
        );
        expect(sealed.removed, [name], reason: edit);
      }
    });

    test('a tape saved with results above the limit shows them as Too large, '
        'one that no number can write included, and leaves the others', () {
      const two = ResultChip(key: Tape.calcKey, value: Scalar(2));
      const huge = ResultChip(key: Tape.calcKey, value: Scalar(1e20));
      const past = ResultChip(key: 'Tangent', value: Scalar(20000000));
      const saved = Tape(
        chips: [two, huge, past, ErrorChip(CalculationError.dimensionError)],
      );
      expect(saved.withTooLargeResultsMarked.chips, const [
        two,
        ErrorChip(CalculationError.outOfRange, replacesAResult: true),
        ErrorChip(
          CalculationError.outOfRange,
          replacesAResult: true,
          trigKey: 'Tangent',
        ),
        ErrorChip(CalculationError.dimensionError),
      ]);
    });

    test('a count an edit takes above the limit goes, and '
        'the edit names it (Section 5.3)', () {
      final counted = count(lengthWidthArea(), sheet(1, 1));
      expect(texts(counted).last, startsWith('Number of sheets'));

      final sealed =
          press(counted, 'tap:0 ⌫ ⌫ 9 9 9 9 9 ft').tapChip(0) as TapeChanged;

      expect(sealed.removed, ['Number of sheets']);
      expect(sealed.tape.acceptedCounts, isEmpty);
    });

    test('a count that a smaller size takes above the limit, or a size with '
        'no face takes away, goes and is named, and the area stays', () {
      final counted = count(
        press(const Tape(), '4 0 0 0 0 0 0 ft ft'),
        sheet(48, 96),
      );

      final kept = counted.withLastCountAt(sheet(6, 6))! as TapeChanged;
      expect(texts(kept.tape).last, 'Number of sheets16,000,000.00');
      expect(kept.removed, isEmpty);
      expect(kept.notice, isNull);
      for (final size in [sheet(3, 3), sheet(0, 100)]) {
        final gone = counted.withLastCountAt(size)! as TapeChanged;

        expect(texts(gone.tape), ['4000000ft²']);
        expect(gone.notice, TapeNotice.resultRemoved);
        expect(gone.removed, ['Number of sheets']);
      }
    });
  });
}
