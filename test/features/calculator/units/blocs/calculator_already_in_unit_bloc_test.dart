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

  void pressOnTheBloc(CalculatorBloc bloc, String keys) {
    for (final key in keys.split(' ')) {
      bloc.add(switch (key) {
        'ft' => const CalculatorUnitSelected(Unit.foot),
        'in' => const CalculatorUnitSelected(Unit.inch),
        'yd' => const CalculatorUnitSelected(Unit.yard),
        'm' => const CalculatorUnitSelected(Unit.metre),
        'lbs' || 'kg' || 'ton' || 'mton' || 'bf' => CalculatorKeySelected(key),
        '×' => const CalculatorOperatorPressed(Operator.multiply),
        '+' => const CalculatorOperatorPressed(Operator.add),
        '−' => const CalculatorOperatorPressed(Operator.subtract),
        '÷' => const CalculatorOperatorPressed(Operator.divide),
        '=' => const CalculatorEqualsPressed(),
        '(' => const CalculatorControlActioned(ControlAction.paren),
        _ when key.startsWith('tap:') => CalculatorChipTapped(
          int.parse(key.substring(4)),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  for (final (how, keys, unitKey, title, body) in const [
    (
      '10 Feet × 12 Feet = then Feet',
      '1 0 ft × 1 2 ft =',
      'ft',
      'Already in square feet',
      'Feet does not turn 120ft² into ft³. For a volume, press ×, then '
          'type the depth.',
    ),
    (
      '2 m × 3 m = then m',
      '2 m × 3 m =',
      'm',
      'Already in square meters',
      'm does not turn 6m² into m³. For a volume, press ×, then type the '
          'depth.',
    ),
    (
      '( 450 Feet Feet Feet ) = then Feet',
      '( 4 5 0 ft ft ft ( =',
      'ft',
      'Already in cubic feet',
      '450ft³ is already in cubic feet. Press Yards to see it in cubic '
          'yards.',
    ),
    (
      '12 Feet + 6 Inch = then Feet (row 48)',
      '1 2 ft + 6 in =',
      'ft',
      'Already in feet',
      '12ft 6in is already in feet and inches. Press Inch to see it in '
          'inches.',
    ),
    (
      '1 Inch − 3 Inch = then Feet (row 141)',
      '1 in − 3 in =',
      'ft',
      'Already in feet',
      '-0ft 2in is already in feet and inches. Press Inch to see it in '
          'inches.',
    ),
    (
      '1 Inch + 1 Inch = then Inch, Feet and Feet (row 59)',
      '1 in + 1 in = in ft',
      'ft',
      'Already in feet',
      '0.17ft is already in feet. Press Inch to see it in inches.',
    ),
    (
      '12 Feet + 6 Inch = then Inch and Inch',
      '1 2 ft + 6 in = in',
      'in',
      'Already in inches',
      '150in is already in inches.',
    ),
    (
      '5 m + 1 m = then m',
      '5 m + 1 m =',
      'm',
      'Already in meters',
      '6m is already in meters.',
    ),
    (
      '5 Lbs + 1 Lbs = then Lbs (row 303)',
      '5 lbs + 1 lbs =',
      'lbs',
      'Already in pounds',
      '6lbs is already in pounds.',
    ),
    (
      '5 Lbs − 5 Lbs = then Lbs',
      '5 lbs − 5 lbs =',
      'lbs',
      'Already in pounds',
      '0lbs is already in pounds.',
    ),
    (
      '1 Lbs − 3 Lbs = then Lbs',
      '1 lbs − 3 lbs =',
      'lbs',
      'Already in pounds',
      '-2lbs is already in pounds.',
    ),
    (
      '5 Kg + 1 Kg = then Kg',
      '5 kg + 1 kg =',
      'kg',
      'Already in kilograms',
      '6kg is already in kilograms.',
    ),
    (
      '2 Tons + 1 Tons = then Tons',
      '2 ton + 1 ton =',
      'ton',
      'Already in tons',
      '3 ton is already in tons.',
    ),
    (
      '2 m Tons + 1 m Tons = then m Tons',
      '2 mton + 1 mton =',
      'mton',
      'Already in metric tons',
      '3 m tons is already in metric tons.',
    ),
    (
      '5 Lbs + 1 Lbs = then Kg and Kg',
      '5 lbs + 1 lbs = kg',
      'kg',
      'Already in kilograms',
      '2.72kg is already in kilograms.',
    ),
    (
      '100 Bd Ft + 50 Bd Ft = then Bd Ft (row 303)',
      '1 0 0 bf + 5 0 bf =',
      'bf',
      'Already in board feet',
      '150bf is already in board feet.',
    ),
    (
      '50 Feet Feet × 9 Feet = then Yards (row 640)',
      '5 0 ft ft × 9 ft =',
      'yd',
      'Already in cubic yards',
      '16.67yd³ is already in cubic yards. Press Feet to see it in cubic '
          'feet.',
    ),
  ]) {
    blocTest<CalculatorBloc, CalculatorState>(
      '$how is refused with "$title" / "$body", and the result does not '
      'change (rule 4.15; decision tree rows 48, 303 and 653)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.toast != null);
        pressOnTheBloc(bloc, '$keys $unitKey');
        await told;
      },
      verify: (bloc) {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        final toast = bloc.state.toast!;
        expect(labels.toastTitle(toast), title);
        expect(labels.toastBody(toast), body);
        expect(bloc.state.toastsRaised, 1);
        expect(bloc.state.tape, pressed(keys));
      },
    );
  }

  for (final (how, keys, unitKey, title, body) in const [
    (
      '11 m Tons − 9 Tons =, a tap on 11 m tons, then m Tons',
      '1 1 mton − 9 ton = tap:0',
      'mton',
      'Already in metric tons',
      '11 m tons is already in metric tons.',
    ),
    (
      '9 Bd Ft ÷ 5 =, a tap on 9bf, then Bd Ft',
      '9 bf ÷ 5 = tap:0',
      'bf',
      'Already in board feet',
      '9bf is already in board feet.',
    ),
    (
      '5 Lbs + 3 Lbs, a tap on 5lbs, then Lbs, with no result on the tape',
      '5 lbs + 3 lbs tap:0',
      'lbs',
      'Already in pounds',
      '5lbs is already in pounds.',
    ),
    (
      '( 5 Lbs + 3 Lbs ) =, a tap on the bracket, then Lbs',
      '( 5 lbs + 3 lbs ( = tap:0',
      'lbs',
      'Already in pounds',
      '3lbs is already in pounds.',
    ),
  ]) {
    blocTest<CalculatorBloc, CalculatorState>(
      '$how is refused with "$title" / "$body": the Alert names the value '
      'that is open, not the answer, and the tape does not change (rule 4.8; '
      'decision tree row 303)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.refusal != null);
        pressOnTheBloc(bloc, '$keys $unitKey');
        await told;
      },
      verify: (bloc) {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        final toast = bloc.state.toast;
        if (toast == null) fail('no Alert after $keys $unitKey');
        expect(labels.toastTitle(toast), title);
        expect(labels.toastBody(toast), body);
        expect(bloc.state.tape, pressed(keys));
      },
    );
  }

  test('the refusal left where the open chip holds no number shows no Alert, '
      'so it never names the answer behind it', () {
    expect(
      CalculatorState(
        tape: pressed('5 lbs + 3 lbs = tap:0 ⌫ ⌫'),
        refusal: const TapeUnitRefused(
          UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
        ),
        refusedUnit: Unit.pound,
      ).toast,
      isNull,
    );
  });

  test('the refusal left where the tape ends on no result shows no Alert, '
      'so it names no unit of a value that is not there', () {
    for (final keys in ['', '6 lbs', '5 lbs + 1 lbs = + 2 lbs']) {
      expect(
        CalculatorState(
          tape: pressed(keys),
          refusal: const TapeUnitRefused(
            UnitKeyRefused(UnitKeyRefusal.alreadyInUnit),
          ),
          refusedUnit: Unit.pound,
        ).toast,
        isNull,
        reason: keys,
      );
    }
  });
}
