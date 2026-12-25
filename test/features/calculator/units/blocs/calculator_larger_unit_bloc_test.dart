import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/data/models/trade_store_seeds.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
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

  /// Appendix B's sheet sizes under [system], as the engine counts them.
  List<PieceSize> appendixBSheets([
    MeasurementSystem system = MeasurementSystem.imperial,
  ]) => [
    for (final size in TradeStoreSeeds.sizes(SizeStore.sheet, system))
      PieceSize(width: size.width, height: size.height, id: size.seed),
  ];

  /// Appendix B's stores under the system [state] renders by: what the
  /// bloc's watch brings in behind the key that put an area on the display.
  TradeStores storesOf(CalculatorState state) {
    final system = state.tape.preferences.system;
    return TradeStores(
      sheetSizes: appendixBSheets(system),
      masonrySizes: [
        for (final size in TradeStoreSeeds.sizes(SizeStore.masonry, system))
          PieceSize(width: size.width, height: size.height, id: size.seed),
      ],
    );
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
        '−' => const CalculatorOperatorPressed(Operator.subtract),
        '=' => const CalculatorEqualsPressed(),
        _ when key.startsWith('[') => CalculatorKeySelected(
          key.substring(1, key.length - 1),
        ),
        _ => CalculatorDigitPressed(key),
      });
    }
  }

  const sheetSize = DependentKeyId.sheetSize;

  bool saysTheSize(CalculatorState state, String sizeText) => state
      .dependentKeys
      .whereType<CalculatorStoredSizePill>()
      .any((pill) => pill.id == sheetSize && pill.sizeText == sizeText);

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

    test('a tape that ended on a named answer above the limit names that '
        'answer and the error (CA-1571; decision tree rows 153 and 368)', () {
      final sides = pressed(
        '[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft',
      );
      final area = const DeterministicRules()
          .answersFor(sides.namedValues)
          .first;
      final landed = sides.landAnswer('Area', area.value) as TapeChanged;
      expect(
        CalculatorState(bankedTape: landed.tape).toast,
        const CalculatorSavedToHistoryToast(
          resultKey: 'Area',
          resultText: null,
          error: CalculationError.outOfRange,
          carriedForward: false,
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

    blocTest<CalculatorBloc, CalculatorState>(
      '20000 ft × 20000 ft − 1 m² = in acres reads Too large once Metric '
      'arrives from another device, and in acres again once Imperial does '
      '(rule 4.14; CA-1571)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        const keys = '2 0 0 0 0 ft × 2 0 0 0 0 ft − 1 m m =';
        type(bloc, keys);
        await bloc.stream.firstWhere(
          (state) => state.valueText == '9,182.7362acre',
        );
        bloc.add(
          const CalculatorPreferencesArrived(
            CalculatorPreferences(system: MeasurementSystem.metric),
          ),
        );
        final inMetric = await bloc.stream.firstWhere(
          (state) => state.tape.preferences.system == MeasurementSystem.metric,
        );
        expect(inMetric.valueReadsTooLarge, isTrue);
        expect(inMetric.labelKeyId, CalculationError.outOfRange.name);
        bloc.add(
          const CalculatorPreferencesArrived(CalculatorPreferences.defaults),
        );
      },
      verify: (bloc) {
        expect(bloc.state.valueReadsTooLarge, isFalse);
        expect(bloc.state.labelKeyId, Tape.calcKey);
        expect(bloc.state.valueText, '9,182.7362acre');
      },
    );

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

    blocTest<CalculatorBloc, CalculatorState>(
      '99999ft × 99999ft = then Drywal: no stored size has a count the screen '
      'can write, so the covered area is named and the Too large chip follows '
      'it with a silent strip (CA-1571; decision tree row 705)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final landed = bloc.stream.firstWhere(
          (state) => state.tape.endsWithResult,
        );
        type(bloc, '9 9 9 9 9 ft × 9 9 9 9 9 ft =');
        await landed;
        final over = bloc.stream.firstWhere(
          (state) => state.valueReadsTooLarge,
        );
        type(bloc, '[Drywal]');
        await over;
      },
      verify: (bloc) {
        expect(bloc.state.tape.chips.reversed.take(2), [
          isA<ErrorChip>()
              .having(
                (chip) => chip.error,
                'error',
                CalculationError.outOfRange,
              )
              .having(
                (chip) => chip.answerKey,
                'answerKey',
                Trade.drywall.resultKey,
              ),
          isA<ResultChip>().having(
            (chip) => chip.key,
            'key',
            Trade.drywall.coveredAreaKey,
          ),
        ]);
        expect(bloc.state.valueReadsTooLarge, isTrue);
        expect(bloc.state.suggestions, isEmpty);
      },
    );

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

    test('a count over 19,999,999.99 has no text and is marked Too large, '
        'row by row (CA-1571; Section 5.3)', () {
      final area = tapeState(
        pressed('[Length] 7 0 0 0 0 0 0 ft [Width] 1 0 0 ft'),
      );
      final offer = area.suggestions.first;
      final landed = tapeState(switch (area.tape.landAnswer(
        'Area',
        offer.value,
      )) {
        TapeChanged(:final tape) => tape,
        _ => area.tape,
      });
      final table = landed.copyWith(stores: storesOf(landed)).sizeTable!;
      expect(table.areaText, '16,069.7888acre');
      expect(
        [for (final row in table.rows) (row.countText, row.isTooLarge)],
        [('', true), ('19,444,444.44', false), ('17,500,000.00', false)],
      );
    });

    blocTest<CalculatorBloc, CalculatorState>(
      'a side edited so far that the covered area is Too large keeps the '
      'count beside it, with no Alert, and the side typed back brings '
      'both answers back (CA-1571; rule 4.8; decision tree row 665)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        void digits(String typed) {
          for (final digit in typed.split('')) {
            bloc.add(CalculatorDigitPressed(digit));
          }
          bloc.add(const CalculatorUnitSelected(Unit.foot));
        }

        void backspace(int times) {
          for (var i = 0; i < times; i++) {
            bloc.add(const CalculatorControlActioned(ControlAction.delete));
          }
        }

        bloc.add(const CalculatorKeySelected('Length'));
        digits('9999999');
        bloc.add(const CalculatorKeySelected('Width'));
        digits('1');
        bloc.add(const CalculatorKeySelected('Drywal'));
        final offered = await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        final counted = bloc.stream.firstWhere(
          (state) => state.countOnDisplay != null,
        );
        bloc.add(CalculatorSuggestionAccepted(offered.suggestions.first));
        await counted;
        final over = bloc.stream.firstWhere(
          (state) => state.valueReadsTooLarge,
        );
        bloc.add(const CalculatorChipTapped(1));
        backspace(2);
        digits('9999999');
        bloc.add(const CalculatorEqualsPressed());
        final tooLarge = await over;
        expect(tooLarge.chipsList, hasLength(4));
        expect(tooLarge.toast, isNull);
        expect(saysTheSize(tooLarge, '48in x 96in'), isTrue);
        final back = bloc.stream.firstWhere(
          (state) => state.countOnDisplay != null && !state.valueReadsTooLarge,
        );
        bloc.add(const CalculatorChipTapped(1));
        backspace(8);
        digits('2');
        bloc.add(const CalculatorEqualsPressed());
        await back;
      },
      verify: (bloc) {
        expect(
          [for (final chip in bloc.state.chipsList) chip.value],
          ['9999999ft', '2ft', '19,999,998ft²', '624,999.94'],
        );
        expect(saysTheSize(bloc.state, '48in x 96in'), isTrue);
        expect(bloc.state.toast, isNull);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a count that a smaller size takes over the limit keeps its "Sheet '
      'size" button, and the size typed back brings the count back (CA-1571; '
      'rule 4.7; decision tree row 522)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        type(bloc, '2 0 0 ft × 8 0 ft = [Drywal]');
        final offered = await bloc.stream.firstWhere(
          (state) => state.materialCounts.isNotEmpty,
        );
        final counted = bloc.stream.firstWhere(
          (state) => state.countOnDisplay != null,
        );
        bloc.add(CalculatorSuggestionAccepted(offered.suggestions.first));
        expect((await counted).valueText, '500.00');

        final over = bloc.stream.firstWhere(
          (state) => state.valueReadsTooLarge,
        );
        bloc.add(const CalculatorSizePillEdited(['1/16Inch', '1/16Inch']));
        final tooLarge = await over;
        expect(saysTheSize(tooLarge, '0.06in x 0.06in'), isTrue);

        final back = bloc.stream.firstWhere(
          (state) => !state.valueReadsTooLarge,
        );
        bloc.add(const CalculatorSizePillEdited(['48Inch', '96Inch']));
        await back;
      },
      verify: (bloc) {
        expect(bloc.state.valueText, '500.00');
        expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
        expect(saysTheSize(bloc.state, '48in x 96in'), isTrue);
        expect(bloc.state.toast, isNull);
      },
    );

    test(
      'a Too large answer that is no count has no size button (CA-1571)',
      () {
        final sides = pressed(
          '[Length] 9 9 9 9 9 9 9 ft [Width] 9 9 9 9 9 9 9 ft',
        );
        final area = const DeterministicRules()
            .answersFor(sides.namedValues)
            .first;
        final landed = sides.landAnswer('Area', area.value) as TapeChanged;

        expect(tapeState(landed.tape).valueReadsTooLarge, isTrue);
        expect(tapeState(landed.tape).countOnDisplay, isNull);
      },
    );

    blocTest<CalculatorBloc, CalculatorState>(
      'a weight that an edit takes over the limit stays as Too large with no '
      'Alert, and reads its number again after the next edit (CA-1571; '
      'decision tree row 804)',
      build: calculatorBlocForTests,
      act: (bloc) async {
        void factor(String digit) {
          bloc
            ..add(const CalculatorChipTapped(1))
            ..add(const CalculatorControlActioned(ControlAction.delete))
            ..add(CalculatorDigitPressed(digit))
            ..add(const CalculatorEqualsPressed());
        }

        CalculatorSuggestion? weightIn(CalculatorState state) => state
            .suggestions
            .where((offer) => offer.weight != null)
            .firstOrNull;

        final offered = bloc.stream.firstWhere(
          (state) => weightIn(state) != null && state.tape.endsWithResult,
        );
        type(bloc, '9 0 0 0 0 0 0 yd yd yd × 1 =');
        final weighed = bloc.stream.firstWhere(
          (state) => state.tape.acceptedWeights.isNotEmpty,
        );
        bloc.add(CalculatorSuggestionAccepted(weightIn(await offered)!));
        await weighed;
        final over = bloc.stream.firstWhere(
          (state) => state.valueReadsTooLarge,
        );
        factor('2');
        final tooLarge = await over;
        expect(tooLarge.chipsList, hasLength(4));
        expect(tooLarge.chipsList.last.type, CoreCalculatorChipType.error);
        expect(tooLarge.toast, isNull);
        final back = bloc.stream.firstWhere(
          (state) => state.tape.editing == null && !state.valueReadsTooLarge,
        );
        factor('1');
        await back;
      },
      verify: (bloc) {
        expect(bloc.state.chipsList.last.value, '18,225,000 ton');
        expect(bloc.state.toast, isNull);
      },
    );
  });
}
