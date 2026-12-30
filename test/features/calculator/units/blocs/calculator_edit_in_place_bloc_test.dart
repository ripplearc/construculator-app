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

  group('CA-1623: editing a chip in place (rule 4.8; decision tree rows 642, '
      '643, 644, 658 and 659)', () {
    final labels = CalculatorLabelFormatter(AppLocalizationsEn());

    void type(CalculatorBloc bloc, String keys) {
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'ft' => const CalculatorUnitSelected(Unit.foot),
          'lbs' => const CalculatorUnitSelected(Unit.pound),
          'in' => const CalculatorUnitSelected(Unit.inch),
          'm' || 'cm' || 'SIN' || 'COS' => CalculatorKeySelected(key),
          '×' => const CalculatorOperatorPressed(Operator.multiply),
          '÷' => const CalculatorOperatorPressed(Operator.divide),
          '+' => const CalculatorOperatorPressed(Operator.add),
          '−' => const CalculatorOperatorPressed(Operator.subtract),
          '=' => const CalculatorEqualsPressed(),
          '/' => const CalculatorFractionPressed(),
          '(' => const CalculatorControlActioned(ControlAction.paren),
          '⌫' => const CalculatorControlActioned(ControlAction.delete),
          _ when key.startsWith('tap:') => CalculatorChipTapped(
            int.parse(key.substring(4)),
          ),
          _ when key.startsWith('[') => CalculatorKeySelected(
            key.substring(1, key.length - 1),
          ),
          _ => CalculatorDigitPressed(key),
        });
      }
    }

    List<String?> chipsOf(CalculatorBloc bloc) => [
      for (final chip in bloc.state.chipsList) chip.value,
    ];

    int? editedChipOf(CalculatorBloc bloc) => switch (bloc.state.tape) {
      Tape(editing: (:final index, chip: _)) => index,
      _ => null,
    };

    ({String? title, String body})? alertOf(CalculatorBloc bloc) =>
        switch (bloc.state.toast) {
          final toast? => (
            title: labels.toastTitle(toast),
            body: labels.toastBody(toast),
          ),
          null => null,
        };

    /// Presses [keys] on a tape under [system], and expects the chips and
    /// the Alert after the last one, with the chip at [editing] still open
    /// for edit, or none for `null`.
    void afterKeys(
      String description, {
      required String keys,
      required List<String?> chips,
      required ({String? title, String body})? alert,
      required int? editing,
      MeasurementSystem system = MeasurementSystem.imperial,
    }) => blocTest<CalculatorBloc, CalculatorState>(
      '$description: $keys',
      build: calculatorBlocForTests,
      seed: () =>
          tapeState(Tape(preferences: CalculatorPreferences(system: system))),
      act: (bloc) => type(bloc, keys),
      verify: (bloc) {
        expect(chipsOf(bloc), chips);
        expect(alertOf(bloc), alert);
        expect(editedChipOf(bloc), editing);
      },
    );

    ({String title, String body}) notAdded(String digit, String value) => (
      title: '$digit was not added to $value',
      body:
          'A fraction ends the number. Press ⌫ until $value is gone, then '
          'type the new size.',
    );

    ({String title, String body}) nothingToCompute(String value) => (
      title: 'Nothing to compute yet',
      body:
          '$value is a value, not a calculation. Press an operator (× ÷ + '
          '−) to start one, or name values with function keys (Length, '
          "Width…) and = answers the strip's top suggestion.",
    );

    const secondsHaveTwoDigits = (
      title: 'Seconds have two digits',
      body: 'Press = or an operator to finish the angle.',
    );

    ({String title, String body}) pitchKeeps(String rise) => (
      title: 'Pitch keeps $rise',
      body:
          'Pressing inches again would make this $rise² — Pitch can\'t hold '
          'an area or volume.',
    );

    afterKeys(
      'row 642, a digit on a reopened fraction is refused and named, and '
      'never starts a chip at the end',
      keys: '3 / 4 in + 1 in tap:0 5',
      chips: ['3/4in', '+1in'],
      alert: notAdded('5', '3/4in'),
      editing: 0,
    );

    for (final (keys, chips, alert, editing) in [
      (
        '7 in 1 / 2 in + 1 in tap:0 8',
        ['7-1/2in', '+1in'],
        notAdded('8', '7-1/2in'),
        0,
      ),
      (
        '5 ft 7 in 1 / 2 + 1 in tap:0 0',
        ['5ft 7-1/2in', '+1in'],
        notAdded('0', '5ft 7-1/2in'),
        0,
      ),
      ('1 in × 3 / 4 in tap:1 5', ['1in', '×3/4in'], notAdded('5', '3/4in'), 1),
      ('3 / 4 in tap:0 5', ['3/4in'], notAdded('5', '3/4in'), 0),
      ('3 / 4 in − 1 in tap:0 .', ['3/4in', '−1in'], notAdded('.', '3/4in'), 0),
      (
        '[Width] 3 / 4 in [Length] 1 ft tap:0 5',
        ['3/4in', '1ft'],
        notAdded('5', '3/4in'),
        0,
      ),
      (
        '3 / 4 in × 2 = tap:0 5',
        ['3/4in', '×2', '0ft 1-1/2in'],
        notAdded('5', '3/4in'),
        0,
      ),
    ]) {
      afterKeys(
        'row 642, every other fraction, operator and place on the tape',
        keys: keys,
        chips: chips,
        alert: alert,
        editing: editing,
      );
    }

    afterKeys(
      'row 642, an inch fraction on a metric phone too',
      keys: '3 / 4 in + 1 cm tap:0 5',
      system: MeasurementSystem.metric,
      chips: ['3/4in', '+1cm'],
      alert: notAdded('5', '3/4in'),
      editing: 0,
    );

    afterKeys(
      'row 642, the advice of the Alert works: ⌫ until the fraction is '
      'gone, then the new size',
      keys: '3 / 4 in + 1 in tap:0 5 ⌫ ⌫ ⌫ ⌫ 5 in',
      chips: ['5in', '+1in'],
      alert: null,
      editing: 0,
    );

    afterKeys(
      'rows 456, 622 and 642, a fraction under Pitch is named as typed, with '
      'no /12in',
      keys: '[Pitch] 3 / 4 in tap:0 5',
      chips: ['3/4in/12in'],
      alert: notAdded('5', '3/4in'),
      editing: 0,
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 642, the same digit twice raises the Alert twice over (rule '
      '4.12)',
      build: calculatorBlocForTests,
      seed: () => tapeState(pressed('3 / 4 in + 1 in tap:0')),
      act: (bloc) => type(bloc, '5 5'),
      expect: () => containsAllInOrder([
        for (final raised in [1, 2])
          tapeState(pressed('3 / 4 in + 1 in tap:0')).copyWith(
            refusal: () => const TapeDigitRefused('5'),
            toastsRaised: raised,
          ),
      ]),
    );

    afterKeys(
      'row 84 stays: on fresh entry the digit starts a chip of its own with '
      'no Alert',
      keys: '3 / 4 in 5',
      chips: ['3/4in', '5'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 643, ⌫ on an emptied middle step takes the step with its '
      'operator and closes the edit',
      keys: '1 2 ft + 5 ft + 3 ft tap:1 ⌫ ⌫ ⌫',
      chips: ['12ft', '+3ft'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 643, the result reads 15ft',
      keys: '1 2 ft + 5 ft + 3 ft tap:1 ⌫ ⌫ ⌫ =',
      chips: ['12ft', '+3ft', '15ft 0in'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 643, a Calc already on the tape is worked out again',
      keys: '1 2 ft + 5 ft + 3 ft = tap:1 ⌫ ⌫ ⌫',
      chips: ['12ft', '+3ft', '15ft 0in'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 643, one ⌫ less leaves the empty step open with its operator',
      keys: '1 2 ft + 5 ft + 3 ft tap:1 ⌫ ⌫',
      chips: ['12ft', '+', '+3ft'],
      alert: null,
      editing: 1,
    );

    for (final (keys, chips) in [
      ('1 2 ft − 5 ft × 3 tap:1 ⌫ ⌫ ⌫', ['12ft', '×3']),
      ('8 ÷ 2 + 1 tap:1 ⌫ ⌫', ['8', '+1']),
      ('1 2 ft + 5 ft + 3 ft tap:2 ⌫ ⌫ ⌫', ['12ft', '+5ft']),
    ]) {
      afterKeys(
        'row 643, the other operators and the last step',
        keys: keys,
        chips: chips,
        alert: null,
        editing: null,
      );
    }

    afterKeys(
      'row 643, on a metric phone',
      keys: '4 m + 2 m + 1 m tap:1 ⌫ ⌫ ⌫ =',
      system: MeasurementSystem.metric,
      chips: ['4m', '+1m', '5m'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 643, the emptied first step is no middle step: it stays and asks '
      'for a value',
      keys: '1 2 ft + 5 ft + 3 ft tap:0 ⌫ ⌫ ⌫ ⌫',
      chips: ['', '+5ft', '+3ft'],
      alert: (
        title: null,
        body: 'Type a new first value, or press C to start again.',
      ),
      editing: 0,
    );

    afterKeys(
      'row 644, = that closes an edit with nothing to compute says so',
      keys: '1 2 ft tap:0 =',
      chips: ['12ft'],
      alert: nothingToCompute('12ft'),
      editing: null,
    );

    for (final operator in ['+', '−', '×']) {
      afterKeys(
        'row 611, a tap while the $operator waits for its number opens the '
        'chip with no Alert',
        keys: '1 2 ft $operator tap:0',
        chips: ['12ft', operator],
        alert: null,
        editing: 0,
      );
      afterKeys(
        'row 644 with row 611, = in that edit closes it, says that there is '
        'nothing to compute, and the $operator stays',
        keys: '1 2 ft $operator tap:0 =',
        chips: ['12ft', operator],
        alert: nothingToCompute('12ft'),
        editing: null,
      );
    }

    afterKeys(
      'row 644 with row 611, the Alert names the value as it was edited',
      keys: '1 2 ft + tap:0 ⌫ ⌫ 5 ft =',
      chips: ['15ft', '+'],
      alert: nothingToCompute('15ft'),
      editing: null,
    );

    afterKeys(
      'row 611, the number after the edit goes to the operator that waited',
      keys: '1 2 ft + tap:0 ⌫ ⌫ 5 ft = 3 ft =',
      chips: ['15ft', '+3ft', '18ft 0in'],
      alert: null,
      editing: null,
    );

    for (final keys in ['5 + 1 2 × tap:0 =', '5 + 1 2 × tap:1 =']) {
      afterKeys(
        'row 611, on a longer tape = closes the edit and asks for the number '
        'the operator waits for, as it does with no edit open',
        keys: keys,
        chips: ['5', '+12', '×'],
        alert: (
          title: 'Type a number first',
          body: 'Type the number after ×, then press =.',
        ),
        editing: null,
      );
    }

    for (final (keys, chips) in [
      ('[TAN] 3 0 + tap:0 =', ['30°', '+']),
      ('[Slope] 7 + tap:0 =', ['7%', '+']),
      ('1 0 ft + 2 lbs + tap:0 =', ['10ft', '+2lbs', '+']),
    ]) {
      afterKeys(
        'row 611, = asks for the number when the values before the + are no '
        'lone value: a trig answer, an answer of the strip, a step that '
        'fails',
        keys: keys,
        chips: chips,
        alert: (
          title: 'Type a number first',
          body: 'Type the number after +, then press =.',
        ),
        editing: null,
      );
    }

    afterKeys(
      'row 611 with row 375, a pitch out of range keeps its own Alert',
      keys: '[Pitch] 9 5 + tap:0 =',
      chips: ['95°', '+'],
      alert: (title: 'A pitch must be under 90°', body: 'Edit the Pitch chip.'),
      editing: null,
    );

    afterKeys(
      'row 611, = in the edit of a size never lands the Area over the ×',
      keys: '[Length] 1 2 ft [Width] 1 0 ft × tap:0 =',
      chips: ['12ft', '10ft', '×'],
      alert: (
        title: 'Type a number first',
        body: 'Type the number after ×, then press =.',
      ),
      editing: null,
    );

    afterKeys(
      'row 611, a bracket before a waiting operator opens, and = closes it',
      keys: '( 2 + 3 ( × tap:0 =',
      chips: ['2+3', '×'],
      alert: (
        title: 'Type a number first',
        body: 'Type the number after ×, then press =.',
      ),
      editing: null,
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 415 with row 611, Area tapped on the strip in an edit closes the '
      'edit, asks for the number after the ×, and stays on the strip',
      build: calculatorBlocForTests,
      act: (bloc) async {
        type(bloc, '[Length] 1 2 ft [Width] 1 0 ft × tap:0');
        final edited = await bloc.stream.firstWhere(
          (state) => state.tape.editing != null,
        );
        bloc.add(
          CalculatorSuggestionAccepted(
            edited.suggestions.firstWhere((chip) => chip.key == 'Area'),
          ),
        );
      },
      verify: (bloc) {
        expect(chipsOf(bloc), ['12ft', '10ft', '×']);
        expect(alertOf(bloc), (
          title: 'Type a number first',
          body: 'Type the number after ×, or press ⌫.',
        ));
        expect(editedChipOf(bloc), isNull);
        expect(
          bloc.state.suggestions.map((chip) => chip.key),
          contains('Area'),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 611, C in an edit banks the tape, and Undo brings back the edit '
      'and the + that waits: 8 × 6 + 1 is 49',
      build: calculatorBlocForTests,
      act: (bloc) async {
        type(bloc, '5 + 3 = × 2 + tap:1');
        bloc.add(const CalculatorControlActioned(ControlAction.clearAll));
        await bloc.stream.firstWhere((state) => state.bankedTape != null);
        bloc.add(const CalculatorUndoPressed());
        await bloc.stream.firstWhere((state) => !state.tape.isEmpty);
        expect(editedChipOf(bloc), 1);
        type(bloc, '⌫ 6 = 1 =');
      },
      verify: (bloc) {
        expect(chipsOf(bloc), ['8', '×6', '+1', '49']);
        expect(editedChipOf(bloc), isNull);
      },
    );

    for (final (keys, chips) in [
      ('1 0 ft ÷ tap:0', ['10ft', '÷']),
      ('1 0 ÷ tap:0', ['10', '÷']),
      ('5 + 1 0 ÷ tap:0', ['5', '+10', '÷']),
      ('5 ÷ 0 = tap:0', ['5', null, '÷']),
    ]) {
      afterKeys(
        'row 554, a tap while the ÷ waits for its divisor is refused',
        keys: keys,
        chips: chips,
        alert: (
          title: 'Type a divisor first',
          body: 'Or press + to change the ÷',
        ),
        editing: null,
      );
    }

    afterKeys(
      'row 554, + changes the ÷ as the Alert says, and then the tap opens '
      'the chip',
      keys: '1 0 ÷ tap:0 + tap:0',
      chips: ['10', '+'],
      alert: null,
      editing: 0,
    );

    afterKeys(
      'row 554 is not for an edit: + on the emptied divisor of a reopened ÷ '
      'stays refused with no Alert, since "press + to change the ÷" is not '
      'true there',
      keys: '2 4 ÷ 4 = tap:1 ⌫ +',
      chips: ['24', '÷', '6'],
      alert: null,
      editing: 1,
    );

    for (final (keys, chips, value) in [
      ('1 2 ft + ⌫ tap:0 =', ['12ft'], '12ft'),
      ('1 2 ft + 5 ft tap:1 ⌫ ⌫ ⌫ tap:0 =', ['12ft'], '12ft'),
      ('5 tap:0 =', ['5'], '5'),
      ('[Length] 5 ft tap:0 =', ['5ft'], '5ft'),
      ('1 2 ft tap:0 ⌫ ⌫ 5 ft =', ['15ft'], '15ft'),
      ('5 ft 7 in 1 / 2 tap:0 =', ['5ft 7-1/2in'], '5ft 7-1/2in'),
    ]) {
      afterKeys(
        'row 644, every other value an edit closes on',
        keys: keys,
        chips: chips,
        alert: nothingToCompute(value),
        editing: null,
      );
    }

    afterKeys(
      'row 644, on a metric phone',
      keys: '3 m tap:0 =',
      system: MeasurementSystem.metric,
      chips: ['3m'],
      alert: nothingToCompute('3m'),
      editing: null,
    );

    afterKeys(
      'row 644, an edit with a sum to work out lands it with no Alert',
      keys: '1 2 ft + 5 ft tap:0 =',
      chips: ['12ft', '+5ft', '17ft 0in'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 644, over a result = only closes the edit, with no Alert',
      keys: '5 + 3 = tap:0 =',
      chips: ['5', '+3', '8'],
      alert: null,
      editing: null,
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 644, over an error chip = closes the edit and shows its Alert '
      'again: 10ft + 2lbs =, a tap on 10ft, then =',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, '1 0 ft + 2 lbs = tap:0 ='),
      verify: (bloc) {
        expect(chipsOf(bloc), ['10ft', '+2lbs', null]);
        expect(editedChipOf(bloc), isNull);
        expect(bloc.state.notice, TapeNotice.entryClosedNothingToCompute);
        expect(
          bloc.state.toast,
          isA<CalculatorIncompatibleKindsToast>()
              .having((toast) => toast.leftText, 'left', '10ft')
              .having((toast) => toast.rightText, 'right', '2lbs')
              .having((toast) => toast.insideABracket, 'in a bracket', isFalse),
        );
        expect(bloc.state.toastsRaised, 2);
      },
    );

    afterKeys(
      'row 644 with row 375, under a pitch warning the Alert repeats the '
      'warning, as on fresh entry',
      keys: '[Pitch] 9 5 [Run] 1 0 ft tap:1 =',
      chips: ['95°', '10ft'],
      alert: (title: 'A pitch must be under 90°', body: 'Edit the Pitch chip.'),
      editing: null,
    );

    // TODO: [CA-1569] https://ripplearc.youtrack.cloud/issue/CA-1569
    // Row 587 wants "Pitch 6in/12in needs a run" here, and no 26.57° landed.
    for (final (keys, chips) in [
      ('[Pitch] 6 / 1 2 in 1 2 ft =', ['6in/12in', '12ft', '26.57°']),
      ('[Pitch] 6 in 1 2 ft tap:1 =', ['6in/12in', '12ft', '26.57°']),
    ]) {
      afterKeys(
        '$keys does not show the general Alert, "12ft is a value, not a '
        'calculation"; the Alert row 587 asks for is not built yet',
        keys: keys,
        chips: chips,
        alert: null,
        editing: null,
      );
    }

    afterKeys(
      'row 304, the same Alert on fresh entry, and the tape stays',
      keys: '1 8 ft =',
      chips: ['18ft'],
      alert: nothingToCompute('18ft'),
      editing: null,
    );

    afterKeys(
      'row 304, case 3: after the refusal × 4 ft = gives 72ft²',
      keys: '1 8 ft = × 4 ft =',
      chips: ['18ft', '×4ft', '72ft²'],
      alert: null,
      editing: null,
    );

    afterKeys(
      'row 304, case 2: = on a cleared calculator has no value to name, so it '
      'raises no Alert until its words are written',
      keys: '=',
      chips: const [],
      alert: null,
      editing: null,
    );

    afterKeys(
      '= under the note "Sides needs a whole number, 3 or more" raises no '
      'Alert, since the note already says what is wrong (row 573)',
      keys: '[Diameter] 1 2 ft [Sides] 6 . 5 =',
      chips: ['12ft', '6.5'],
      alert: null,
      editing: null,
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a second = on a Dimension Error raises the Alert of that error again, '
      'never "Nothing to compute yet"',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, '1 0 ft + 2 lbs = ='),
      verify: (bloc) {
        expect(bloc.state.toast, isA<CalculatorIncompatibleKindsToast>());
        expect(bloc.state.toastsRaised, 2);
      },
    );

    afterKeys(
      '= on a finished result has its answer on the display, so a second = '
      'raises no Alert and the tape stays',
      keys: '5 + 3 = =',
      chips: ['5', '+3', '8'],
      alert: null,
      editing: null,
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '= that closes the inch part of a second named value lands the Area and '
      'raises no Alert on the way',
      build: calculatorBlocForTests,
      act: (bloc) => type(bloc, '[Length] 1 2 ft [Width] 1 0 ft 8 ='),
      verify: (bloc) {
        expect(chipsOf(bloc), ['12ft', '10ft 8in', '128ft²']);
        expect(alertOf(bloc), isNull);
        expect(bloc.state.toastsRaised, 0);
      },
    );

    afterKeys(
      'row 658, a digit after the two digits of the seconds is refused and '
      'never starts a chip at the end',
      keys: 'SIN 3 0 . 5 . 1 2 + 1 = tap:0 3',
      chips: ['30°05\'12"', '+1', '1.5'],
      alert: secondsHaveTwoDigits,
      editing: 0,
    );

    for (final (keys, chips, editing) in [
      ('COS 3 0 . 5 . 1 2 × 2 tap:0 0', ['30°05\'12"', '×2'], 0),
      ('1 + SIN 3 0 . 5 . 1 2 = tap:1 9', ['1', '+30°05\'12"', '1.5'], 1),
      ('[Pitch] 3 0 . 5 . 1 2 [Run] 1 0 ft tap:0 3', ['30°05\'12"', '10ft'], 0),
      ('3 8 . 3 0 . 1 2 − 1 tap:0 3', ['38°30\'12"', '−1'], 0),
    ]) {
      afterKeys(
        'row 658, the other keys, operators and places on the tape',
        keys: keys,
        chips: chips,
        alert: secondsHaveTwoDigits,
        editing: editing,
      );
    }

    for (final (keys, chips) in [
      ('COS 1 2 . 5 . 0 5 × 2 = tap:0 7', ['12°05\'05"', '×2', '1.96']),
      ('SIN 3 0 . 5 . 0 0 + 1 = tap:0 3', ['30°05\'00"', '+1', '1.5']),
    ]) {
      afterKeys(
        'row 658, a 0 typed in the seconds counts as one of the two digits',
        keys: keys,
        chips: chips,
        alert: secondsHaveTwoDigits,
        editing: 0,
      );
    }

    afterKeys(
      'row 659, Inch again on a reopened Pitch is refused: the chip stays '
      '6in/12in, never 6in²',
      keys: '[Pitch] 6 in [Run] 1 0 ft tap:0 in',
      chips: ['6in/12in', '10ft'],
      alert: pitchKeeps('6in'),
      editing: 0,
    );

    for (final (keys, rise) in [
      ('[Pitch] 6 / 1 2 [Run] 1 0 ft tap:0 in in', '6in'),
      ('[Pitch] 4 . 5 in [Run] 1 0 ft tap:0 in', '4.5in'),
      ('[Run] 1 0 ft [Pitch] 6 in tap:1 in', '6in'),
    ]) {
      final isLast = keys.contains('tap:1');
      afterKeys(
        'row 659, a rise in 12, a decimal rise and Pitch as the last chip',
        keys: keys,
        chips: isLast ? ['10ft', '$rise/12in'] : ['$rise/12in', '10ft'],
        alert: pitchKeeps(rise),
        editing: isLast ? 1 : 0,
      );
    }

    afterKeys(
      'row 622, the first Inch on a reopened 6/12 only confirms it',
      keys: '[Pitch] 6 / 1 2 [Run] 1 0 ft tap:0 in',
      chips: ['6in/12in', '10ft'],
      alert: null,
      editing: 0,
    );

    afterKeys(
      'row 659, on a metric phone',
      keys: '[Pitch] 6 in [Run] 3 m tap:0 in',
      system: MeasurementSystem.metric,
      chips: ['6in/12in', '3m'],
      alert: pitchKeeps('6in'),
      editing: 0,
    );
  });
}
