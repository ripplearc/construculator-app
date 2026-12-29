import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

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
        'kg' => current.pressUnit(Unit.kilogram),
        'mton' => current.pressUnit(Unit.metricTon),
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

  CalculatorState tapeState(Tape tape, {TapeNotice? notice}) =>
      CalculatorState(tape: tape, notice: notice);

  for (final (how, keys) in const [
    ('( 2 + 3 ) then 5 (row 47)', '( 2 + 3 ('),
    ('( 5 Feet Yards then 5', '( 5 ft yd'),
    ('( 3/4 Inch then 5', '( 3 / 4 in'),
    ('5 Feet Yards + 1 Feet, a tap on 1.667yd, then 5', '5 ft yd + 1 ft tap:0'),
  ]) {
    blocTest<CalculatorBloc, CalculatorState>(
      '$how is refused with "Add an operator first", and the tape does not '
      'change (decision tree row 574)',
      build: calculatorBlocForTests,
      seed: () => tapeState(pressed(keys)),
      act: (bloc) => bloc.add(const CalculatorDigitPressed('5')),
      verify: (bloc) {
        expect(bloc.state.toast, const CalculatorAddAnOperatorFirstToast());
        expect(bloc.state.toastsRaised, 1);
        expect(bloc.state.tape, pressed(keys));
      },
    );
  }

  blocTest<CalculatorBloc, CalculatorState>(
    'an operator closes "Add an operator first", and the digit after it is '
    'typed (decision tree row 574)',
    build: calculatorBlocForTests,
    seed: () => tapeState(pressed('( 5 ft yd')),
    act: (bloc) => bloc
      ..add(const CalculatorDigitPressed('5'))
      ..add(const CalculatorOperatorPressed(Operator.add))
      ..add(const CalculatorDigitPressed('5')),
    verify: (bloc) {
      expect(bloc.state.toast, isNull);
      expect(bloc.state.tape, pressed('( 5 ft yd + 5'));
    },
  );

  group('5 ÷ 0 = then a Materials key asks to start again (CA-1625)', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    void press(CalculatorBloc bloc, String keys) {
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'ft' => const CalculatorUnitSelected(Unit.foot),
          'lbs' => const CalculatorKeySelected('lbs'),
          '×' => const CalculatorOperatorPressed(Operator.multiply),
          '÷' => const CalculatorOperatorPressed(Operator.divide),
          '+' => const CalculatorOperatorPressed(Operator.add),
          '−' => const CalculatorOperatorPressed(Operator.subtract),
          '=' => const CalculatorEqualsPressed(),
          '(' => const CalculatorControlActioned(ControlAction.paren),
          'C' => const CalculatorControlActioned(ControlAction.clearAll),
          _ when key.startsWith('[') => CalculatorKeySelected(
            key.substring(1, key.length - 1),
          ),
          _ => CalculatorDigitPressed(key),
        });
      }
    }

    for (final (keys, title, body) in const [
      (
        '5 ÷ 0 = [Fence]',
        'Fence needs a length',
        'Press C to start again. Then type a Length, such as Length 75ft.',
      ),
      (
        '[Length] 2 0 ft ÷ 0 = [Width] [Fence]',
        'Fence needs a length',
        'Press C to start again. Then type a Length, such as Length 75ft.',
      ),
      (
        '5 ÷ 0 = [Footng]',
        'Footing needs a length',
        'Press C to start again. Then type a Length, such as Length 75ft.',
      ),
      (
        '5 ÷ 0 = [Drywal]',
        'Drywall needs an area',
        'Press C to start again. Work out an area first, such as 18ft × '
            '4ft.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys is refused with "$title" / "$body", and the tape does not '
        'change (K13; decision tree row 649)',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final told = bloc.stream.firstWhere((state) => state.toast != null);
          press(bloc, keys);
          await told;
        },
        verify: (bloc) {
          final toast = bloc.state.toast!;
          expect(toast, isA<CalculatorMaterialsKeyNeedsToast>());
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
          expect(bloc.state.toastsRaised, 1);
          final typed = keys.substring(0, keys.lastIndexOf('[')).trim();
          expect(
            bloc.state.tape,
            typed.isEmpty ? const Tape() : pressed(typed),
          );
        },
      );
    }
  });
}
