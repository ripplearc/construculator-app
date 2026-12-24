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
}
