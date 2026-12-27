import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  /// The tape after [keys] pressed on the engine directly, the expectation
  /// every bloc test is held to: the bloc adds nothing of its own.
  Tape pressed(String keys, {Tape tape = const Tape()}) {
    var current = tape;
    for (final key in keys.split(' ')) {
      if (key.isEmpty) continue;
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'm' => current.pressUnit(Unit.metre),
        'mm' => current.pressUnit(Unit.millimetre),
        'lbs' => current.pressUnit(Unit.pound),
        'bf' => current.pressUnit(Unit.boardFoot),
        'ton' => current.pressUnit(Unit.ton),
        '/' => current.typeFraction(),
        '×' => current.pressOperator(Operator.multiply),
        '÷' => current.pressOperator(Operator.divide),
        '+' => current.pressOperator(Operator.add),
        '−' => current.pressOperator(Operator.subtract),
        '=' => current.pressEquals(),
        '%' => current.pressPercent(),
        '⌫' => current.backspace(),
        '(' => current.pressBracket(),
        '[DMS]' => current.pressDmsKey(),
        'pill' => current.reInput(),
        '[SIN]' => current.pressTrigKey(TrigFunction.sine),
        '[COS]' => current.pressTrigKey(TrigFunction.cosine),
        '[TAN]' => current.pressTrigKey(TrigFunction.tangent),
        '[ASIN]' => current.pressTrigKey(TrigFunction.arcsine),
        '[ACOS]' => current.pressTrigKey(TrigFunction.arccosine),
        '[ATAN]' => current.pressTrigKey(TrigFunction.arctangent),
        // the key names an area for its trade, or does what every
        // function key does
        '[Drywal]' => switch (current.pressTradeKey(Trade.drywall)) {
          final named? => named,
          null => current.pressFunctionKey('Drywal'),
        },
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
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
      CalculatorState(tape: pressed(keys, tape: tape));

  void type(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        'in' => const CalculatorUnitSelected(Unit.inch),
        'yd' => const CalculatorUnitSelected(Unit.yard),
        'm' => const CalculatorKeySelected('m'),
        'bf' => const CalculatorKeySelected('bf'),
        'lbs' => const CalculatorKeySelected('lbs'),
        '/' => const CalculatorFractionPressed(),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '÷' => const CalculatorOperatorPressed(Operator.divide),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '=' => const CalculatorEqualsPressed(),
        _ when key.startsWith('[') => CalculatorKeySelected(
          key.substring(1, key.length - 1),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  group('a value above 19,999,999.99 reads in the next larger unit (CA-1571; '
      'Section 5.3)', () {
    test('a percent that takes the total over 19,999,999.99 in its unit is '
        'still worth its part of the total in the total\'s unit (CA-1571)', () {
      for (final (unit, text) in const [
        ('ft', 'ft'),
        ('ft ft', 'ft²'),
        ('ft ft ft', 'ft³'),
        ('lbs', 'lbs'),
      ]) {
        final note = CalculatorState(
          tape: pressed('1 9 0 0 0 0 0 0 $unit + 1 0 %'),
        ).stripNote;
        expect(
          note,
          isA<CalculatorPercentTipNote>()
              .having((tip) => tip.total, 'total', '19,000,000$text')
              .having((tip) => tip.amount, 'amount', '1,900,000$text'),
        );
      }
      for (final (keys, amount) in const [
        ('1 9 9 9 9 9 9 9 ft ft + 1 ft ft + 1 0 %', '45.9137acre'),
        ('1 9 9 9 9 9 9 9 lbs + 1 lbs + 1 0 %', '1,000 ton'),
      ]) {
        expect(
          CalculatorState(tape: pressed(keys)).stripNote,
          isA<CalculatorPercentTipNote>().having(
            (tip) => tip.amount,
            'amount',
            amount,
          ),
          reason: keys,
        );
      }
      expect(
        CalculatorState(
          tape: pressed('1 9 0 0 0 0 0 0 ft − 2 0 0 %'),
        ).stripNote,
        isA<CalculatorPercentTipNote>().having(
          (tip) => tip.amount,
          'amount',
          '12,666,666.67yd',
        ),
      );
    });

    for (final (keys, value) in const [
      ('1 9 9 9 9 9 9 9 ft + 1 ft =', '6,666,666.67yd'),
      ('7 0 0 0 ft × 7 0 0 0 ft =', '1,124.8852acre'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys reads $value, never Too large (CA-1571; decision tree rows '
        '130 and 379)',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final landed = bloc.stream.firstWhere(
            (state) => state.tape.endsWithResult,
          );
          type(bloc, keys);
          await landed;
        },
        verify: (bloc) {
          expect(bloc.state.tape, pressed(keys));
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, value);
          expect(bloc.state.valueReadsTooLarge, isFalse);
        },
      );
    }

    test('the strip leaves out the Area that is over the limit in acres, and '
        'shows the other two (CA-1571; decision tree row 368)', () {
      final state = stateOf(
        '[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft',
      );
      for (final row in [state.suggestions, state.dimensions]) {
        expect(
          [for (final chip in row) (chip.key, chip.text)],
          [('Diagonal', '14,142,134.21ft'), ('Perimeter', '13,333,332yd')],
        );
      }
    });

    for (final (keys, isBelow) in const [
      ('0 − 9 9 9 9 9 9 9 − 9 9 9 9 9 9 9 − 9 9 9 9 9 9 9 =', true),
      ('0 − 1 9 9 9 9 9 9 9 × 2 =', true),
      ('1 9 9 9 9 9 9 9 × 2 =', false),
    ]) {
      test('$keys is Too large ${isBelow ? 'below' : 'above'} the limit, on '
          'the display and on the card (CA-1571; decision tree row 707)', () {
        final state = stateOf(keys);
        expect(state.valueReadsTooLarge, isTrue);
        expect(state.tape.endsBelowTheLimit, isBelow);
        expect(
          CalculatorState(bankedTape: state.tape).toast,
          isA<CalculatorSavedToHistoryToast>().having(
            (toast) => toast.isBelowTheLimit,
            'isBelowTheLimit',
            isBelow,
          ),
        );
      });
    }

    test('row 2 leaves out a reading over the limit: 6,666,666.67yd offers '
        'metres and not 20000000ft 0in, which the unit key refuses '
        '(CA-1571; decision tree row 70)', () {
      expect(
        [
          for (final chip in stateOf('1 9 9 9 9 9 9 9 ft + 1 ft =').conversions)
            chip.text,
        ],
        ['6,096,000m'],
      );
    });
  });
}
