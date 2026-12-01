import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

/// The value of the display a rate could price (CA-1633): the arbiter names
/// it whether or not a price is saved, so the app knows when to read the
/// stores, and the Cost chip prices that same value.
void main() {
  const arbiter = Arbiter();
  const formatter = QuantityFormatter();
  const noPrices = TradeStores();
  const prices = TradeStores(
    rates: [
      CostRate(unit: RateUnit.squareFoot, dollars: 12.3),
      CostRate(unit: RateUnit.squareMetre, dollars: 132),
      CostRate(unit: RateUnit.cubicYard, dollars: 150),
      CostRate(unit: RateUnit.sheet, dollars: 14.5),
    ],
  );

  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'yd' => current.pressUnit(Unit.yard),
        'm' => current.pressUnit(Unit.metre),
        'cm' => current.pressUnit(Unit.centimetre),
        'mm' => current.pressUnit(Unit.millimetre),
        'in' => current.pressUnit(Unit.inch),
        'acre' => current.pressUnit(Unit.acre),
        'lbs' => current.pressUnit(Unit.pound),
        'bf' => current.pressUnit(Unit.boardFoot),
        '×' => current.pressOperator(Operator.multiply),
        '=' => current.pressEquals(),
        '(' => current.pressBracket(),
        'tap0' => current.tapChip(0),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  Tape landed(Tape tape, String key, Quantity value) =>
      switch (tape.landAnswer(key, value)) {
        TapeChanged(:final tape) => tape,
        _ => tape,
      };

  List<String> costs(Tape tape) => [
    for (final offer in arbiter.arbitrate(tape, prices).offers)
      if (offer.kind == StripOfferKind.cost) formatter.format(offer.value),
  ];

  group('Arbitration.pricedValue', () {
    test('names an area, a volume and board feet, typed or worked out, with '
        'no price saved', () {
      for (final keys in const [
        '2 0 0 ft × 8 0 ft =',
        '1 8 0 ft ft',
        '1 7 5 0 . 7 yd yd yd',
        '5 6 bf',
      ]) {
        final tape = pressed(keys);

        expect(
          arbiter.arbitrate(tape, noPrices).pricedValue,
          switch (tape.pricedChip) {
            ResultChip(:final value) => value,
            final ValueChip chip => chip.value(tape.parser),
            _ => null,
          },
          reason: keys,
        );
        expect(
          arbiter.arbitrate(tape, noPrices).pricedValue,
          isNotNull,
          reason: keys,
        );
      }
    });

    test('names a sheet count but no other bare number', () {
      final count = landed(
        pressed('1 8 0 ft ft'),
        Trade.drywall.resultKey,
        const Scalar(5.63),
      );

      expect(
        arbiter.arbitrate(count, noPrices).pricedValue,
        const Scalar(5.63),
      );
      expect(
        arbiter.arbitrate(pressed('1 2 × 1 3 ='), noPrices).pricedValue,
        isNull,
      );
      expect(arbiter.arbitrate(pressed('7 8'), noPrices).pricedValue, isNull);
    });

    test('names nothing for a length, a weight, a value an operator leads, '
        'an empty tape or a cost, which is priced no further', () {
      for (final keys in const ['[Length] 2 2 ft', '7 8 lbs', '2 × 9 ft ft']) {
        expect(
          arbiter.arbitrate(pressed(keys), noPrices).pricedValue,
          isNull,
          reason: keys,
        );
      }
      expect(arbiter.arbitrate(const Tape(), noPrices).pricedValue, isNull);
      expect(
        arbiter
            .arbitrate(
              landed(
                pressed('2 0 0 ft × 8 0 ft ='),
                MaterialCost.key,
                const Money(19680000),
              ),
              prices,
            )
            .pricedValue,
        isNull,
      );
    });

    test('stays while an open bracket keeps the strip silent, and goes while '
        'an earlier chip is open', () {
      final open = arbiter.arbitrate(pressed('( 1 8 0 ft ft'), prices);
      expect(open.silence, StripSilence.openBracket);
      expect(open.pricedValue, isA<Area>());
      expect(open.offers, isEmpty);

      final edited = pressed('2 0 0 ft × 8 0 ft = tap0');
      expect(edited.isAnEarlierChipOpen, isTrue);
      expect(arbiter.arbitrate(edited, prices).pricedValue, isNull);
      expect(costs(edited), isEmpty);
    });
  });

  test('two arbitrations that differ only in the value a rate could price are '
      'not equal', () {
    const none = Arbitration(rung: LadderRung.none, trace: []);

    expect(
      none,
      isNot(
        const Arbitration(
          rung: LadderRung.none,
          trace: [],
          pricedValue: Scalar(5),
        ),
      ),
    );
  });

  group('the Cost chip prices that value', () {
    test('an answer a unit key writes in acres, cm² or in³ keeps its cost and '
        'stays the priced value (rows 331 and 624)', () {
      for (final (keys, cost) in const [
        ('2 0 0 ft × 8 0 ft = acre', '\$196,800.00'),
        ('2 0 0 ft × 8 0 ft = cm', '\$196,800.00'),
        ('5 0 ft ft × 9 ft = in', '\$2,500.50'),
      ]) {
        final tape = pressed(keys);

        expect(costs(tape), [cost], reason: keys);
        expect(
          arbiter.arbitrate(tape, noPrices).pricedValue,
          isNotNull,
          reason: keys,
        );
      }
    });

    test('300 mm × 400 mm = is priced through the m² price (row 677)', () {
      const metric = Tape(
        preferences: CalculatorPreferences(system: MeasurementSystem.metric),
      );

      expect(costs(pressed('3 0 0 mm × 4 0 0 mm =', tape: metric)), [
        '\$15.84',
      ]);
    });
  });
}
