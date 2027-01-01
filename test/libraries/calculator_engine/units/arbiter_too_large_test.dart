import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = QuantityFormatter();

  PieceSize sheet(int width, int height) => PieceSize(
    width: Length(width * Length.ticksPerInch, unit: Unit.inch),
    height: Length(height * Length.ticksPerInch, unit: Unit.inch),
  );

  final stores = TradeStores(
    sheetSizes: [sheet(48, 96), sheet(48, 108), sheet(48, 120)],
    masonrySizes: [sheet(8, 16), sheet(4, 8)],
    densities: const [NamedDensity(name: 'concrete', poundsPerCubicYard: 4050)],
    rates: const [CostRate(unit: RateUnit.sheet, dollars: 12)],
  );

  Tape changed(TapeOutcome outcome) {
    if (outcome case TapeChanged(:final tape)) return tape;
    throw StateError('expected the tape to change, got $outcome');
  }

  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      current = switch (key) {
        'ft' => changed(current.pressUnit(Unit.foot)),
        'in' => changed(current.pressUnit(Unit.inch)),
        'yd' => changed(current.pressUnit(Unit.yard)),
        '×' => changed(current.pressOperator(Operator.multiply)),
        '=' => changed(current.pressEquals()),
        '[Drywal]' => changed(current.pressTradeKey(Trade.drywall)!),
        _ when key.startsWith('[') => changed(
          current.pressFunctionKey(key.substring(1, key.length - 1)),
        ),
        _ =>
          key
              .split('')
              .fold(
                current,
                (tape, digit) => changed(
                  digit == '/' ? tape.typeFraction() : tape.typeDigit(digit),
                ),
              ),
      };
    }
    return current;
  }

  List<String> offered(Tape tape, {TradeStores? from}) => [
    for (final offer in const Arbiter().arbitrate(tape, from ?? stores).offers)
      '${offer.key} ${formatter.format(offer.value)}',
  ];

  group('an offer over 19,999,999.99 (CA-1571; Section 5.3; decision C3 of 18 '
      'December 2026: "the strip hides every over-limit offer")', () {
    for (final (row, keys, offers) in const [
      (
        '368 Case 1',
        '[Length] 99999 ft [Width] 99999 ft',
        ['Area 229,563.82acre', 'Diagonal 141,419.94ft', 'Perimeter 399,996ft'],
      ),
      (
        '368 Case 2',
        '[Length] 9999999 ft [Width] 9999999 ft',
        ['Diagonal 14,142,134.21ft', 'Perimeter 13,333,332yd'],
      ),
      (
        '706 Case 1',
        '[Length] 9999999 yd [Width] 9999999 yd',
        ['Diagonal 14,142,134.21yd'],
      ),
    ]) {
      test('row $row: $keys', () => expect(offered(pressed(keys)), offers));
    }

    test('row 796: an arc radius over the limit in feet is offered in yards, '
        'and not left out', () {
      expect(
        offered(pressed('[Chord] 500 ft [Rise] 1/64 in')),
        contains('Arc radius 8,000,000yd'),
      );
    });

    test('row 808: a weight over the limit in lbs is offered in tons', () {
      expect(offered(pressed('7500 yd yd yd')), ['Weight 15,187.5 ton']);
    });

    test('row 427: no weight is offered over the limit in tons', () {
      expect(
        offered(pressed('9999999 yd yd yd')).where((o) => o.contains('ton')),
        isEmpty,
      );
    });
  });

  group('a trade key on an area over the limit in its own unit (CA-1571)', () {
    test('row 731: 19999999ft by 2ft is named as 918.2736acre, and its counts '
        'come from the stored area', () {
      final named = pressed('[Length] 19999999 ft [Width] 2 ft [Drywal]');
      expect(formatter.format(named.countedArea!), '918.2736acre');
      expect(offered(named).take(3), [
        'Drywall 1,249,999.94',
        'Drywall 1,111,111.06',
        'Drywall 999,999.95',
      ]);
    });

    test('a count over the limit is not offered, and the counts beside it '
        'stay: 40,000,000ft² takes 1,250,000 sheets of 48in x 96in and '
        '5,760,000,000 of 1in x 1in (Section 5.3)', () {
      final named = pressed('[Length] 20000 ft [Width] 2000 ft [Drywal]');
      final sizes = TradeStores(sheetSizes: [sheet(48, 96), sheet(1, 1)]);

      expect(
        offered(named, from: sizes).where((o) => o.startsWith('Drywall')),
        ['Drywall 1,250,000.00'],
      );
    });
  });
}
