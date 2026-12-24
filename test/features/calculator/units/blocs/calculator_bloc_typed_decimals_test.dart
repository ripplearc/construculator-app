import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  late CalculatorTestHarness harness;
  late CalculatorBloc bloc;

  setUp(() {
    harness = CalculatorTestHarness();
    bloc = harness.createBloc();
  });

  tearDown(() async {
    await bloc.close();
    harness.dispose();
  });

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

  group('CA-1640: the page shows the decimals typed on the way to a number '
      '(number display rules of 17 December 2026, part N3)', () {
    CalculatorState stateOf(String keys) =>
        CalculatorState(tape: pressed(keys));

    test('in the running total before =, and in the result after it', () {
      final typed = stateOf('1 . 5 yd yd yd + 0 . 7 3 4 yd yd yd');
      expect(typed.suggestions.first.text, '2.234yd³');
      final landed = stateOf('1 . 5 yd yd yd + 0 . 7 3 4 yd yd yd =');
      expect(landed.valueText, '2.234yd³');
      expect(landed.chipsList.last.value, '2.234yd³');
    });

    test('in a closed bracket', () {
      expect(stateOf('( 1 . 1 2 5 m × 3 (').valueText, '3.375m');
    });

    test('in the first unit only, among the conversions of a result', () {
      final feet = stateOf('3 . 3 7 5 yd yd yd × 1 = ft');
      expect(feet.valueText, '91.13ft³');
      expect([
        for (final conversion in feet.conversions) conversion.text,
      ], contains('3.375yd³'));
    });

    test('in the percent tip', () {
      expect(
        stateOf('1 . 1 2 5 m × 3 + 1 0 %').stripNote,
        const CalculatorPercentTipNote(
          addsToTheTotal: true,
          percent: '10%',
          total: '3.375m',
          amount: '0.338m',
          ofTheBracket: false,
        ),
      );
    });

    test('in the unit the running total, a closed bracket and the percent tip '
        'move to when the one that was typed is above the limit', () {
      const keys = '1 9 9 9 9 9 9 9 ft ft ft × 1 . 1 2 5';
      expect(stateOf(keys).suggestions.first.text, '833,333.292yd³');
      expect(stateOf('( $keys (').valueText, '833,333.292yd³');
      expect(
        stateOf('$keys + 1 0 %').stripNote,
        const CalculatorPercentTipNote(
          addsToTheTotal: true,
          percent: '10%',
          total: '833,333.292yd³',
          amount: '83,333.329yd³',
          ofTheBracket: false,
        ),
      );
    });

    test('in the title of the size table', () {
      final table = stateOf('0 . 3 9 9 5 yd yd').sizeTable;
      expect(table!.areaText, '0.3995yd²');
    });

    test('in the "Saved to history" card, for a result and for a step '
        'after one', () {
      CalculatorToast? cardOf(String keys) =>
          CalculatorState(bankedTape: pressed(keys)).toast;

      expect(
        cardOf('1 . 1 2 5 m × 3 ='),
        const CalculatorSavedToHistoryToast(
          resultKey: 'Calc',
          resultText: '3.375m',
          carriedForward: false,
        ),
      );
      expect(
        cardOf('1 . 1 2 5 m × 3 = × 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 ='),
        isA<CalculatorSavedToHistoryToast>().having(
          (card) => card.resultText,
          'resultText',
          '3.375m × 9999999 × 9999999',
        ),
      );
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'in the Alert about two kinds of value that do not go together',
      build: () => bloc,
      seed: () => stateOf('1 . 1 2 5 m × 3 + 2 lbs'),
      act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
      verify: (bloc) => expect(
        bloc.state.toast,
        isA<CalculatorIncompatibleKindsToast>().having(
          (alert) => alert.leftText,
          'leftText',
          '3.375m',
        ),
      ),
    );

    for (final (keys, volume) in [
      ('( 1 . 1 2 5 yd yd yd × 3 (', '3.375yd³'),
      ('( 1 . 1 2 5 m m m × 3 (', '3.375m³'),
      ('( 1 . 5 yd yd yd × 3 (', '4.5yd³'),
      ('( 1 9 9 9 9 9 9 9 ft ft ft × 1 . 1 2 5 (', '833,333.292yd³'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'in the Alert about a named size beside a volume from a bracket: '
        '$keys then Length names $volume',
        build: () => bloc,
        seed: () => stateOf(keys),
        act: (bloc) => bloc.add(const CalculatorKeySelected('Length')),
        verify: (bloc) => expect(
          bloc.state.toast,
          isA<CalculatorSizeDoesNotGoWithAVolumeToast>().having(
            (alert) => alert.volume,
            'volume',
            volume,
          ),
        ),
      );
    }

    for (final (keys, volume) in [
      ('1 m m [Height] 1 . 1 2 5 m', '1.125m³'),
      ('1 . 1 2 5 m m [Height] 3 m', '3.375m³'),
      ('1 ft ft [Height] 1 . 1 2 5 ft', '1.125ft³'),
      ('5 0 ft ft [Height] 1 . 1 2 5 ft', '2.083yd³'),
      ('5 0 . 1 2 5 in in [Height] 9 in', '451.125in³'),
      ('5 0 in in [Height] 9 in', '450in³'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'in the Alert about an area and a Height that already make a volume: '
        '$keys then Length names $volume',
        build: () => bloc,
        seed: () => stateOf(keys),
        act: (bloc) => bloc.add(const CalculatorKeySelected('Length')),
        verify: (bloc) => expect(
          bloc.state.toast,
          isA<CalculatorAreaAndHeightMakeAVolumeToast>().having(
            (alert) => alert.volume,
            'volume',
            volume,
          ),
        ),
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'and a result carried into a new tape brings them along',
      build: () => bloc,
      seed: () => stateOf('1 . 1 2 5 m × 3 ='),
      act: (bloc) => bloc
        ..add(const CalculatorOperatorPressed(Operator.multiply))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorEqualsPressed()),
      verify: (bloc) {
        expect(bloc.state.tape.chips, hasLength(3));
        expect(bloc.state.valueText, '3.375m');
      },
    );
  });
}
