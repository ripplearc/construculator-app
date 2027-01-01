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

  CalculatorEvent eventOf(String key) => switch (key) {
    'ft' => const CalculatorUnitSelected(Unit.foot),
    'in' => const CalculatorUnitSelected(Unit.inch),
    'yd' => const CalculatorUnitSelected(Unit.yard),
    'bf' => const CalculatorUnitSelected(Unit.boardFoot),
    '×' => const CalculatorOperatorPressed(Operator.multiply),
    '(' => const CalculatorControlActioned(ControlAction.paren),
    '⌫' => const CalculatorControlActioned(ControlAction.delete),
    '=' => const CalculatorEqualsPressed(),
    _ when key.startsWith('tap:') => CalculatorChipTapped(
      int.parse(key.substring(4)),
    ),
    _ when key.startsWith('[') => CalculatorKeySelected(
      key.substring(1, key.length - 1),
    ),
    _ => CalculatorDigitPressed(key),
  };

  /// The tape after [keys] pressed on the engine directly.
  Tape pressed(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      final outcome = switch (key) {
        'ft' => current.pressUnit(Unit.foot),
        'in' => current.pressUnit(Unit.inch),
        '/' => current.typeFraction(),
        _ when key.startsWith('[') => current.pressFunctionKey(
          key.substring(1, key.length - 1),
        ),
        _ => current.typeDigit(key),
      };
      if (outcome case TapeChanged(:final tape)) current = tape;
    }
    return current;
  }

  List<String> chipsOf(CalculatorState state) => [
    for (final chip in state.tape.chips)
      switch (chip) {
        ValueChip(:final key, :final operator, :final entry) => [
          ?operator?.symbol,
          ?key,
          entry.text,
        ].join(' '),
        BracketChip() => 'bracket',
        _ => 'answer',
      },
  ];

  void refuses(
    String keys, {
    required String title,
    required String body,
    required List<String> stays,
  }) => blocTest<CalculatorBloc, CalculatorState>(
    '$keys: "$title" / "$body"',
    build: calculatorBlocForTests,
    act: (bloc) async {
      final told = bloc.stream.firstWhere((state) => state.toast != null);
      keys.split(' ').map(eventOf).forEach(bloc.add);
      await told;
    },
    verify: (bloc) {
      final toast = bloc.state.toast;
      if (toast == null) return fail('no Alert is shown');
      expect(labels.toastTitle(toast), title);
      expect(labels.toastBody(toast), body);
      expect(chipsOf(bloc.state), stays);
    },
  );

  group('A chip reopened by a tap is refused its area with the same Alert as '
      'without the tap (rule 4.5; review of 24 December)', () {
    refuses(
      '[Length] 3 in 2 in tap:1 in',
      title: 'Last Inch press did nothing',
      body:
          'Length 3in does not go with 2in². 2 stays 2in. Press × to '
          'multiply.',
      stays: ['Length 3in', '2in'],
    );
    refuses(
      '[Length] 2 0 in [Height] 9 in 5 0 in tap:2 in',
      title: 'Last Inch press did nothing',
      body: 'Length 20in and Height 9in already make an area. 50 stays 50in.',
      stays: ['Length 20in', 'Height 9in', '50in'],
    );
    refuses(
      '[Height] 9 in 5 0 in in tap:1 in',
      title: 'Last Inch press did nothing',
      body: 'Height 9in goes with 50in², not 50in³. Press = for the volume.',
      stays: ['Height 9in', '50in²'],
    );
    refuses(
      '5 0 in [Length] 3 in tap:0 in',
      title: 'Last Inch press did nothing',
      body:
          'Length 3in does not go with 50in². 50 stays 50in. Press × to '
          'multiply.',
      stays: ['50in', 'Length 3in'],
    );
  });

  group('A named size after a volume is refused and the volume stays (rule '
      '4.5; review of 24 December)', () {
    for (final key in ['Length', 'Width', 'Rise', 'Run', 'Radius', 'Diag']) {
      refuses(
        '2 in in in [$key]',
        title: 'Last $key press did nothing',
        body: '$key does not go with 2in³. To use $key, press C first.',
        stays: ['2in³'],
      );
    }
    refuses(
      '1 2 3 4 5 6 7 8 in in in [Length]',
      title: 'Last Length press did nothing',
      body:
          'Length does not go with 12345678in³. To use Length, press C first.',
      stays: ['12345678in³'],
    );
    for (final keys in [
      '5 0 in in in [Height]',
      '5 0 in in in tap:0 [Height]',
      '5 0 in in in tap:0 tap:0 [Height]',
    ]) {
      refuses(
        keys,
        title: 'Last Height press did nothing',
        body:
            'Height goes with 50in², not 50in³. Press ⌫ for 50in², then press '
            'Height.',
        stays: ['50in³'],
      );
    }
    for (final (keys, volume, stays) in [
      ('2 7 ft ft ft yd [Height]', '1yd³', ['1yd³']),
      ('2 bf [Height]', '2bf', ['2bf']),
      ('( 2 ft × 2 ft × 2 ft ( [Height]', '8ft³', ['bracket']),
      ('2 in in in 3 in in [Height]', '2in³', ['2in³', '3in²']),
      ('2 in in in 3 in in in [Height]', '3in³', ['2in³', '3in³']),
      ('2 in in in 3 in in in tap:0 [Height]', '3in³', ['2in³', '3in³']),
    ]) {
      refuses(
        keys,
        title: 'Last Height press did nothing',
        body: 'Height does not go with $volume. To use Height, press C first.',
        stays: stays,
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      '50 Inch Inch Inch, then ⌫ and Height as the Alert says: Height goes on '
      'beside 50in²',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final accepted = bloc.stream.firstWhere(
          (state) => state.tape.chips.length == 2,
        );
        '5 0 in in in [Height] ⌫ [Height]'
            .split(' ')
            .map(eventOf)
            .forEach(bloc.add);
        await accepted;
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(chipsOf(bloc.state), ['50in²', 'Height ']);
      },
    );

    for (final key in ['Length', 'Height']) {
      blocTest<CalculatorBloc, CalculatorState>(
        '2 Inch Inch Inch × 3 =, then $key: after = nothing changes, the key '
        'starts a new tape (rule 4.9)',
        build: calculatorBlocForTests,
        act: (bloc) async {
          '2 in in in × 3 ='.split(' ').map(eventOf).forEach(bloc.add);
          await bloc.stream.firstWhere(
            (state) => state.tape.chips.lastOrNull is ResultChip,
          );
          final started = bloc.stream.first;
          bloc.add(eventOf('[$key]'));
          await started;
        },
        verify: (bloc) {
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          expect(chipsOf(bloc.state), ['$key ']);
        },
      );
    }
  });

  group('With Height and something else on the tape the Alert does not say '
      '"Press Height" (review of 24 December)', () {
    for (final (keys, key, area, stays) in [
      (
        '2 in in [Height] 9 in × 3 [Length]',
        'Length',
        '2in²',
        ['2in²', 'Height 9in', '× 3'],
      ),
      (
        '2 in in 3 in in [Height] 9 in [Length]',
        'Length',
        '3in²',
        ['2in²', '3in²', 'Height 9in'],
      ),
      (
        '2 in in 3 in in [Height] 9 in [Rise]',
        'Rise',
        '3in²',
        ['2in²', '3in²', 'Height 9in'],
      ),
    ]) {
      refuses(
        keys,
        title: 'Last $key press did nothing',
        body:
            '$key does not go with $area. Press × to multiply, or C to start '
            'again.',
        stays: stays,
      );
    }
    refuses(
      '2 in in 3 in in [Width]',
      title: 'Last Width press did nothing',
      body:
          'Only Height goes with 3in². Press Height for a volume, or press × '
          'to multiply.',
      stays: ['2in²', '3in²'],
    );
  });

  group('CA-1581: a typed area or volume does not sit next to named sizes '
      '(decision tree rows 585, 586, 597 and 619)', () {
    Future<void> pressAll(CalculatorBloc bloc, String keys) async {
      final told = bloc.stream.firstWhere((state) => state.toast != null);
      for (final key in keys.split(' ')) {
        bloc.add(switch (key) {
          'ft' => const CalculatorUnitSelected(Unit.foot),
          'in' => const CalculatorUnitSelected(Unit.inch),
          '/' => const CalculatorFractionPressed(),
          '×' => const CalculatorOperatorPressed(Operator.multiply),
          '+' => const CalculatorOperatorPressed(Operator.add),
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
      await told;
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'Length 20 Inch Height 9 Inch 50 Inch, then Inch: the red Alert '
      '"Last Inch press did nothing" names the two sizes and the value '
      'that stays, and the tape does not change (acceptance criterion '
      '5; the words of 26 November 2026)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '[Length] 2 0 in [Height] 9 in 5 0 in in'),
      verify: (bloc) {
        const toast = CalculatorBesideNamedSizesToast(
          unit: Unit.inch,
          sizeKeys: ['Length', 'Height'],
          sizeValues: ['20in', '9in'],
          sizesMakeAnArea: true,
          number: '50',
          value: '50in',
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.toastsRaised, 1);
        expect(
          bloc.state.tape,
          pressed('[Length] 2 0 in [Height] 9 in 5 0 in'),
        );
        expect(labels.toastTitle(toast), 'Last Inch press did nothing');
        expect(
          labels.toastBody(toast),
          'Length 20in and Height 9in already make an area. 50 stays 50in.',
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Length 3 Inch 2 Inch, then Inch: refused next to the one named '
      'size with "Last Inch press did nothing" / "Length 3in does not go '
      'with 2in². 2 stays 2in. Press × to multiply." (row 619, Case 1)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '[Length] 3 in 2 in in'),
      verify: (bloc) {
        const toast = CalculatorBesideNamedSizesToast(
          unit: Unit.inch,
          sizeKeys: ['Length'],
          sizeValues: ['3in'],
          number: '2',
          value: '2in',
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('[Length] 3 in 2 in'));
        expect(labels.toastTitle(toast), 'Last Inch press did nothing');
        expect(
          labels.toastBody(toast),
          'Length 3in does not go with 2in². 2 stays 2in. Press × to '
          'multiply.',
        );
      },
    );

    for (final key in ['Rise', 'Run', 'Radius', 'Diameter', 'Diag']) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$key 3 Inch 2 Inch, then Inch: $key is a named size too, so the '
        'Alert reads "$key 3in does not go with 2in². …" (row 619, Case '
        '3)',
        build: calculatorBlocForTests,
        act: (bloc) => pressAll(bloc, '[$key] 3 in 2 in in'),
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorBesideNamedSizesToast>());
          expect(bloc.state.tape, pressed('[$key] 3 in 2 in'));
          if (toast case final CalculatorBesideNamedSizesToast told) {
            expect(labels.toastTitle(told), 'Last Inch press did nothing');
            expect(
              labels.toastBody(told),
              '$key 3in does not go with 2in². 2 stays 2in. Press × to '
              'multiply.',
            );
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'Height 9 Inch 50 Inch Inch is accepted (row 586), and a third '
      'Inch is refused: "Last Inch press did nothing" / "Height 9in goes '
      'with 50in², not 50in³. Press = for the volume." and 50in² stays '
      '(row 619, Case 2)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '[Height] 9 in 5 0 in in in'),
      verify: (bloc) {
        const toast = CalculatorBesideNamedSizesToast(
          unit: Unit.inch,
          sizeKeys: ['Height'],
          sizeValues: ['9in'],
          number: '50',
          value: '50in²',
          raisesToAVolume: true,
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('[Height] 9 in 5 0 in in'));
        expect(labels.toastTitle(toast), 'Last Inch press did nothing');
        expect(
          labels.toastBody(toast),
          'Height 9in goes with 50in², not 50in³. Press = for the volume.',
        );
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Height 9 Inch 50 Feet Feet, then Feet: the Alert names Feet and '
      'the feet area "Height 9in goes with 50ft², not 50ft³. …" (row 619, '
      'Case 2)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '[Height] 9 in 5 0 ft ft ft'),
      verify: (bloc) {
        final toast = bloc.state.toast;
        expect(bloc.state.tape, pressed('[Height] 9 in 5 0 ft ft'));
        expect(toast, isA<CalculatorBesideNamedSizesToast>());
        if (toast case final CalculatorBesideNamedSizesToast told) {
          expect(labels.toastTitle(told), 'Last Feet press did nothing');
          expect(
            labels.toastBody(told),
            'Height 9in goes with 50ft², not 50ft³. Press = for the '
            'volume.',
          );
        }
      },
    );

    for (final (keys, sizes, number, value, body) in [
      (
        '[Length] 2 0 in [Height] 9 in 0 in in',
        ['Length', 'Height'],
        '0',
        '0in',
        'Length 20in and Height 9in already make an area. 0 stays 0in.',
      ),
      (
        '[Length] 2 0 in [Width] 1 0 in [Height] 9 in 5 0 in in',
        ['Length', 'Width', 'Height'],
        '50',
        '50in',
        'Length 20in and Width 10in already make an area. 50 stays 50in.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        'row 585 at the edges: $keys reads "$body" (zero, three sizes; a '
        'fraction is never raised: it joins the size before it or '
        'converts)',
        build: calculatorBlocForTests,
        act: (bloc) => pressAll(bloc, keys),
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorBesideNamedSizesToast>());
          if (toast case CalculatorBesideNamedSizesToast told) {
            expect(told.sizeKeys, sizes);
            expect(told.number, number);
            expect(told.value, value);
            expect(labels.toastBody(told), body);
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'an older chain with a named size is not read: after Length 20 '
      'Inch × 2 = the 5 starts a new tape, so 50 Inch Inch there is an '
      'area with no size beside it',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final area = bloc.stream.firstWhere(
          (state) => state.tape == pressed('5 0 in in'),
        );
        for (final key in '[Length] 2 0 in × 2 = 5 0 in in'.split(' ')) {
          bloc.add(switch (key) {
            'in' => const CalculatorUnitSelected(Unit.inch),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '=' => const CalculatorEqualsPressed(),
            '[Length]' => const CalculatorKeySelected('Length'),
            _ => CalculatorDigitPressed(key),
          });
        }
        await area;
      },
      verify: (bloc) => expect(bloc.state.refusal, isNull),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '2 Inch Inch, then Length: refused at once with "Last Length press '
      'did nothing" / "Only Height goes with 2in². …", and 2in² stays '
      'with its offers (acceptance criterion 6; row 597)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '2 in in [Length]'),
      verify: (bloc) {
        const toast = CalculatorOnlyHeightGoesWithAnAreaToast(
          key: 'Length',
          area: '2in²',
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('2 in in'));
        expect(bloc.state.valueText, '2in²');
        expect(bloc.state.conversions, isNotEmpty);
        expect(labels.toastTitle(toast), 'Last Length press did nothing');
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '2 Inch Inch, then Rise: refused as Length is, with "Last Rise press '
      'did nothing" / "Only Height goes with 2in². Press Height for a '
      'volume, or press × to multiply." (row 619, Case 3; R2, review of '
      '17 December)',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '2 in in [Rise]'),
      verify: (bloc) {
        const toast = CalculatorOnlyHeightGoesWithAnAreaToast(
          key: 'Rise',
          area: '2in²',
        );
        expect(bloc.state.toast, toast);
        expect(bloc.state.tape, pressed('2 in in'));
        expect(labels.toastTitle(toast), 'Last Rise press did nothing');
        expect(
          labels.toastBody(toast),
          'Only Height goes with 2in². Press Height for a volume, or '
          'press × to multiply.',
        );
      },
    );

    for (final (keys, stays, title, body) in [
      (
        '[Height] 9 in 5 0 in in [Length]',
        '[Height] 9 in 5 0 in in',
        'Last Length press did nothing',
        'Height 9in and 50in² already make a volume. Press = for 450in³.',
      ),
      (
        '2 in in [Height] 9 in [Length]',
        '2 in in [Height] 9 in',
        'Last Length press did nothing',
        'Height 9in and 2in² already make a volume. Press = for 18in³.',
      ),
      (
        '5 0 ft ft [Height] 9 ft [Rise]',
        '5 0 ft ft [Height] 9 ft',
        'Last Rise press did nothing',
        'Height 9ft and 50ft² already make a volume. Press = for 16.67yd³.',
      ),
      (
        '[Height] 9 in 5 0 ft ft [Diag]',
        '[Height] 9 in 5 0 ft ft',
        'Last Diag press did nothing',
        'Height 9in and 50ft² already make a volume. Press = for 1.39yd³.',
      ),
      (
        '5 0 in in [Height] 9 in 1 / 2 [Length]',
        '5 0 in in [Height] 9 in 1 / 2',
        'Last Length press did nothing',
        'Height 9-1/2in and 50in² already make a volume. Press = for '
            '475in³.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys: refused with "$title" / "$body", Height first in either '
        'order (review of 18 December)',
        build: calculatorBlocForTests,
        act: (bloc) => pressAll(bloc, keys),
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorAreaAndHeightMakeAVolumeToast>());
          expect(bloc.state.tape, pressed(stays));
          if (toast case final CalculatorToast told) {
            expect(labels.toastTitle(told), title);
            expect(labels.toastBody(told), body);
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'a size key refused while a value is reopened names the area the '
      'closed edit leaves, though the answer after it is stale: Pitch 6° '
      'changed to 99°, then Length',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(
        bloc,
        '2 in in [Height] 9 in [Pitch] 6 [Pitch] tap:2 ⌫ 9 9 [Length]',
      ),
      verify: (bloc) => expect(
        bloc.state.toast,
        const CalculatorSizeDoesNotGoWithAnAreaToast(
          key: 'Length',
          area: '2in²',
        ),
      ),
    );

    for (final (keys, area) in [
      ('2 in in [Height] 9 in × 3 [Length]', '2in²'),
      ('[Height] 9 in + 3 in 5 0 in in [Length]', '50in²'),
      ('2 in in [Height] 9 in 5 in × 3 in [Length]', '2in²'),
      ('2 in in [Height] 9 in 5 in × [Length]', '2in²'),
      ('7 in in [Height] 2 0 in ( 2 + 3 ( [Length]', '7in²'),
      ('[Height] 9 in 2 in in 7 in + 1 in [Length]', '2in²'),
      ('5 0 ft ft [Height] 9 ft [SIN] 3 0 [Length]', '50ft²'),
      ('5 0 ft ft [Height] 9 ft [ACOS] . 5 [Length]', '50ft²'),
      ('5 0 ft ft [Height] 9 ft [Pitch] 9 0 [Length]', '50ft²'),
      ('5 0 ft ft [Height] 9 ft [Slope] 0 [Length]', '50ft²'),
      ('5 0 ft ft [Height] 9 ft [Sides] 6 . 5 [Length]', '50ft²'),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys: = may answer what else is on the tape, so the words '
        'promise no volume',
        build: calculatorBlocForTests,
        act: (bloc) => pressAll(bloc, keys),
        verify: (bloc) => expect(
          bloc.state.toast,
          CalculatorSizeDoesNotGoWithAnAreaToast(key: 'Length', area: area),
        ),
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      '2 Inch Inch Height, then Length: Height has no value yet, so the '
      'words of row 597 stay',
      build: calculatorBlocForTests,
      act: (bloc) => pressAll(bloc, '2 in in [Height] [Length]'),
      verify: (bloc) => expect(
        bloc.state.toast,
        const CalculatorOnlyHeightGoesWithAnAreaToast(
          key: 'Length',
          area: '2in²',
        ),
      ),
    );

    for (final (keys, stays, body) in [
      (
        '[Rise] 3 in [Run] 4 in 2 in in',
        '[Rise] 3 in [Run] 4 in 2 in',
        'Rise 3in and Run 4in do not go with 2in². Press × to multiply.',
      ),
      (
        '[Length] 2 0 in [Diag] 5 in 2 in in',
        '[Length] 2 0 in [Diag] 5 in 2 in',
        'Length 20in and Diag 5in do not go with 2in². Press × to '
            'multiply.',
      ),
      (
        '[Rise] 3 in [Height] 9 in 2 ft ft',
        '[Rise] 3 in [Height] 9 in 2 ft',
        'Rise 3in and Height 9in do not go with 2ft². Press × to '
            'multiply.',
      ),
      (
        '[Rise] 3 in [Length] 2 0 in [Run] 4 in 2 in in',
        '[Rise] 3 in [Length] 2 0 in [Run] 4 in 2 in',
        'Rise 3in and Length 20in do not go with 2in². Press × to '
            'multiply.',
      ),
      (
        '[Rise] 3 in [Length] 2 0 in [Height] 9 in 2 in in',
        '[Rise] 3 in [Length] 2 0 in [Height] 9 in 2 in',
        'Length 20in and Height 9in already make an area. 2 stays 2in.',
      ),
    ]) {
      blocTest<CalculatorBloc, CalculatorState>(
        '$keys reads "$body": two of Length, Width and Height take the '
        'words of row 585, any other two the first two sizes (review of '
        '18 December)',
        build: calculatorBlocForTests,
        act: (bloc) => pressAll(bloc, keys),
        verify: (bloc) {
          final toast = bloc.state.toast;
          expect(toast, isA<CalculatorBesideNamedSizesToast>());
          expect(bloc.state.tape, pressed(stays));
          if (toast case final CalculatorToast told) {
            expect(labels.toastTitle(told), startsWith('Last '));
            expect(labels.toastBody(told), body);
          }
        },
      );
    }

    blocTest<CalculatorBloc, CalculatorState>(
      'after the refused Length, Height 9 Inch goes on beside 2in² and '
      'the Alert closes (row 597)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final named = bloc.stream.firstWhere(
          (state) => state.tape == pressed('2 in in [Height] 9 in'),
        );
        await pressAll(bloc, '2 in in [Length]');
        for (final key in ['[Height]', '9', 'in']) {
          bloc.add(switch (key) {
            'in' => const CalculatorUnitSelected(Unit.inch),
            '[Height]' => const CalculatorKeySelected('Height'),
            _ => CalculatorDigitPressed(key),
          });
        }
        await named;
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.refusal, isNull);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'an older chain is not read: after 2 Inch Inch × 3 =, Length '
      'starts a new tape instead of being refused',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final fresh = bloc.stream.firstWhere(
          (state) => state.tape == pressed('[Length] 5 in'),
        );
        for (final key in '2 in in × 3 = [Length] 5 in'.split(' ')) {
          bloc.add(switch (key) {
            'in' => const CalculatorUnitSelected(Unit.inch),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '=' => const CalculatorEqualsPressed(),
            '[Length]' => const CalculatorKeySelected('Length'),
            _ => CalculatorDigitPressed(key),
          });
        }
        await fresh;
      },
      verify: (bloc) => expect(bloc.state.refusal, isNull),
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'Height 9 Inch 50 Inch Inch, then =, lands what the strip leads '
      'with, the sheet count, not Volume 450in³: the row 586 volume offer '
      'that row 619, Case 2 points = at is CA-1570',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final counted = bloc.stream.firstWhere(
          (state) => state.stores.sheetSizes.isNotEmpty,
        );
        for (final key in '[Height] 9 in 5 0 in in'.split(' ')) {
          bloc.add(switch (key) {
            'in' => const CalculatorUnitSelected(Unit.inch),
            '[Height]' => const CalculatorKeySelected('Height'),
            _ => CalculatorDigitPressed(key),
          });
        }
        await counted;
        final landed = bloc.stream.firstWhere(
          (state) => state.tape.chips.last is ResultChip,
        );
        bloc.add(const CalculatorEqualsPressed());
        await landed;
      },
      verify: (bloc) {
        expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
        expect(bloc.state.valueText, '0.011');
        expect(bloc.state.tape.chips.first, isA<ValueChip>());
        expect(bloc.state.tape.chips, hasLength(3));
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      '180 Feet Feet with no named size still makes the area, with its '
      'sheet counts (acceptance criterion 8)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final counted = bloc.stream.firstWhere(
          (state) => state.stores.sheetSizes.isNotEmpty,
        );
        bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot));
        await counted;
      },
      verify: (bloc) {
        expect(bloc.state.toast, isNull);
        expect(bloc.state.tape, pressed('1 8 0 ft ft'));
        expect(bloc.state.valueText, '180ft²');
        expect(bloc.state.suggestions.first.key, Trade.drywall.offerKey);
      },
    );
  });
}
