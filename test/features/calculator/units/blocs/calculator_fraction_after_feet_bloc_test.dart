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

  group('CA-1607: a fraction typed after feet waits for Inch, with its '
      'red Alert (Section 6; decision tree row 186)', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    CalculatorEvent eventOf(String key) => switch (key) {
      'ft' => const CalculatorUnitSelected(Unit.foot),
      'in' => const CalculatorUnitSelected(Unit.inch),
      'yd' => const CalculatorUnitSelected(Unit.yard),
      'm' => const CalculatorUnitSelected(Unit.metre),
      'kg' => const CalculatorUnitSelected(Unit.kilogram),
      'lbs' => const CalculatorUnitSelected(Unit.pound),
      'bf' => const CalculatorUnitSelected(Unit.boardFoot),
      '+' => const CalculatorOperatorPressed(Operator.add),
      '−' => const CalculatorOperatorPressed(Operator.subtract),
      '×' => const CalculatorOperatorPressed(Operator.multiply),
      '÷' => const CalculatorOperatorPressed(Operator.divide),
      '=' => const CalculatorEqualsPressed(),
      '/' => const CalculatorFractionPressed(),
      '(' => const CalculatorControlActioned(ControlAction.paren),
      '⌫' => const CalculatorControlActioned(ControlAction.delete),
      'tap' => const CalculatorChipTapped(0),
      _ when key.startsWith('[') => CalculatorKeySelected(
        key.substring(1, key.length - 1),
      ),
      _ => CalculatorDigitPressed(key),
    };

    Future<void> pressUntil(
      CalculatorBloc bloc,
      String keys,
      bool Function(CalculatorState state) isReached,
    ) async {
      final reached = bloc.stream.firstWhere(isReached);
      keys.split(' ').map(eventOf).forEach(bloc.add);
      await reached;
    }

    for (final (typed, key, fraction, value) in [
      ('5 ft 1 / 2', '+', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '−', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '×', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '÷', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '=', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '[Width]', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '[SIN]', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '(', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', 'ft', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', 'yd', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', 'bf', '1/2', '5ft 1/2in'),
      ('5 ft 1 / 2', '[DMS]', '1/2', '5ft 1/2in'),
      ('[Width] 1 0 ft 1 / 2', 'ft', '1/2', '10ft 1/2in'),
      ('( 5 ft 1 / 2', 'ft', '1/2', '5ft 1/2in'),
      ('3 yd 1 ft 1 / 2', 'ft', '1/2', '3yd 1ft 1/2in'),
      ('5 ft 3 / 4', '+', '3/4', '5ft 3/4in'),
      ('5 ft 1 / 1 6', '+', '1/16', '5ft 1/16in'),
      ('5 ft 1 1 / 1 6', '+', '11/16', '5ft 11/16in'),
      ('0 ft 1 / 2', '+', '1/2', '0ft 1/2in'),
      ('5 . 5 ft 1 / 2', '+', '1/2', '5.5ft 1/2in'),
      ('[Width] 1 0 ft 1 / 2', '+', '1/2', '10ft 1/2in'),
      ('[Length] 1 2 ft [Width] 1 0 ft 1 / 2', '=', '1/2', '10ft 1/2in'),
      ('2 ft + 5 ft 1 / 2', '×', '1/2', '5ft 1/2in'),
      ('( 5 ft 1 / 2', '+', '1/2', '5ft 1/2in'),
      ('( 5 ft 1 / 2', '(', '1/2', '5ft 1/2in'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$typed then $key shows "$fraction has no unit yet" / "Press Inch '
        'for $value. Or press ⌫ until the $fraction is gone." and the tape '
        'does not change',
        build: calculatorBlocForTests,
        act: (bloc) => pressUntil(
          bloc,
          '$typed $key',
          (state) => state.toast is CalculatorFractionHasNoUnitYetToast,
        ),
        verify: (bloc) {
          final toast = CalculatorFractionHasNoUnitYetToast(
            fraction: fraction,
            value: value,
          );
          expect(bloc.state.toast, toast);
          expect(bloc.state.toastsRaised, 1);
          expect(bloc.state.tape, pressed(typed));
          expect(labels.toastTitle(toast), '$fraction has no unit yet');
          expect(
            labels.toastBody(toast),
            'Press Inch for $value. Or press ⌫ until the $fraction is gone.',
          );
        },
      );
    }

    for (final (typed, fraction, deletes) in [
      ('5 ft 1 / 2', '1/2', 3),
      ('5 ft 1 1 / 1 6', '11/16', 5),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'the way back that the Alert names works: $typed +, then ⌫ until the '
        '$fraction is gone, leaves 5ft, and + goes after it',
        build: calculatorBlocForTests,
        act: (bloc) async {
          await pressUntil(
            bloc,
            '$typed +',
            (state) => state.toast is CalculatorFractionHasNoUnitYetToast,
          );
          await pressUntil(
            bloc,
            List.filled(deletes, '⌫').join(' '),
            (state) => state.valueText == '5ft',
          );
          await pressUntil(bloc, '+', (state) => state.tape.endsWithOperator);
        },
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.tape, pressed('5 ft +'));
        },
      );
    }

    for (final (typed, key, unit, title, body) in [
      (
        '5 ft 1 / 2',
        'kg',
        Unit.kilogram,
        "Can't add a weight here",
        '5ft 1/2 is a length. Press Inch to finish 5ft 1/2in.',
      ),
      (
        '( 5 ft 3 / 4',
        'lbs',
        Unit.pound,
        "Can't add a weight here",
        '5ft 3/4 is a length. Press Inch to finish 5ft 3/4in.',
      ),
      (
        '5 ft 1 / 2',
        'm',
        Unit.metre,
        "Can't append meters here",
        'A value stays in one system. Press Inch to finish 5ft 1/2in.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$typed then $key shows "$title" / "$body", the words a plain number '
        'after feet has, and the tape does not change (rows 69 and 73)',
        build: calculatorBlocForTests,
        act: (bloc) =>
            pressUntil(bloc, '$typed $key', (state) => state.refusal != null),
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(
            toast,
            isA<CalculatorPartRefusesUnitToast>().having(
              (toast) => toast.refusedUnit,
              'refusedUnit',
              unit,
            ),
          );
          if (toast == null) return;
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
          expect(bloc.state.tape, pressed(typed));
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'Inch after the Alert closes it and makes 5ft 1/2in, and + then '
      'goes on',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await pressUntil(bloc, '5 ft 1 / 2 +', (state) => state.toast != null);
        await pressUntil(bloc, 'in', (state) => state.toast == null);
        await pressUntil(bloc, '+', (state) => state.tape.endsWithOperator);
      },
      verify: (bloc) {
        expect(bloc.state.tape, pressed('5 ft 1 / 2 in +'));
        expect(bloc.state.refusal, isNull);
        expect(bloc.state.toastsRaised, 1);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '⌫ after the Alert closes it and takes the 2; ⌫ until 5ft, then + '
      'goes on, as the Alert says',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await pressUntil(bloc, '5 ft 1 / 2 +', (state) => state.toast != null);
        await pressUntil(bloc, '⌫', (state) => state.toast == null);
        expect(bloc.state.valueText, '5ft 1/');
        await pressUntil(bloc, '⌫ ⌫ +', (state) => state.tape.endsWithOperator);
      },
      verify: (bloc) {
        expect(bloc.state.tape, pressed('5 ft +'));
        expect(bloc.state.refusal, isNull);
        expect(bloc.state.toastsRaised, 1);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a fraction after whole inches shows no Alert: 5 Inch 3/4 then + '
      'reads 5-3/4in and goes on (rows 93 and 102)',
      build: calculatorBlocForTests,
      act: (bloc) => pressUntil(
        bloc,
        '5 in 3 / 4 +',
        (state) => state.tape.endsWithOperator,
      ),
      verify: (bloc) {
        expect(bloc.state.tape, pressed('5 in 3 / 4 +'));
        expect(bloc.state.toastsRaised, 0);
      },
    );

    for (final typed in ['1 / 2', '3 yd 1 / 2', '1 m 1 / 2']) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$typed then + is refused as before and never reads the row 186 '
        'words, which name a fraction after feet',
        build: calculatorBlocForTests,
        act: (bloc) =>
            pressUntil(bloc, '$typed +', (state) => state.refusal != null),
        verify: (bloc) {
          expect(
            bloc.state.refusal,
            const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
          );
          expect(
            bloc.state.toast,
            isNot(isA<CalculatorFractionHasNoUnitYetToast>()),
          );
          expect(bloc.state.tape, pressed(typed));
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'a reopened chip left as 5ft 1/2 keeps the editing guard "Finish '
      'this value first" (Section 5.5)',
      build: calculatorBlocForTests,
      act: (bloc) => pressUntil(
        bloc,
        '5 ft 1 / 2 in + 1 ft = tap ⌫ +',
        (state) => state.toast != null,
      ),
      verify: (bloc) => expect(
        bloc.state.toast,
        const CalculatorFinishValueToast(value: '5ft 1/2'),
      ),
    );

    for (final (tape, held) in [
      (const Tape(), 'an empty tape'),
      (pressed('5 ft 1 / 2 in + 1 ft ='), 'a tape that ends on a result'),
    ]) {
      test('the refusal left on $held, where no fraction is typed, shows '
          'no Alert', () {
        expect(tape.beingTyped, isNull);
        expect(
          tapeState(tape)
              .copyWith(
                refusal: () => const TapeEntryRefused(
                  EntryRefusal.fractionAfterFeetNeedsInch,
                ),
              )
              .toast,
          isNull,
        );
      });
    }
  });
}
