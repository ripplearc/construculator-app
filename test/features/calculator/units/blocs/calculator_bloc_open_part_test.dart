import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  /// The tape after [keys] pressed on the engine directly.
  Tape pressed(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        'yd' => current.pressUnit(Unit.yard),
        'm' => current.pressUnit(Unit.metre),
        '=' => current.pressEquals(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  group('CA-1581: a unit key under Sides says Sides is a count '
      '(decision tree row 595)', () {
    for (final (keys, title, body) in [
      (
        '[Sides] 6 ft',
        'Last Feet press did nothing',
        'Sides is a count. 6 means 6 sides. For the size, press Diameter.',
      ),
      (
        '[Sides] 0 in',
        'Last Inch press did nothing',
        'Sides is a count. 0 means 0 sides. For the size, press Diameter.',
      ),
      (
        '[Sides] 6 lbs',
        'Last Lbs press did nothing',
        'Sides is a count. 6 means 6 sides. For the size, press Diameter.',
      ),
      (
        '[Diameter] 1 2 ft [Sides] 6 ft',
        'Last Feet press did nothing',
        'Sides is a count. 6 means 6 sides, with no unit. Press = for the '
            'answer.',
      ),
      (
        '[Radius] 5 in [Sides] 8 yd',
        'Last Yards press did nothing',
        'Sides is a count. 8 means 8 sides, with no unit. Press = for the '
            'answer.',
      ),
      (
        '[Sides] 6 ft ft',
        'Last Feet press did nothing',
        'Sides is a count. 6 means 6 sides. For the size, press Diameter.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys reads "$title" / "$body" and the count stays typed',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final told = bloc.stream.firstWhere(
            (state) => state.toast is CalculatorSidesTakesACountToast,
          );
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'in' => const CalculatorUnitSelected(Unit.inch),
              'yd' => const CalculatorUnitSelected(Unit.yard),
              'lbs' => const CalculatorKeySelected('lbs'),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
          await told;
        },
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorSidesTakesACountToast>());
          if (toast case final told?) {
            expect(labels.toastTitle(told), title);
            expect(labels.toastBody(told), body);
          }
          expect(bloc.state.tape.beingTyped, isA<ValueChip>());
          if (bloc.state.tape.beingTyped case final typed?) {
            expect(typed.key, PlainNumberKeys.sides);
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'an older chain is not read: after 5 + 3 = the Sides key starts a '
      'new tape, and Feet there points at Diameter',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final banked = bloc.stream.firstWhere(
          (state) => state.bankedTape != null,
        );
        bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorKeySelected('Sides'));
        await banked;
        final told = bloc.stream.firstWhere(
          (state) => state.toast is CalculatorSidesTakesACountToast,
        );
        bloc
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot));
        await told;
      },
      verify: (bloc) => expect(
        bloc.state.toast,
        const CalculatorSidesTakesACountToast(
          unit: Unit.foot,
          count: '6',
          hasItsSize: false,
        ),
      ),
    );
  });

  group('Lbs or Bd Ft on a number typed after a finished length under a key '
      'that takes lengths names that length and the key the number needs '
      '(decision tree row 620)', () {
    for (final (keys, title, body) in [
      (
        '[Width] 1 8 ft 8 lbs',
        'Last Lbs press did nothing',
        '18ft is a length, so 8 needs Inch. Press Inch for 18ft 8in.',
      ),
      (
        '[Width] 1 8 ft 8 bf',
        'Last Bd Ft press did nothing',
        '18ft is a length, so 8 needs Inch. Press Inch for 18ft 8in.',
      ),
      (
        '[Height] 9 ft 5 0 kg',
        'Last Kg press did nothing',
        '9ft is a length, so 50 needs Inch. Press Inch for 9ft 50in.',
      ),
      (
        '[Length] 5 yd 2 ft 0 lbs',
        'Last Lbs press did nothing',
        '5yd 2ft is a length, so 0 needs Inch. Press Inch for 5yd 2ft 0in.',
      ),
      (
        '[Length] 1 m 5 lbs',
        'Last Lbs press did nothing',
        '1m is a length, so 5 needs cm. Press cm for 1m 5cm.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys reads "$title" / "$body" and the number stays typed',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final told = bloc.stream.firstWhere((state) => state.toast != null);
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'yd' => const CalculatorUnitSelected(Unit.yard),
              'm' => const CalculatorUnitSelected(Unit.metre),
              'lbs' || 'kg' || 'bf' => CalculatorKeySelected(key),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
          await told;
        },
        verify: (bloc) {
          final toast = bloc.state.toast;
          if (toast == null) return fail('no Alert is shown');
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
          expect(bloc.state.toastsRaised, 1);
          expect(
            bloc.state.tape,
            pressed(keys.substring(0, keys.lastIndexOf(' '))),
          );
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'the key the Alert names finishes the value: Width 18 Feet 8, Lbs, '
      'then Inch gives Width 18ft 8in and the Alert goes',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final finished = bloc.stream.firstWhere(
          (state) => state.valueText == '18ft 8in',
        );
        bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.inch));
        await finished;
      },
      verify: (bloc) {
        expect(bloc.state.toastsRaised, 1);
        expect(bloc.state.toast, isNull);
      },
    );
  });

  group('CA-1548: a number typed after feet waits for Inch or =, with '
      'its red Alert (rule 4.5; decision tree rows 77, 101, 337 and '
      '547)', () {
    Future<void> pressAll(CalculatorBloc bloc, String keys) async {
      final told = bloc.stream.firstWhere((state) => state.toast != null);
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'ft' => const CalculatorUnitSelected(Unit.foot),
          'in' => const CalculatorUnitSelected(Unit.inch),
          'm' => const CalculatorUnitSelected(Unit.metre),
          'lbs' => const CalculatorKeySelected('lbs'),
          '=' => const CalculatorEqualsPressed(),
          '+' => const CalculatorOperatorPressed(Operator.add),
          _ when key.startsWith('[') => CalculatorKeySelected(
            key.substring(1, key.length - 1),
          ),
          _ => CalculatorDigitPressed(key),
        });
      }
      await told;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'row 101: 12 Feet 5 then Feet shows "5 has no unit yet" / "Press '
      'Inch for 12ft 5in. Or press ⌫, then + or ×." and the tape does '
      'not change (acceptance criterion 1)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 5 ft'),
      verify: (bloc) {
        const toast = CalculatorPartHasNoUnitYetToast(
          number: '5',
          value: '12ft 5in',
          unit: Unit.inch,
          offersEquals: false,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.toastsRaised, 1);
        expect(bloc.state.tape, pressed('1 2 ft 5'));
        expect(labels.toastTitle(toast), '5 has no unit yet');
        expect(
          labels.toastBody(toast),
          'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 337: Length 12 Feet Width 10 Feet 8 then Feet shows "8 has no '
      'unit yet" / "Press Inch or = for 10ft 8in. …", then = finishes '
      'Width 10ft 8in and lands Area 128ft² (row 79; prototype S186; '
      'acceptance criterion 2)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await pressAll(bloc, '[Length] 1 2 ft [Width] 1 0 ft 8 ft');
        final landed = bloc.stream.firstWhere(
          (state) => state.tape.endsWithResult,
        );
        bloc.add(const CalculatorEqualsPressed());
        await landed;
      },
      verify: (bloc) {
        const toast = CalculatorPartHasNoUnitYetToast(
          number: '8',
          value: '10ft 8in',
          unit: Unit.inch,
          offersEquals: true,
        );
        expect(labels.toastTitle(toast), '8 has no unit yet');
        expect(
          labels.toastBody(toast),
          'Press Inch or = for 10ft 8in. Or press ⌫, then + or ×.',
        );
        expect(bloc.state.toastsRaised, 1);
        expect(
          [
            for (final chip in bloc.state.chipsList)
              '${chip.label}${chip.value}',
          ],
          ['Length12ft', 'Width10ft 8in', 'Area128ft²'],
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 547: Length 20 Feet Height 9 Feet 50 then Feet shows "50 has '
      'no unit yet" / "Press Inch for 9ft 50in. …" with no "or =", then '
      'Inch gives Height 13ft 2in with the "Carried over" note '
      '(acceptance criterion 3)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await pressAll(bloc, '[Length] 2 0 ft [Height] 9 ft 5 0 ft');
        final carried = bloc.stream.firstWhere((state) => state.toast == null);
        bloc.add(const CalculatorUnitSelected(Unit.inch));
        await carried;
      },
      verify: (bloc) {
        const toast = CalculatorPartHasNoUnitYetToast(
          number: '50',
          value: '9ft 50in',
          unit: Unit.inch,
          offersEquals: false,
        );
        expect(labels.toastTitle(toast), '50 has no unit yet');
        expect(
          labels.toastBody(toast),
          'Press Inch for 9ft 50in. Or press ⌫, then + or ×.',
        );
        expect(
          bloc.state.tape,
          pressed('[Length] 2 0 ft [Height] 9 ft 5 0 in'),
        );
        expect(bloc.state.valueText, '13ft 2in');
        expect(bloc.state.notice, TapeNotice.carriedOver);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 77: 12 Feet 55 then = shows "55 has no unit yet" / "Press Inch '
      'for 12ft 55in." and 12ft 55 stays (acceptance criterion 4; words '
      'of 1 December 2026)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 5 5 ='),
      verify: (bloc) {
        const toast = CalculatorPartHasNoUnitYetToast(
          number: '55',
          value: '12ft 55in',
          unit: Unit.inch,
          offersEquals: false,
          refusedEquals: true,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('1 2 ft 5 5'));
        expect(bloc.state.valueText, '12ft 55');
        expect(labels.toastTitle(toast), '55 has no unit yet');
        expect(labels.toastBody(toast), 'Press Inch for 12ft 55in.');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '= on a named size whose inch part fits a foot finishes it and '
      'lands the answer the strip leads with once it is finished: Length '
      '12 Feet Width 10 Feet Height 8 Feet 5 = reads Height 8ft 5in and '
      'Volume 37.41yd³, never the "or =" Alert it offered (row 337; '
      'prototype change note of 25 November 2026, item 2)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final landed = bloc.stream.firstWhere(
          (state) => state.tape.endsWithResult,
        );
        for (final key
            in '[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft 5 ='.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
        await landed;
      },
      verify: (bloc) {
        expect(bloc.state.toastsRaised, 0);
        expect(
          [
            for (final chip in bloc.state.chipsList)
              '${chip.label}${chip.value}',
          ],
          ['Length12ft', 'Width10ft', 'Height8ft 5in', 'Volume37.41yd³'],
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 77 under a named size: Length 12 Feet Width 10 Feet Height 8 '
      'Feet 55 then = shows "55 has no unit yet" / "Press Inch for 8ft '
      '55in." while the strip offers the area, and the tape does not '
      'change',
      build: calculatorBlocForTests,
      act: (bloc) =>
          pressAll(bloc, '[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft 5 5 ='),
      verify: (bloc) {
        expect(
          bloc.state.toast,
          const CalculatorPartHasNoUnitYetToast(
            number: '55',
            value: '8ft 55in',
            unit: Unit.inch,
            offersEquals: false,
            refusedEquals: true,
          ),
        );
        expect(
          bloc.state.tape,
          pressed('[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft 5 5'),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 69: 12 Feet 5 then m shows "Can\'t append meters here" / "A '
      'value stays in one system. Press Inch to finish 12ft 5in." and '
      'the tape does not change',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 5 m'),
      verify: (bloc) {
        const toast = CalculatorPartRefusesUnitToast(
          refusedUnit: Unit.metre,
          typed: '12ft 5',
          value: '12ft 5in',
          unit: Unit.inch,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('1 2 ft 5'));
        expect(labels.toastTitle(toast), "Can't append meters here");
        expect(
          labels.toastBody(toast),
          'A value stays in one system. Press Inch to finish 12ft 5in.',
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'row 73: 12 Feet 5 then Lbs shows "Can\'t add a weight here" / '
      '"12ft 5 is a length. Press Inch to finish 12ft 5in." and the tape '
      'does not change; never 12ft 5lbs',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 5 lbs'),
      verify: (bloc) {
        const toast = CalculatorPartRefusesUnitToast(
          refusedUnit: Unit.pound,
          typed: '12ft 5',
          value: '12ft 5in',
          unit: Unit.inch,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('1 2 ft 5'));
        expect(labels.toastTitle(toast), "Can't add a weight here");
        expect(
          labels.toastBody(toast),
          '12ft 5 is a length. Press Inch to finish 12ft 5in.',
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a metric key on a metric part keeps "has no unit yet": 1 m 5 then '
      'm names the cm key (row 69 is about a metric key after feet)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 m 5 m'),
      verify: (bloc) {
        expect(
          bloc.state.toast,
          const CalculatorPartHasNoUnitYetToast(
            number: '5',
            value: '1m 5cm',
            unit: Unit.centimetre,
            offersEquals: false,
          ),
        );
        expect(bloc.state.tape, pressed('1 m 5'));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '= on Width 10 Feet 8 with no other size finishes Width 10ft 8in '
      'and, with no answer to land, says "Nothing to compute yet" (rows 79 '
      'and 304)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final closed = bloc.stream.firstWhere((state) => state.notice != null);
        for (final event in const [
          CalculatorKeySelected('Width'),
          CalculatorDigitPressed('1'),
          CalculatorDigitPressed('0'),
          CalculatorUnitSelected(Unit.foot),
          CalculatorDigitPressed('8'),
          CalculatorEqualsPressed(),
        ]) {
          bloc.add(event);
        }
        await closed;
      },
      verify: (bloc) {
        expect(bloc.state.tape, pressed('[Width] 1 0 ft 8 ='));
        expect(bloc.state.notice, TapeNotice.entryClosedNothingToCompute);
        expect(bloc.state.refusal, isNull);
        expect(
          bloc.state.toast,
          const CalculatorNothingToComputeToast(value: '10ft 8in'),
        );
        expect(bloc.state.toastsRaised, 1);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'D:M:S after 12 Feet 5 reads "5 has no unit yet" too, rather than '
      'being refused with no word (Section 6: "a key other than Inch and '
      '= is refused")',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 5 [DMS]'),
      verify: (bloc) {
        expect(
          bloc.state.toast,
          const CalculatorPartHasNoUnitYetToast(
            number: '5',
            value: '12ft 5in',
            unit: Unit.inch,
            offersEquals: false,
          ),
        );
        expect(bloc.state.tape, pressed('1 2 ft 5'));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'every other key after 12 Feet 5 reads the same Alert (Section 6: '
      '"a key other than Inch and = is refused"): Width and + keep the '
      'part typed; a part after metres names the cm key',
      build: calculatorBlocForTests,
      act: (bloc) async {
        await pressAll(bloc, '1 2 ft 5 [Width]');
        final plus = bloc.stream.firstWhere((state) => state.toastsRaised == 2);
        bloc.add(const CalculatorOperatorPressed(Operator.add));
        await plus;
        final metres = bloc.stream.firstWhere(
          (state) => state.toastsRaised == 3,
        );
        for (final event in const [
          CalculatorControlActioned(ControlAction.clearAll),
          CalculatorDigitPressed('1'),
          CalculatorUnitSelected(Unit.metre),
          CalculatorDigitPressed('5'),
          CalculatorUnitSelected(Unit.foot),
        ]) {
          bloc.add(event);
        }
        await metres;
      },
      verify: (bloc) {
        const toast = CalculatorPartHasNoUnitYetToast(
          number: '5',
          value: '1m 5cm',
          unit: Unit.centimetre,
          offersEquals: false,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('1 m 5'));
        expect(
          labels.toastBody(toast),
          'Press cm for 1m 5cm. Or press ⌫, then + or ×.',
        );
      },
    );

    for (final (keys, title, body) in [
      ('1 2 ft 0 ft', '0 has no unit yet', 'Press Inch for 12ft 0in.'),
      (
        '1 9 9 9 9 9 9 9 ft 5 ft',
        '5 has no unit yet',
        'Press Inch for 19999999ft 5in.',
      ),
      ('1 2 ft 5 5 ⌫ ft', '5 has no unit yet', 'Press Inch for 12ft 5in.'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'row 101 at the edges: $keys reads "$title" / "$body …" (zero, '
        'the largest value under the limit, ⌫ after an edit)',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final told = bloc.stream.firstWhere(
            (state) => state.toast is CalculatorPartHasNoUnitYetToast,
          );
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              '+' => const CalculatorOperatorPressed(Operator.add),
              '=' => const CalculatorEqualsPressed(),
              '⌫' => const CalculatorControlActioned(ControlAction.delete),
              _ => CalculatorDigitPressed(key),
            });
          }
          await told;
        },
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorPartHasNoUnitYetToast>());
          if (toast case final told?) {
            expect(labels.toastTitle(told), title);
            expect(labels.toastBody(told), '$body Or press ⌫, then + or ×.');
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'an older chain is not read: after 5 + 3 = the 1 starts a new tape, '
      'and 12 Feet 5 then Feet there reads the row 101 Alert',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final banked = bloc.stream.firstWhere(
          (state) => state.bankedTape != null,
        );
        bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorDigitPressed('1'));
        await banked;
        await pressAll(bloc, '2 ft 5 ft');
      },
      verify: (bloc) {
        expect(bloc.state.tape, pressed('1 2 ft 5'));
        expect(
          bloc.state.toast,
          const CalculatorPartHasNoUnitYetToast(
            number: '5',
            value: '12ft 5in',
            unit: Unit.inch,
            offersEquals: false,
          ),
        );
      },
    );

    for (final (keys, toast, body) in [
      (
        '[Width] 1 0 . 5 ft 5 5 ft',
        const CalculatorPartHasNoUnitYetToast(
          number: '55',
          value: '10.5ft 55in',
          unit: Unit.inch,
          offersEquals: false,
        ),
        'Press Inch for 10.5ft 55in. Or press ⌫, then + or ×.',
      ),
      (
        '1 2 . 5 ft 5 5 =',
        const CalculatorPartHasNoUnitYetToast(
          number: '55',
          value: '12.5ft 55in',
          unit: Unit.inch,
          offersEquals: false,
          refusedEquals: true,
        ),
        'Press Inch for 12.5ft 55in.',
      ),
      (
        '1 2 ft 5 [SIN]',
        const CalculatorPartHasNoUnitYetToast(
          number: '5',
          value: '12ft 5in',
          unit: Unit.inch,
          offersEquals: false,
        ),
        'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
      ),
      (
        '1 2 ft 5 (',
        const CalculatorPartHasNoUnitYetToast(
          number: '5',
          value: '12ft 5in',
          unit: Unit.inch,
          offersEquals: false,
        ),
        'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
      ),
      (
        '1 2 ft 5 yd',
        const CalculatorPartHasNoUnitYetToast(
          number: '5',
          value: '12ft 5in',
          unit: Unit.inch,
          offersEquals: false,
        ),
        'Press Inch for 12ft 5in. Or press ⌫, then + or ×.',
      ),
      (
        '( 1 2 ft 5 5 =',
        const CalculatorPartHasNoUnitYetToast(
          number: '55',
          value: '12ft 55in',
          unit: Unit.inch,
          offersEquals: false,
        ),
        'Press Inch for 12ft 55in. Or press ⌫, then + or ×.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys shows "${toast.number} has no unit yet" / "$body" (decimal '
        'feet decide by the typed number as whole feet do; a trig key, '
        'the bracket key and Yards are refused like Feet; = inside a '
        'bracket is the bracket\'s refusal, row 28, so it keeps the ⌫ '
        'sentence)',
        build: calculatorBlocForTests,
        act: (bloc) async {
          final told = bloc.stream.firstWhere(
            (state) => state.toast is CalculatorPartHasNoUnitYetToast,
          );
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'yd' => const CalculatorUnitSelected(Unit.yard),
              '.' => const CalculatorDigitPressed('.'),
              '=' => const CalculatorEqualsPressed(),
              '(' => const CalculatorControlActioned(ControlAction.paren),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
          await told;
        },
        verify: (bloc) {
          expect(bloc.state.toast, toast);
          expect(labels.toastBody(toast), body);
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'row 77 at its edge: an inch part of exactly 12 is refused on = '
      'with "12 has no unit yet" / "Press Inch for 12ft 12in."',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '1 2 ft 1 2 ='),
      verify: (bloc) {
        final toast = bloc.state.toast;
        expect(toast, isA<CalculatorPartHasNoUnitYetToast>());
        if (toast case final told?) {
          expect(labels.toastTitle(told), '12 has no unit yet');
          expect(labels.toastBody(told), 'Press Inch for 12ft 12in.');
        }
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a reopened chip made 12ft 55 inside the edit keeps the editing '
      'guard on = (Section 5.5), never the row 77 words',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.toast != null);
        for (final key in '1 2 ft 5 in + 1 ft ='.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            '=' => const CalculatorEqualsPressed(),
            '+' => const CalculatorOperatorPressed(Operator.add),
            _ => CalculatorDigitPressed(key),
          });
        }
        bloc
          ..add(const CalculatorChipTapped(0))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorEqualsPressed());
        await told;
      },
      verify: (bloc) {
        expect(
          bloc.state.toast,
          const CalculatorFinishValueToast(value: '12ft 55'),
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a reopened chip left as 12ft 5 keeps the editing guard "Finish '
      'this value first" on = (Section 5.5)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.toast != null);
        for (final key in '1 2 ft 5 in + 1 ft ='.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            '=' => const CalculatorEqualsPressed(),
            '+' => const CalculatorOperatorPressed(Operator.add),
            _ => CalculatorDigitPressed(key),
          });
        }
        bloc
          ..add(const CalculatorChipTapped(0))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorEqualsPressed());
        await told;
      },
      verify: (bloc) {
        expect(
          bloc.state.toast,
          const CalculatorFinishValueToast(value: '12ft 5'),
        );
      },
    );
  });
}
