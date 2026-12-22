import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../utils/calculator_test_harness.dart';

void main() {
  final labels = CalculatorLabelFormatter(AppLocalizationsEn());

  TapeOutcome pressOnce(Tape tape, String key) => switch (key) {
    'ft' => tape.pressUnit(Unit.foot),
    'lbs' => tape.pressUnit(Unit.pound),
    '×' => tape.pressOperator(Operator.multiply),
    '+' => tape.pressOperator(Operator.add),
    '=' => tape.pressEquals(),
    '%' => tape.pressPercent(),
    '(' => tape.pressBracket(),
    _ when key.startsWith('[') => tape.pressFunctionKey(
      key.substring(1, key.length - 1),
    ),
    _ => tape.typeDigit(key),
  };

  /// The tape after [keys] pressed on the engine directly.
  Tape pressed(String keys) {
    var current = const Tape();
    for (final key in keys.split(' ')) {
      if (pressOnce(current, key) case TapeChanged(:final tape)) {
        current = tape;
      }
    }
    return current;
  }

  List<String> row2(CalculatorState state) => [
    for (final suggestion in state.conversions) suggestion.text,
  ];

  String? tipOf(String keys) =>
      switch (CalculatorState(tape: pressed(keys)).stripNote) {
        final CalculatorPercentTipNote tip => labels.noteText(tip),
        _ => null,
      };

  group('No number above 19,999,999.99 on the page (CA-1201; Section 5.3)', () {
    test('the percent tip writes the total and the amount in one unit, the '
        'yd³ one of them needs', () {
      expect(
        tipOf('1 0 0 0 ft × 1 0 0 0 ft × 2 7 0 ft + 1 0 %'),
        'Adds 10% of the total 10,000,000yd³ = 1,000,000yd³.',
        reason: 'never a number above the limit (Section 5.3)',
      );
      expect(
        tipOf('1 0 0 0 ft × 1 0 0 0 ft × 2 7 ft + 1 0 %'),
        'Adds 10% of the total 1,000,000yd³ = 100,000yd³.',
        reason: 'the amount is in the unit of the total',
      );
      expect(
        tipOf('1 0 0 0 ft × 1 0 0 0 ft × 1 0 . 8 ft + 2 0 0 %'),
        'Adds 200% of the total 400,000yd³ = 800,000yd³.',
        reason: 'the total is in the unit an amount above the limit takes',
      );
      expect(
        tipOf('1 0 0 0 ft × 1 0 0 ft × 1 0 ft + 1 0 %'),
        'Adds 10% of the total 1,000,000ft³ = 100,000ft³.',
        reason: 'both are under the limit, so both keep their unit',
      );
    });

    test('the value of an open bracket is written in the unit it lands '
        'in', () {
      expect(
        CalculatorState(
          tape: pressed('( 1 0 0 0 ft × 1 0 0 0 ft × 2 7 ft ('),
        ).valueText,
        '1,000,000yd³',
      );
      expect(
        CalculatorState(tape: pressed('( 3 0 ft × 4 ft × 4 ft (')).valueText,
        '480ft³',
        reason: 'under the limit it keeps its unit',
      );
    });

    test('a conversion above the limit is left out of row 2 (row 70; '
        'Section 5.3)', () {
      expect(
        row2(CalculatorState(tape: pressed('[Length] 2 0 0 0 0 0 0 ft'))),
        ['666,666.67yd', '609,600m'],
      );
    });

    test('a pitch typed as a fraction before the calculator had a limit '
        'reads as it was typed when no text can write its rise', () {
      for (final (digits, text) in const [
        ('99999999999999999', '99999999999999999/12in'),
        ('3', '3in/12in'),
      ]) {
        final saved = Tape(
          chips: [
            ValueChip(
              key: 'Pitch',
              entry: EntryBuffer([
                Token(digits: digits, denominator: '12', unit: Unit.inch),
              ]),
              readsDegrees: true,
              isActive: false,
            ),
          ],
        );

        expect(CalculatorState(tape: saved).valueText, text);
      }
    });

    test('a number typed before the calculator had a limit leaves out the '
        'conversions no text can write, when its chip is tapped', () {
      const digits = '100000000000000';
      const saved = Tape(
        chips: [
          ValueChip(
            entry: EntryBuffer([
              Token(digits: digits, unit: Unit.foot, power: 2),
            ]),
            isActive: false,
          ),
          ValueChip(
            operator: Operator.divide,
            entry: EntryBuffer([Token(digits: digits)]),
            isActive: false,
          ),
          ResultChip(
            key: Tape.calcKey,
            value: Area(1, unit: Unit.foot),
          ),
        ],
      );
      final state = CalculatorState(
        tape: (saved.tapChip(0) as TapeChanged).tape,
      );

      expect(row2(state), isEmpty);
      expect(state.sizeTable, isNull);
      expect(state.hasDetails, isFalse);
    });

    blocTest<CalculatorBloc, CalculatorState>(
      '1000ft × 1000ft × 27ft + 2lbs: the Alert writes the volume in the '
      'yd³ it lands in',
      build: calculatorBlocForTests,
      act: (bloc) async {
        final told = bloc.stream.firstWhere((state) => state.toast != null);
        for (final key in '1000 ft × 1000 ft × 27 ft + 2 lbs ='.split(' ')) {
          switch (key) {
            case 'ft':
              bloc.add(const CalculatorUnitSelected(Unit.foot));
            case 'lbs':
              bloc.add(const CalculatorUnitSelected(Unit.pound));
            case '×':
              bloc.add(const CalculatorOperatorPressed(Operator.multiply));
            case '+':
              bloc.add(const CalculatorOperatorPressed(Operator.add));
            case '=':
              bloc.add(const CalculatorEqualsPressed());
            default:
              key.split('').map(CalculatorDigitPressed.new).forEach(bloc.add);
          }
        }
        await told;
      },
      verify: (bloc) => expect(
        labels.toastBody(bloc.state.toast!),
        '1,000,000yd³ is a volume and 2lbs is a weight. Tap 2lbs to change '
        'it.',
      ),
    );

    late FakeTradeStoresRepository stores;

    setUp(() => stores = FakeTradeStoresRepository());
    tearDown(() => stores.dispose());

    blocTest<CalculatorBloc, CalculatorState>(
      'a smaller size that takes the count above the limit is stored, '
      'and the count stays in place as Too large, with no Alert that it was '
      'removed (CA-1571; decision tree row 522)',
      build: () => calculatorBlocForTests(stores: stores),
      act: (bloc) async {
        for (final digit in '4000000'.split('')) {
          bloc.add(CalculatorDigitPressed(digit));
        }
        bloc
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot));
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
        bloc.add(const CalculatorSizePillEdited(['3Inch', '3Inch']));
        await over;
      },
      verify: (bloc) async {
        expect(
          [for (final chip in bloc.state.chipsList) (chip.label, chip.value)],
          [(null, '4000000ft²'), (CalculationError.outOfRange.name, null)],
        );
        expect(bloc.state.toast, isNull);
        final sheets = await stores
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;
        expect(
          const QuantityFormatter().formatPieceSize(sheets.first.piece),
          '3in x 3in',
        );
      },
    );
  });
}
