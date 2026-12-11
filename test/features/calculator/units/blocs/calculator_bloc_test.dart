import 'dart:async';

import 'package:auto_injector/auto_injector.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/data/data_source/powersync_local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/models/calculator_preferences_dto.dart';
import 'package:construculator/features/calculator/data/models/trade_store_seeds.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/trade_stores_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/history_entry.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/presentation/formatters/calculator_label_formatter.dart';
import 'package:construculator/features/calculator/presentation/formatters/size_entry_parser.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/l10n/generated/app_localizations_en.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/calculator_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../helpers/fake_trade_stores_database.dart';
import '../../helpers/trade_stores_repository_factory.dart';
import '../../utils/calculator_test_harness.dart';

/// The calculation library's fake history with a gate on its writes: while
/// [gate] is set, a bank waits for it, so a test can press keys, or leave
/// the calculator, before the store has answered.
class _GatedHistory extends FakeCalculationSessionRepository {
  Completer<void>? gate;

  /// Whether the watch reports every bank and delete, as the real store
  /// does; off for the key tests, whose state lists are about the keys,
  /// and on for the history stage's own group (U2).
  bool watchesChanges = false;

  /// An error the watch raises after its first answer, when set.
  Object? watchError;

  /// How many watches that report every change are listened to now.
  int liveWatches = 0;

  @override
  Stream<List<CalculationSession>> watchSessions() {
    if (!watchesChanges) return Stream.value(List.unmodifiable(sessions));
    final error = watchError;
    if (error == null) {
      return Stream.multi((controller) {
        liveWatches++;
        final subscription = super.watchSessions().listen(
          controller.add,
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.onCancel = () {
          liveWatches--;
          return subscription.cancel();
        };
      });
    }
    return super
        .watchSessions()
        .take(1)
        .asyncExpand(
          (first) => Stream.fromFutures([
            Future.value(first),
            Future<List<CalculationSession>>.error(error),
          ]),
        );
  }

  @override
  Future<Either<Failure, CalculationSession>> bankSession(
    Tape tape, {
    String? title,
  }) async {
    await gate?.future;
    return super.bankSession(tape, title: title);
  }
}

class _GatedStores extends FakeTradeStoresRepository {
  /// While set, a size watch opened now answers only once this completes,
  /// so a test can press keys before the store has answered.
  Completer<void>? gate;

  @override
  Stream<List<StoredSize>> watchSizes(
    SizeStore store,
    MeasurementSystem system,
  ) {
    final opened = gate;
    if (opened == null) return super.watchSizes(store, system);
    return Stream.fromFuture(
      opened.future,
    ).asyncExpand((_) => super.watchSizes(store, system));
  }
}

/// The sheet counts row 1 of [state] still offers, each with its size
/// inside the chip (term 2.10; Section 9, "One chip per stored size").
List<CalculatorSuggestion> countOffers(CalculatorState state) => [
  for (final suggestion in state.suggestions)
    if (suggestion.kind == CalculatorSuggestionKind.materialCount) suggestion,
];

void main() {
  late CalculatorTestHarness harness;
  const metric = Tape(
    preferences: CalculatorPreferences(system: MeasurementSystem.metric),
  );
  late _GatedStores stores;
  late _GatedHistory history;
  late FakeClockImpl clock;
  late FakeTradeStoresDatabase groupOrderDatabase;
  late GroupOrderRepositoryImpl groupOrder;
  late CalculatorBloc bloc;
  AutoInjector? modularRoot;

  // The real chain from the module: the bloc over the settings repository
  // over the auth fakes, with the harness's fakes in place of the
  // bootstrap's so a test can sign a profile in and announce changes.
  setUp(() {
    harness = CalculatorTestHarness();
    Modular.init(CalculatorModule(FakeAppBootstrapFactory.create()));
    modularRoot ??= Modular.get<AutoInjector>();
    Modular.replaceInstance<AuthNotifier>(harness.authNotifier);
    Modular.replaceInstance<AuthManager>(harness.authManager);
    Modular.replaceInstance<ActiveUserProvider>(harness.activeUserProvider);
    stores = _GatedStores();
    // TODO: [CA-1536] Build the bloc over the real TradeStoresRepositoryImpl
    // and a fake database, as the use case tests do.
    // https://ripplearc.youtrack.cloud/issue/CA-1536
    Modular.replaceInstance<TradeStoresRepository>(stores);
    history = _GatedHistory();
    Modular.replaceInstance<CalculationSessionRepository>(history);
    clock = FakeClockImpl(history.now);
    Modular.replaceInstance<Clock>(clock);
    groupOrderDatabase = FakeTradeStoresDatabase();
    // ignore: no_direct_instantiation
    groupOrder = GroupOrderRepositoryImpl(
      // ignore: no_direct_instantiation
      dataSource: PowerSyncLocalGroupOrderDataSource(
        database: groupOrderDatabase,
      ),
      clock: FakeClockImpl(DateTime.utc(2026, 12, 7, 9)),
      defaultOrder: CalculatorGroupId.defaultOrder,
    );
    Modular.replaceInstance<GroupOrderRepository>(groupOrder);
    bloc = Modular.get<CalculatorBloc>();
  });

  tearDown(() async {
    // leaving banks the open tape, so history outlives the bloc
    await bloc.close();
    stores.dispose();
    history.dispose();
    groupOrder.dispose();
    await groupOrderDatabase.closeChanges();
    Modular.destroy();
    // Modular.destroy() empties this test's module injector but leaves it in
    // the root, and every later lookup walks all of them: without this the
    // file slows with each test (104 s instead of 5 s at 325 tests).
    (modularRoot as dynamic)?.injectorsList.clear();
    harness.dispose();
  });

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

  /// The tape an operator opens after the result [finished] ends on (rule
  /// 4.9): the result carried forward as a Calc chip, then [keys].
  Tape carriedForward(String finished, String keys) => pressed(
    keys,
    tape: Tape(
      chips: [
        switch (pressed(finished).chips.last) {
          ResultChip(:final value) => ResultChip(
            key: Tape.calcKey,
            value: value,
          ),
          final chip => chip,
        },
      ],
    ),
  );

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

  /// The counts of the area [state] has on screen over Appendix B's sheet
  /// sizes: what the ladder counts once the stores have answered.
  List<TradeCount> sheetCountsOf(CalculatorState state) =>
      const Trades().countsFor(
        Trade.drywall,
        state.areaForCounts!,
        appendixBSheets(state.tape.preferences.system),
      );

  group('CalculatorBloc', () {
    group('walkthrough 11.1: Length 22ft then Width 18ft 8in', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'produces the engine\'s tape step by step, every key a state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          tapeState(pressed('[Length]')),
          tapeState(pressed('[Length] 2')),
          tapeState(pressed('[Length] 2 2')),
          tapeState(pressed('[Length] 2 2 ft')),
          tapeState(pressed('[Length] 2 2 ft [Width]')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8')),
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in')),
        ],
      );

      test('and the state reads the tape back for the display', () {
        final state = tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in'));
        expect(state.tape.beingTyped, isNotNull);
        expect(state.labelKeyId, 'Width');
        expect(state.valueText, '18ft 8in');
        expect(
          [for (final chip in state.chipsList) '${chip.label}${chip.value}'],
          ['Length22ft', 'Width18ft 8in'],
        );
        expect(state.chipsList.first.type, CoreCalculatorChipType.editable);
        expect(state.chipsList.last.type, CoreCalculatorChipType.active);
      });
    });

    group('each key reaches its tape method', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a decimal point, a fraction and an operator',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('.'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorFractionPressed())
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.inch)),
        skip: 8,
        expect: () => [tapeState(pressed('1 . 5 ft + 1 / 2 in'))],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'equals lands the running total: 2ft × 3 = is Calc 6ft 0in',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed()),
        skip: 4,
        expect: () => [tapeState(pressed('2 ft × 3 ='))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '6ft 0in');
          expect(bloc.state.tape.beingTyped, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2ft', '×3', '6ft 0in'],
          );
          expect(bloc.state.chipsList.last.type, CoreCalculatorChipType.result);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ removes the last token and C clears the tape',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.clearAll)),
        skip: 2,
        expect: () => [tapeState(pressed('2 4 ⌫')), CalculatorState.initial()],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key opens a bracket and closes it, as one chip',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        skip: 6,
        expect: () => [tapeState(pressed('2 + ( 3 × 4 ('))],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '3×4'],
          );
          final bracket = bloc.state.chipsList.last;
          expect(bracket.type, CoreCalculatorChipType.bracketClosed);
          expect(bracket.factor, CoreIcons.addOperator);
          expect(
            [for (final chip in bloc.state.chipsList) chip.inert],
            [false, false],
          );
          expect(bloc.state.labelKeyId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an open bracket reads as one with no closing parenthesis',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3')),
        skip: 1,
        expect: () => [tapeState(pressed('( 3'))],
        verify: (bloc) {
          final bracket = bloc.state.chipsList.single;
          expect(bracket.value, '3');
          expect(bracket.type, CoreCalculatorChipType.bracketOpen);
          expect(bracket.factor, isNull);
          expect(bracket.label, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'typing inside a bracket reads as typing: the label and the value '
        'row read the chip inside, the tape the whole bracket',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('4')),
        skip: 5,
        expect: () => [tapeState(pressed('2 + ( 3 × 4'))],
        verify: (bloc) {
          expect(bloc.state.tape.beingTyped, isNotNull);
          expect(bloc.state.labelKeyId, isNull);
          expect(bloc.state.valueText, '4');
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '3×4'],
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.type],
            [
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.bracketOpen,
            ],
          );
          expect(bloc.state.chipsList.last.factor, CoreIcons.addOperator);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the chips before an open bracket are inert until it closes (term '
        '2.22: dimmed and cannot be tapped)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        skip: 3,
        expect: () => [
          tapeState(pressed('2 + ( 3')),
          tapeState(pressed('2 + ( 3 (')),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.inert],
            [false, false],
          );
        },
      );

      test('while a bracket is open every chip before it is inert, and the '
          'bracket itself is not', () {
        final open = tapeState(pressed('2 + ( 3'));
        expect([for (final chip in open.chipsList) chip.inert], [true, false]);
        expect(open.chipsList.last.type, CoreCalculatorChipType.bracketOpen);
      });
    });

    group('what the tape says comes with the state', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a refused key keeps the tape and carries the refusal; the next '
        'taken key clears it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorDigitPressed('5')),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
          tapeState(pressed('5')),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the same refusal twice in a row is one state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorEqualsPressed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a refused unit, an unfinished fraction and a zero under the fraction '
        'line each carry their own reason',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorFractionPressed())
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('0')),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.typeANumberFirst),
            refusedUnit: Unit.foot,
          ),
          tapeState(pressed('1')),
          tapeState(pressed('1 /')),
          tapeState(pressed('1 /')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('1 /')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.zeroDenominator),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a notice rides with the change that caused it and goes with the next',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3')),
        skip: 3,
        expect: () => [
          tapeState(pressed('2 +'), notice: TapeNotice.emptyBracketsRemoved),
          tapeState(pressed('2 + 3')),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an error chip is read as its error for the label and no value',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('7'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, CalculationError.dimensionError.name);
          expect(bloc.state.valueText, '');
          final chip = bloc.state.chipsList.last;
          expect(chip.label, CalculationError.dimensionError.name);
          expect(chip.value, isNull);
          expect(chip.type, CoreCalculatorChipType.error);
        },
      );
    });

    group('a unit under a length-only key (Section 3, "Takes: A length")', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a weight unit from the Unit group or the unit column is refused '
        'under Width and Height, and the number stays typed for a length '
        'unit to finish',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Height'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.kilogram)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Width] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft [Height]')).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[Width] 5 ft [Height] 5'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft [Height] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.kilogram,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '5'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight unit after a finished length under Width is refused and '
        'the tail stays typed (Width 18 [Feet] 8 [Lbs]), and a unit pressed '
        'again under Width keeps the length instead of raising it to an area',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 5,
        expect: () => [
          tapeState(pressed('[Width] 1 8 ft 8')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width] 1 8 ft 8 in')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          tapeState(pressed('[Width]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.foot,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '5ft'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a bare number and a chip inside a bracket hold any unit: the flag '
        'is read off the chip being typed, not the key before the bracket',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 9,
        expect: () => [tapeState(pressed('5 lbs + [Width] 5 ft + ( 3 lbs'))],
        verify: (bloc) => expect(bloc.state.valueText, '3lbs'),
      );
    });

    group('S1a 2/2: the keys the bloc tells apart', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a trig key presses its function, after its number (38 [SIN]) or '
        'before it ([ATAN] 16)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('SIN'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('ATAN'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('6')),
        skip: 2,
        expect: () => [
          tapeState(pressed('3 8 [SIN]')),
          CalculatorState.initial(),
          tapeState(pressed('[ATAN]')),
          tapeState(pressed('[ATAN] 1')),
          tapeState(pressed('[ATAN] 1 6')),
          // C banked the sine tape, and its card follows the keys typed
          // while the store took it (U1)
          tapeState(pressed('[ATAN] 1 6')).copyWith(
            bankedTape: () => pressed('3 8 [SIN]'),
            bankedSessionId: () => 'session-1',
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.arctangent.key);
          expect(bloc.state.valueText, '16');
          expect(bloc.state.tape.beingTyped, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        "the keyboard's SIN id reaches the engine's sine: 38 [SIN] answers "
        'Sine 0.615661 on the tape',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('SIN')),
        skip: 2,
        expect: () => [tapeState(pressed('3 8 [SIN]'))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.sine.key);
          expect(bloc.state.valueText, '0.615661');
          expect(bloc.state.tape.beingTyped, isNull);
          expect(bloc.state.chipsList.last.label, TrigFunction.sine.key);
          expect(bloc.state.chipsList.last.value, '0.615661');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        "the keyboard's ATAN id reaches the engine's arctangent: [ATAN] 1 6 "
        'offers Arctangent 86.42°',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('ATAN'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('6')),
        skip: 2,
        expect: () => [tapeState(pressed('[ATAN] 1 6'))],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, TrigFunction.arctangent.key);
          expect(bloc.state.valueText, '16');
          expect(
            bloc.state.tape.trigAnswer,
            isA<Answer>().having(
              (answer) => const QuantityFormatter().format(answer.value),
              'text',
              '86.42°',
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key types a segment: 38 [DMS] 30 [DMS] 45',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorDigitPressed('5')),
        skip: 7,
        expect: () => [tapeState(pressed('3 8 [DMS] 3 0 [DMS] 4 5'))],
        verify: (bloc) => expect(bloc.state.valueText, '38°30\'45"'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Pitch, Slope and Sides take a plain number, so an operator leaves '
        'the bare number as complete',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorOperatorPressed(Operator.add)),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 +')),
          tapeState(pressed('[Pitch] 3 0 + [Sides]')),
          tapeState(pressed('[Pitch] 3 0 + [Sides] 6')),
          tapeState(pressed('[Pitch] 3 0 + [Sides] 6 +')),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['30°', '+6', '+'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a length unit under Slope is refused with the tape\'s own reason',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Slope'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Slope] 6')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.slopeTakesAGrade),
            refusedUnit: () => Unit.foot,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Slope takes a % grade, so a weight or board '
        'feet under it is refused and the 6 stays: Slope 6 [Lbs], a second '
        '[Lbs] and [Bd Ft] never read 6lbs or 6bf',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Slope'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorKeySelected('bf')),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Slope] 6'));
          expect(
            bloc.state.refusal,
            const TapeRefused(TapeRefusal.slopeTakesAGrade),
          );
          expect(bloc.state.valueText, '6%');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Sides takes a count, so every unit under '
        'it is refused and the 6 stays: Sides 6 [Feet], a second [Feet] and '
        '[Lbs] never read 6ft, 6ft² or 6lbs',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('lbs')),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Sides] 6'));
          expect(
            bloc.state.refusal,
            const TapeRefused(TapeRefusal.sidesTakesACount),
          );
          expect(bloc.state.valueText, '6');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Pitch holds a length only: a unit pressed again under it keeps the '
        'length instead of raising it to an area (Pitch 6 [Inch] [Inch] stays '
        'Pitch 6in), and a weight under it is refused with the number kept',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Pitch] 6 in')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.inch,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Pitch] 6 in ft')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          tapeState(pressed('[Pitch]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Pitch] 6')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Pitch] 6')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.tape.active!.entry.text, '6'),
      );

      for (final id in const ['SIN', 'COS', 'TAN', 'ASIN', 'ACOS', 'ATAN']) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a trig key after a Sides count is refused with the Sides message '
          'and the tape stays Sides 12: [Sides] 12 [$id]',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Sides'))
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(CalculatorKeySelected(id)),
          skip: 3,
          expect: () => [
            tapeState(pressed('[Sides] 1 2')).copyWith(
              refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
            ),
          ],
          verify: (bloc) {
            expect(bloc.state.labelKeyId, PlainNumberKeys.sides);
            expect(bloc.state.valueText, '12');
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ after the operator makes the Sides count the chip being typed '
        'again, so a trig key is still refused: [Sides] 6 + ⌫ [SIN]',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorKeySelected('SIN')),
        skip: 4,
        expect: () => [
          tapeState(pressed('[Sides] 6 + ⌫')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          ),
        ],
        verify: (bloc) => expect(bloc.state.valueText, '6'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key after a Sides count is refused with the same Sides '
        'message as a trig key: [Sides] 12 [DMS]',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Sides'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorKeySelected('DMS')),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Sides] 1 2')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.sidesIsNotAnAngle),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ steps back through 8, ft, 8 and 1, the + waits again and the new '
        'value lands: 2 ft + 18 ft 8 ⌫ ⌫ ⌫ ⌫ 5 ft = is 7ft 0in',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 10,
        expect: () => [
          tapeState(pressed('2 ft +')),
          tapeState(pressed('2 ft + 5')),
          tapeState(pressed('2 ft + 5 ft')),
          tapeState(pressed('2 ft + 5 ft =')),
        ],
        verify: (bloc) => expect(
          const QuantityFormatter().format(
            (bloc.state.tape.chips.last as ResultChip).value,
          ),
          '7ft 0in',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ empties a named chip and keeps it under its key: [Width] 18 ft 8 '
        '⌫ ⌫ ⌫ ⌫ leaves an empty Width, and 5 ft reads Width 5ft',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Width]')),
          tapeState(pressed('[Width] 5')),
          tapeState(pressed('[Width] 5 ft')),
        ],
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Width');
          expect(bloc.state.valueText, '5ft');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a weight under Width is refused, ⌫ takes the 5 back and 5 ft '
        'reads Width 5ft: [Width] 5 [Lbs] ⌫ 5 ft',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Width] 5')).copyWith(
            refusal: () => const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: () => Unit.pound,
            toastsRaised: 1,
          ),
          tapeState(pressed('[Width]')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5')).copyWith(toastsRaised: 1),
          tapeState(pressed('[Width] 5 ft')).copyWith(toastsRaised: 1),
        ],
      );
    });

    group('T1a (CA-1092): ✕ closes the calculator in every state', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'on an empty tape ✕ closes the calculator and the tape stays empty',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorCloseRequested()),
        expect: () => [const CalculatorState(closesCalculator: true)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'with a value being typed ✕ closes the calculator and the value '
        'stays, as ✕ never clears it: 2 2 ft + 1 8 ✕',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorCloseRequested()),
        skip: 6,
        expect: () => [
          tapeState(pressed('2 2 ft + 1 8')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after an answer ✕ closes the calculator and the answer stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorCloseRequested()),
        skip: 4,
        expect: () => [
          tapeState(pressed('2 × 3 =')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'inside an open bracket ✕ closes the calculator too, and the bracket '
        'stays open: 2 + ( 3 + ✕',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorCloseRequested()),
        skip: 5,
        expect: () => [
          tapeState(pressed('2 + ( 3 +')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after ÷ 0 = the divisor is reopened with nothing typed in it, and ✕ '
        'closes the calculator, as the prototype\'s does after its error',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorCloseRequested()),
        skip: 4,
        expect: () => [
          tapeState(pressed('5 ÷ 0 =')).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the fraction key with nothing typed is refused with nothing being '
        'typed and closes nothing',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorFractionPressed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingBeingTyped),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a waiting chip "…" does not hold ✕ back: ✕ closes the calculator '
        'and the chip stays under its key (Section 1.1)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorCloseRequested()),
        skip: 5,
        expect: () => [
          tapeState(
            pressed('2 2 ft + [Length]'),
          ).copyWith(closesCalculator: true),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the next key taken or refused clears the close, as it clears a '
        'notice or a refusal',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorCloseRequested())
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorCloseRequested())
          ..add(const CalculatorEqualsPressed()),
        expect: () => [
          const CalculatorState(closesCalculator: true),
          tapeState(pressed('5')),
          tapeState(pressed('5 +')),
          tapeState(pressed('5 +')).copyWith(closesCalculator: true),
          tapeState(pressed('5 +')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.operatorNeedsANumber),
            toastsRaised: 1,
          ),
        ],
      );
    });

    group('the keyboard around the tape', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'selecting a group changes only the group',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorGroupSelected(2)),
        expect: () => [const CalculatorState(currentGroupIndex: 2)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the System of units toggle sets the tape\'s own preferences, so a '
        'mixed sum follows it',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.metre))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed()),
        skip: 6,
        expect: () => [
          tapeState(
            pressed(
              '1 m + 1 ft =',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  system: MeasurementSystem.metric,
                ),
              ),
            ),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.metric);
          expect(bloc.state.valueText, '1.3m');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3 (review of 18 Nov): the toggle is refused once a result is on '
        'the tape, so 12ft + 1m = keeps reading 15ft 3-3/8in under Imperial '
        'and never claims Metric (Section 1.1: the toggle shows only while '
        'the tape is empty)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorUnitSelected(Unit.metre))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        skip: 6,
        expect: () => [tapeState(pressed('1 2 ft + 1 m ='))],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.valueText, '15ft 3-3/8in');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3: the toggle is refused while a value is being typed, and the '
        'value stays typed',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        expect: () => [tapeState(pressed('5'))],
        verify: (bloc) =>
            expect(bloc.state.currentUnitSystem, UnitSystem.imperial),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'R3: after C the tape is empty again, so the toggle works',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        skip: 2,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C and a reset keep the System of units and the group',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
          ..add(const CalculatorGroupSelected(3))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorResetRequested()),
        skip: 3,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
            currentGroupIndex: 3,
          ),
          tapeState(
            pressed(
              '4',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  system: MeasurementSystem.metric,
                ),
              ),
            ),
          ).copyWith(currentGroupIndex: 3),
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
              ),
            ),
            currentGroupIndex: 3,
          ),
        ],
      );
    });

    group('S1c 3/5: a tap on a chip of the tape (rule 4.8)', () {
      Tape lengthWidthArea() {
        final typed = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
        final area = const DeterministicRules()
            .answersFor(typed.namedValues)
            .firstWhere((answer) => answer.key == 'Area');
        return (typed.landAnswer('Area', area.value) as TapeChanged).tape;
      }

      test('the equals key reads Update while a chip is edited and the tape '
          'has a result, and the = sign while it has none, where the press '
          'still lands what the strip offers (B1; product decision of 13 '
          'November 2026)', () {
        final landed = lengthWidthArea();
        expect(CalculatorState(tape: landed).equalsKeyId, isNull);
        final edited = (landed.tapChip(1) as TapeChanged).tape;
        expect(
          CalculatorState(tape: edited).equalsKeyId,
          CalculatorState.updateKey,
        );
        final typed = pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in');
        expect(
          CalculatorState(tape: typed).equalsKeyId,
          DeterministicRules.areaKey,
        );
        final editedFirst = (typed.tapChip(0) as TapeChanged).tape;
        final state = CalculatorState(tape: editedFirst);
        expect(state.equalsKeyId, isNull);
        expect(state.equalsLands, isNotNull);
        expect(
          state.equalsLands!.key,
          DeterministicRules.areaKey,
          reason: '= still lands Area while the key shows the = sign',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a tapped chip reaches the tape as tapChip, and nothing else',
        build: () => bloc,
        seed: () => CalculatorState(tape: lengthWidthArea()),
        act: (bloc) => bloc.add(const CalculatorChipTapped(0)),
        expect: () => [
          tapeState((lengthWidthArea().tapChip(0) as TapeChanged).tape),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(bloc.state.labelKeyId, 'Length');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap the tape refuses is carried as the refusal',
        build: () => bloc,
        seed: () => CalculatorState(tape: lengthWidthArea()),
        act: (bloc) => bloc.add(const CalculatorChipTapped(2)),
        // the Area stays on the display, so the store's answer for it
        // follows the refusal (S2a 2/2)
        expect: () {
          final refused = CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.chipCannotBeEdited),
          );
          return [refused, refused.copyWith(stores: storesOf(refused))];
        },
      );

      test('while a chip is edited the results after it are drawn dashed, '
          'the edited chip active, and the results before it stay results', () {
        final tape = pressed('3 × 4 = × 2 =');
        expect(tape.chips, hasLength(5));
        final editing = (tape.tapChip(3) as TapeChanged).tape;

        final faces = [
          for (final chip in CalculatorState(tape: editing).chipsList)
            chip.type,
        ];
        expect(faces, [
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.editable,
          CoreCalculatorChipType.result,
          CoreCalculatorChipType.active,
          CoreCalculatorChipType.dashed,
        ]);

        final sealed = (editing.pressEquals() as TapeChanged).tape;
        expect([
          for (final chip in CalculatorState(tape: sealed).chipsList) chip.type,
        ], everyElement(isNot(CoreCalculatorChipType.dashed)));
      });

      test('the editing guard reads as a toast with the incomplete number, or '
          'with no number for an empty chip (Section 5, "Finish this value '
          'first")', () {
        final dangling = CalculatorState(
          tape: pressed('[Length] 1 8'),
          refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(dangling.toast, const CalculatorFinishValueToast(value: '18'));

        final emptied = pressed(
          '⌫ ⌫ ⌫ ⌫ ⌫',
          tape: (lengthWidthArea().tapChip(1) as TapeChanged).tape,
        );
        final empty = CalculatorState(
          tape: emptied,
          refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
        );
        expect(empty.toast, const CalculatorFinishValueToast(value: ''));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key inside an edit is refused with "Finish the edit '
        'first", also on a complete value, and the edit stays open; a second '
        'tap on the chip closes the edit and the key then banks the tape and '
        'opens a bracket on a new one (Section 5.5, "Edit cannot be '
        'abandoned"; CA-1514; row 319, case 2)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('2 + 3 × 4 = tap:1 tap:1'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('(')).copyWith(toastsRaised: 1),
          CalculatorState(
            tape: pressed('('),
            bankedTape: pressed('2 + 3 × 4 = tap:1 tap:1'),
            bankedSessionId: 'session-1',
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(bloc.state.tape.openBracket, isNotNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key twice inside the same edit raises "Finish the edit '
        'first" twice over, and the edit and the chips stay as they were '
        '(rule 4.12; CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorFinishTheEditToast());
          expect(bloc.state.tape.editing, isNotNull);
          expect(bloc.state.tape.openBracket, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2', '+3', '×4', '20'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after "Finish the edit first" edits the chip, closes the '
        'Alert, and the edit stays open (CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorControlActioned(ControlAction.delete)),
        expect: () => [
          tapeState(pressed('2 + 3 × 4 = tap:1')),
          tapeState(pressed('2 + 3 × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 × 4 = tap:1 ⌫')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(
            bloc.state.tape.editing,
            isA<({int index, ValueChip chip})>().having(
              (editing) => editing.index,
              'index',
              1,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key while the chip right after a closed bracket is '
        'being edited is refused with "Finish the edit first" too, and the '
        'closed bracket is not reopened (CA-1514)',
        build: () => bloc,
        seed: () => tapeState(pressed('( 2 + 3 ( × 4 =')),
        act: (bloc) => bloc
          ..add(const CalculatorChipTapped(1))
          ..add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('( 2 + 3 ( × 4 = tap:1')),
          tapeState(pressed('( 2 + 3 ( × 4 = tap:1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.noBracketInsideAnEdit),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorFinishTheEditToast());
          expect(bloc.state.tape.editing, isNotNull);
          expect(bloc.state.tape.editing!.index, 1);
          expect(bloc.state.tape.openBracket, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['2+3', '×4', '20'],
          );
        },
      );

      test('the bracket refusal inside an edit reads as the "Finish the edit '
          'first" toast (CA-1514)', () {
        final editing = pressed('2 + 3 × 4 = tap:1');
        expect(
          CalculatorState(
            tape: editing,
            refusal: editing.openNewBracket(),
          ).toast,
          const CalculatorFinishTheEditToast(),
        );
        expect(
          [
            for (final chip in CalculatorState(tape: editing).chipsList)
              chip.value,
          ],
          ['2', '+3', '×4', '20'],
        );
      });

      test('⌫ again on the emptied first chip of a chain reads "Type a new '
          'first value" (rule 4.8)', () {
        final chain = pressed('2 + 3 =');
        final reopened = (chain.tapChip(0) as TapeChanged).tape;
        final emptied = (reopened.backspace() as TapeChanged).tape;
        final refusal = emptied.backspace();
        expect(refusal, const TapeRefused(TapeRefusal.typeANewFirstValue));
        expect(
          CalculatorState(tape: emptied, refusal: refusal).toast,
          const CalculatorTypeNewFirstValueToast(),
        );
      });

      test('a refusal with no words yet reads as no toast, and so does the '
          'tape\'s refusal of a tap on a result, which the page never sends '
          'since a result chip takes no tap', () {
        expect(
          CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.chipCannotBeEdited),
          ).toast,
          isNull,
        );
        expect(
          CalculatorState(
            tape: lengthWidthArea(),
            refusal: const TapeRefused(TapeRefusal.typeANumberFirst),
          ).toast,
          isNull,
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a result an edit removes is named in the state for its message, and '
        'the next key clears it',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: (pressed('0 . 5 [ASIN]').tapChip(0) as TapeChanged).tape,
        ),
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorChipTapped(0))
          ..add(const CalculatorDigitPressed('3')),
        skip: 4,
        verify: (bloc) {
          expect(bloc.state.removedResults, isEmpty);
          expect(bloc.state.toast, isNull);
          expect(bloc.state.valueText, '23');
        },
        expect: () {
          final retyped =
              (pressed('0 . 5 [ASIN]').tapChip(0) as TapeChanged).tape;
          final edited = pressed('⌫ ⌫ ⌫ 2', tape: retyped);
          final sealed = edited.tapChip(0) as TapeChanged;
          expect(sealed.removed, ['Arcsine']);
          return [
            CalculatorState(
              tape: sealed.tape,
              notice: TapeNotice.resultRemoved,
              removedResults: const ['Arcsine'],
              toastsRaised: 1,
            ),
            tapeState(
              pressed('3', tape: sealed.tape),
            ).copyWith(toastsRaised: 1),
          ];
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the Alert\'s ✕ marks the message closed, and the next key taken or '
        'refused opens the way for the next one (Section 5: ✕ or the next '
        'key closes it)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorToastClosed())
          ..add(const CalculatorGroupSelected(2))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorToastClosed())
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 2,
        expect: () => [
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
            toastClosed: true,
          ),
          tapeState(
            pressed('[Length] 1'),
          ).copyWith(toastsRaised: 1, toastClosed: true, currentGroupIndex: 2),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
            currentGroupIndex: 2,
          ),
          tapeState(pressed('[Length] 1')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
            toastClosed: true,
            currentGroupIndex: 2,
          ),
          tapeState(
            pressed('[Length] 1 ft'),
          ).copyWith(toastsRaised: 2, currentGroupIndex: 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a key the tape refuses clears a removed result too, so the toast is '
        'not shown twice',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: pressed('[Length] 1 8'),
          removedResults: const ['Arcsine'],
        ),
        act: (bloc) => bloc.add(const CalculatorKeySelected('Width')),
        expect: () => [
          CalculatorState(
            tape: pressed('[Length] 1 8'),
            refusal: const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the same guard raised twice is counted twice, so the page shows its '
        'toast twice, and a key that says nothing leaves the count alone',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 3,
        expect: () => [
          tapeState(pressed('[Length] 1 8')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1 8')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 2,
          ),
          tapeState(pressed('[Length] 1 8 ft')).copyWith(toastsRaised: 2),
        ],
      );

      Tape widthReopened(String keys) => pressed(
        keys,
        tape: (lengthWidthArea().tapChip(1) as TapeChanged).tape,
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a unit the reopened compound cannot take is kept with the refusal, '
        'and the toast names it (S65: "Can\'t append yards here")',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('7 8')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.yard)),
        expect: () => [
          CalculatorState(
            tape: widthReopened('7 8'),
            refusal: const TapeEntryRefused(EntryRefusal.cannotAppendUnit),
            refusedUnit: Unit.yard,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorCannotAppendUnitToast(
            value: '18ft 8in 78',
            unit: Unit.yard,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight key under a dimension key names the key and the unit, the '
        'same message after a finished length (S69; B2, product decision of '
        '13 November 2026)',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5')),
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('kg')),
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.kilogram),
        ),
        expect: () => [
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5'),
            refusal: const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: Unit.pound,
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft'),
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft 8'),
            toastsRaised: 1,
          ),
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5 ft 8'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.kilogram,
            toastsRaised: 2,
          ),
        ],
      );

      for (final (unitKey, unit) in const [
        ('lbs', Unit.pound),
        ('bf', Unit.boardFoot),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a weight or board feet under Pitch is refused in the Pitch words, '
          'never the length words: Pitch 30 then $unitKey (B3; rule 4.10)',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Pitch'))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(CalculatorKeySelected(unitKey)),
          skip: 3,
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', '30°')
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having(
                  (s) => s.toast,
                  'toast',
                  CalculatorPitchUnitToast(unit: unit, value: '30'),
                ),
          ],
        );
      }

      for (final (name, digits) in const [
        ('1/4, where = is refused', ['1', '4']),
        ('6/12, where = gives 26.57°', ['6', '1', '2']),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a weight under a fraction typed under Pitch is refused with no '
          'words, since the Pitch body would name a = that is not true: '
          'Pitch $name (B4; rule 4.10)',
          build: () => bloc,
          act: (bloc) {
            bloc
              ..add(const CalculatorKeySelected('Pitch'))
              ..add(CalculatorDigitPressed(digits.first))
              ..add(const CalculatorFractionPressed());
            for (final digit in digits.skip(1)) {
              bloc.add(CalculatorDigitPressed(digit));
            }
            bloc.add(const CalculatorKeySelected('lbs'));
          },
          skip: digits.length + 2,
          expect: () => [
            isA<CalculatorState>()
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having((s) => s.toast, 'toast', isNull),
          ],
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a weight after a rise already typed under Pitch is refused with no '
        'words, since the doc has none for it and the length words would '
        'send the user to Feet (B3)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(const CalculatorDigitPressed('5'))
          ..add(const CalculatorKeySelected('lbs')),
        skip: 4,
        expect: () => [
          isA<CalculatorState>()
              .having(
                (s) => s.refusal,
                'refusal',
                const TapeEntryRefused(EntryRefusal.tailNeedsLength),
              )
              .having((s) => s.toast, 'toast', isNull),
        ],
      );

      test('the first refusal reads as "Width takes a length", the words the '
          'tail order gets', () {
        final state = CalculatorState(
          tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 5'),
          refusal: const TapeEntryRefused(EntryRefusal.needsLength),
          refusedUnit: Unit.pound,
        );
        expect(
          state.toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.pound),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Inch again on [Pitch] 6/12 [Inch] gives the row 456 Alert, '
        '"Pitch keeps 6in", never a silent refusal (Section 5, "at any time '
        'under Pitch"; rows 456 and 622; CA-1541)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 / 1 2 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          CalculatorState(
            tape: pressed('[Pitch] 6 / 1 2 in'),
            refusal: const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: Unit.inch,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Pitch',
            unit: Unit.inch,
            value: '6in',
          ),
        ),
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'the first Inch on [Pitch] 6/12 is accepted with no Alert: the chip '
        'stays 6in/12in (row 622)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 / 1 2')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.valueText, '6in/12in');
        },
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'Inch again on [Pitch] 6 [Inch] names the rise, "Pitch keeps 6in", '
        'never 6in/12in (row 456)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 6 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Pitch',
            unit: Unit.inch,
            value: '6in',
          ),
        ),
      );
      blocTest<CalculatorBloc, CalculatorState>(
        'a unit pressed again under a dimension key is kept with the refusal, '
        'and the toast says what it would make (S65: "would make this 4in²")',
        build: () => bloc,
        seed: () => CalculatorState(tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in')),
        act: (bloc) => bloc.add(const CalculatorUnitSelected(Unit.inch)),
        expect: () => [
          CalculatorState(
            tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in'),
            refusal: const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: Unit.inch,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorKeepsLengthToast(
            key: 'Width',
            unit: Unit.inch,
            value: '4in',
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a unit key on a result that would raise it is refused with no '
        'message: the "keeps" message speaks only under a dimension key '
        '(B1; Section 5.2)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorOperatorPressed(Operator.multiply))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 8,
        expect: () => [
          tapeState(pressed('1 2 ft × 1 0 ft =')).copyWith(
            refusal: () => const TapeUnitRefused(
              UnitKeyRefused(UnitKeyRefusal.keepsLength),
            ),
            refusedUnit: () => Unit.foot,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.toastsRaised, 0);
        },
      );

      test('a unit that is not a length under a dimension key raises one '
          'message in both key orders, named for the unit pressed: Width 8 '
          '[Bd Ft] and Width 18 [Feet] 8 [Bd Ft] alike (B2; product decision '
          'of 13 November 2026)', () {
        const toast = CalculatorNeedsLengthToast(
          key: 'Width',
          unit: Unit.boardFoot,
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 8'),
            refusal: const TapeEntryRefused(EntryRefusal.needsLength),
            refusedUnit: Unit.boardFoot,
          ).toast,
          toast,
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 1 8 ft 8'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.boardFoot,
          ).toast,
          toast,
        );
        expect(
          CalculatorState(
            tape: pressed('[Width] 1 8 ft 7 / 1 6'),
            refusal: const TapeEntryRefused(EntryRefusal.tailNeedsLength),
            refusedUnit: Unit.pound,
          ).toast,
          const CalculatorNeedsLengthToast(key: 'Width', unit: Unit.pound),
        );
      });

      test(
        'a refusal that is not a unit\'s, or a unit refusal the bloc did not '
        'name, has no unit toast',
        () {
          expect(
            CalculatorState(
              tape: widthReopened('⌫ ⌫ ⌫ ⌫ ⌫ 4 in'),
              refusal: const TapeUnitRefused(
                UnitKeyRefused(UnitKeyRefusal.keepsLength),
              ),
            ).toast,
            isNull,
          );
          expect(
            CalculatorState(
              tape: widthReopened('7 8'),
              refusal: const TapeEntryRefused(EntryRefusal.secondDecimalPoint),
              refusedUnit: Unit.yard,
            ).toast,
            isNull,
          );
        },
      );

      test('removed results read as their message, all of them named', () {
        expect(
          const CalculatorState(removedResults: ['Arcsine']).toast,
          const CalculatorResultRemovedToast(keys: ['Arcsine']),
        );
        expect(
          const CalculatorState(removedResults: ['Diagonal', 'Calc']).toast,
          const CalculatorResultRemovedToast(keys: ['Diagonal', 'Calc']),
        );
      });

      test(
        'while a bracket is reopened in the middle every other chip waits, '
        'and a result after it keeps its label but reads a dash (Section 7)',
        () {
          final open = pressed('2 + ( 3 × 4 ( × 5 = tap:1');
          final chips = CalculatorState(tape: open).chipsList;

          expect(
            [for (final chip in chips) chip.inert],
            [true, false, true, true],
          );
          expect(chips[1].type, CoreCalculatorChipType.bracketOpen);
          expect(chips[3].label, Tape.calcKey);
          expect(chips[3].value, '—');
          expect(chips[3].type, CoreCalculatorChipType.result);

          final closed = CalculatorState(
            tape: pressed('2 + ( 3 × 4 ( × 5 = tap:1 ('),
          );
          expect([
            for (final chip in closed.chipsList) chip.inert,
          ], everyElement(isFalse));
          expect(closed.chipsList[3].value, '70');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the "Editing this group" toast shows the first three times a bracket '
        'is reopened, and no more (Section 5.6)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('2 + ( 3 × 4 (')),
        act: (bloc) {
          for (var reopened = 1; reopened <= 4; reopened++) {
            bloc
              ..add(const CalculatorChipTapped(1))
              ..add(const CalculatorControlActioned(ControlAction.paren));
          }
        },
        verify: (bloc) => expect(bloc.state.groupEditsNoticed, 4),
        expect: () {
          final closed = pressed('2 + ( 3 × 4 (');
          final open = pressed('2 + ( 3 × 4 ( tap:1');
          // The first three reopenings raise the toast; the fourth does not.
          int raised(int reopened) =>
              reopened < CalculatorState.groupEditToastsShown
              ? reopened
              : CalculatorState.groupEditToastsShown;
          return [
            for (var reopened = 1; reopened <= 4; reopened++) ...[
              CalculatorState(
                tape: open,
                notice: TapeNotice.editingThisGroup,
                groupEditsNoticed: reopened,
                toastsRaised: raised(reopened),
              ),
              CalculatorState(
                tape: closed,
                groupEditsNoticed: reopened,
                toastsRaised: raised(reopened),
              ),
            ],
          ];
        },
      );

      test(
        'the toast reads only while the count is within the first three',
        () {
          final open = pressed('2 + ( 3 × 4 ( tap:1');
          expect(
            CalculatorState(
              tape: open,
              notice: TapeNotice.editingThisGroup,
              groupEditsNoticed: 3,
            ).toast,
            const CalculatorEditingGroupToast(),
          );
          expect(
            CalculatorState(
              tape: open,
              notice: TapeNotice.editingThisGroup,
              groupEditsNoticed: 4,
            ).toast,
            isNull,
          );
          expect(
            CalculatorState(tape: open, groupEditsNoticed: 1).toast,
            isNull,
            reason: 'the next key clears the notice and with it the toast',
          );
        },
      );

      test('a chip being typed at the end leaves no result dashed', () {
        final tape = pressed('3 × 4 = × 2');
        expect([
          for (final chip in CalculatorState(tape: tape).chipsList) chip.type,
        ], isNot(contains(CoreCalculatorChipType.dashed)));
      });
    });

    group('S1c bracket edit: the count of reopenings (Section 5.6)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'C starts a fresh tape, not a fresh screen: the reopenings already '
        'counted stay counted, so the toast does not come back',
        build: () => bloc,
        seed: () => CalculatorState(
          tape: pressed('2 + ( 3 × 4 ('),
          groupEditsNoticed: CalculatorState.groupEditToastsShown,
          toastsRaised: 3,
        ),
        act: (bloc) => bloc
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorOperatorPressed(Operator.add))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorControlActioned(ControlAction.paren))
          ..add(const CalculatorChipTapped(1)),
        skip: 6,
        verify: (bloc) => expect(bloc.state.toast, isNull),
        expect: () => [
          tapeState(
            pressed('2 + ( 3 ( tap:1'),
            notice: TapeNotice.editingThisGroup,
          ).copyWith(
            groupEditsNoticed: CalculatorState.groupEditToastsShown + 1,
            toastsRaised: 3,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ straight after ) reopens the bracket and counts as a reopening, '
        'with the toast raised, as a tap does',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('2 + ( 3 × 4 (')),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.delete)),
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorEditingGroupToast()),
        expect: () => [
          tapeState(
            pressed('2 + ( 3 × 4 ( ⌫'),
            notice: TapeNotice.editingThisGroup,
          ).copyWith(groupEditsNoticed: 1, toastsRaised: 1),
        ],
      );

      test('a result before the reopened bracket keeps its number; only the '
          'results after it read a dash', () {
        final tape = pressed('2 + ( 3 ( = + ( 4 ( tap:3');
        expect(tape.openBracketIndex, 3);

        final chips = CalculatorState(tape: tape).chipsList;
        expect(chips[2].value, '5');
        expect(chips[2].inert, isTrue);
        expect(chips[3].inert, isFalse);
      });
    });

    group('CA-1372 2/2: the red Alerts of an angle\'s parts (rule 4.10; '
        'decision tree rows 172 to 177, 370)', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'DMS' => const CalculatorKeySelected('DMS'),
            'SIN' => const CalculatorKeySelected('SIN'),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '38 [D:M:S] 7 then 5 is refused with "Minutes must be under 60", the '
        'chip stays 38°7′, and the Alert is raised once (rows 172, 177)',
        build: () => bloc,
        act: (bloc) => type(bloc, 'SIN 3 8 DMS 7 5'),
        skip: 5,
        expect: () => [
          tapeState(pressed('[SIN] 3 8 [DMS] 7')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, const CalculatorPartUnderSixtyToast());
          expect(bloc.state.valueText, '38°7\'00"');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the point that would close 89 minutes is refused with the same '
        'words, and 30.89 stays a decimal (row 370; S85)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Pitch] 3 0 . 8 9 .'),
        skip: 6,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 . 8 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.partOfSixtyOrMore),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorPartUnderSixtyToast()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a third digit in the minutes reads "Minutes have two digits", in the '
        'seconds "Seconds have two digits", and a point after the seconds '
        '"An angle has three parts" (rows 173, 174, 176)',
        build: () => bloc,
        act: (bloc) => type(bloc, 'SIN 3 8 DMS 5 9 0 DMS 1 2 3 .'),
        skip: 6,
        expect: () => [
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveTwoDigits),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS]'),
          ).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1'),
          ).copyWith(toastsRaised: 1),
          tapeState(
            pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2'),
          ).copyWith(toastsRaised: 1),
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.secondsHaveTwoDigits),
            toastsRaised: 2,
          ),
          tapeState(pressed('[SIN] 3 8 [DMS] 5 9 [DMS] 1 2')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.angleHasThreeParts),
            toastsRaised: 3,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorAngleThreePartsToast()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the point or the D:M:S key that would close three decimals as '
        'minutes reads "Minutes have two digits" / "Press ⌫ to remove a '
        'digit.", never naming the key just refused, and 30.059 stays a '
        'decimal ([Pitch] 30.059 then . and D:M:S; rule 4.12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Pitch] 3 0 . 0 5 9 . DMS'),
        skip: 7,
        expect: () => [
          tapeState(pressed('[Pitch] 3 0 . 0 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Pitch] 3 0 . 0 5 9')).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.minutesHaveAThirdDigit),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) =>
            expect(bloc.state.toast, const CalculatorMinutesThirdDigitToast()),
      );

      test('each Alert reads in the words of rule 4.10', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        final toasts = {
          const CalculatorPartUnderSixtyToast(): (
            EntryRefusal.partOfSixtyOrMore,
            'Minutes must be under 60',
            'Press ⌫ and type the minutes again.',
          ),
          const CalculatorMinutesTwoDigitsToast(): (
            EntryRefusal.minutesHaveTwoDigits,
            'Minutes have two digits',
            'Press . to type the seconds, or = to finish the angle.',
          ),
          const CalculatorMinutesThirdDigitToast(): (
            EntryRefusal.minutesHaveAThirdDigit,
            'Minutes have two digits',
            'Press ⌫ to remove a digit.',
          ),
          const CalculatorSecondsTwoDigitsToast(): (
            EntryRefusal.secondsHaveTwoDigits,
            'Seconds have two digits',
            'Press = or an operator to finish the angle.',
          ),
          const CalculatorAngleThreePartsToast(): (
            EntryRefusal.angleHasThreeParts,
            'An angle has three parts',
            'Press = or an operator to finish the angle.',
          ),
        };
        for (final MapEntry(key: toast, value: (reason, title, body))
            in toasts.entries) {
          expect(
            CalculatorState(
              tape: pressed('[SIN] 3 8 [DMS] 5 9'),
              refusal: TapeEntryRefused(reason),
            ).toast,
            toast,
          );
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
        }
      });
    });

    group('CA-1094: strip notes (Section 1.8)', () {
      test('a Sides count no regular polygon has takes the strip with "Sides '
          'needs a whole number, 3 or more.", and a whole count of 3 or more '
          'gives the strip back (decision tree row 339)', () {
        final notWhole = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 6 . 5'),
        );
        expect(notWhole.stripNote, const CalculatorSidesNotWholeNote());
        expect(notWhole.suggestions, isEmpty);
        expect(notWhole.conversions, isEmpty);
        expect(
          CalculatorState(
            tape: pressed('[Sides] 2 [Diameter] 1 2 ft'),
          ).stripNote,
          const CalculatorSidesNotWholeNote(),
          reason: 'a count of 2 finished by the next key',
        );
        final whole = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 6'),
        );
        expect(whole.stripNote, isNull);
        expect(whole.suggestions, isNotEmpty);
        expect(
          CalculatorLabelFormatter(
            AppLocalizationsEn(),
          ).noteText(const CalculatorSidesNotWholeNote()),
          'Sides needs a whole number, 3 or more.',
        );
      });

      test('the Sides note waits while the count is still being typed: after '
          '[Sides] 1 the answers stay and no note shows, 12 is a count, and a '
          '0 or a decimal part is noted at once (Section 1.8, "Shown only '
          'once the entry is finished")', () {
        final one = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 1'),
        );
        expect(one.stripNote, isNull);
        final twelve = CalculatorState(
          tape: pressed('[Diameter] 1 2 ft [Sides] 1 2'),
        );
        expect(twelve.stripNote, isNull);
        expect(twelve.suggestions, isNotEmpty);
        for (final keys in [
          '[Diameter] 1 2 ft [Sides] 0',
          '[Diameter] 1 2 ft [Sides] 1 . 5',
        ]) {
          expect(
            CalculatorState(tape: pressed(keys)).stripNote,
            const CalculatorSidesNotWholeNote(),
            reason: keys,
          );
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        '= while the pitch note shows raises a red Alert in the words of the '
        'note, and the tape does not change (decision tree row 375)',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('[Pitch] 9 5 [Run] 1 0 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        expect: () => [
          CalculatorState(
            tape: pressed('[Pitch] 9 5 [Run] 1 0 ft'),
            refusal: const TapeRefused(TapeRefusal.nothingToCompute),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorRangeWarningToast(
            CalculatorRangeWarning.pitchUnderRightAngle,
          ),
        ),
      );

      test('each warning = repeats reads as its note does, title then body, '
          'and = with no warning on the strip raises no Alert', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());
        const nothingToCompute = TapeRefused(TapeRefusal.nothingToCompute);
        final warnings = {
          '[Pitch] 9 5 [Run] 1 0 ft': (
            CalculatorRangeWarning.pitchUnderRightAngle,
            'A pitch must be under 90°',
            'Edit the Pitch chip.',
          ),
          '[Pitch] 0 [Rise] 1 0 ft': (
            CalculatorRangeWarning.flatPitchHasNoRun,
            'A flat pitch has no run',
            'Edit the Pitch chip.',
          ),
          '[Slope] 0 [Run] 1 0 ft': (
            CalculatorRangeWarning.slopeAboveZero,
            'Slope must be more than 0%',
            'Edit the Slope chip.',
          ),
        };
        for (final MapEntry(key: keys, value: (warning, title, body))
            in warnings.entries) {
          final state = CalculatorState(
            tape: pressed(keys),
            refusal: nothingToCompute,
          );
          final toast = CalculatorRangeWarningToast(warning);
          expect(state.toast, toast, reason: keys);
          expect(labels.toastTitle(toast), title);
          expect(labels.toastBody(toast), body);
          expect(
            labels.noteText(state.stripNote),
            '$title. $body',
            reason: 'the Alert repeats the note word for word',
          );
        }
        const belowZero = CalculatorRangeWarningToast(
          CalculatorRangeWarning.pitchAtLeastZero,
        );
        final recalledBelowZero = CalculatorState(
          tape: const Tape(
            chips: [
              ValueChip(
                key: 'Pitch',
                entry: EntryBuffer([Token(digits: '-5')]),
                exact: (
                  spelled: EntryBuffer([Token(digits: '-5')]),
                  value: Angle(-5),
                ),
                readsDegrees: true,
                isActive: false,
              ),
              ValueChip(
                key: 'Run',
                entry: EntryBuffer([Token(digits: '10', unit: Unit.foot)]),
                isActive: false,
              ),
            ],
          ),
          refusal: nothingToCompute,
        );
        expect(
          recalledBelowZero.stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: false),
        );
        expect(recalledBelowZero.toast, belowZero);
        expect(labels.toastTitle(belowZero), 'A pitch must be 0° or more');
        expect(labels.toastBody(belowZero), 'Edit the Pitch chip.');
        expect(
          CalculatorState(
            tape: pressed('[Diameter] 1 2 ft [Sides] 6 . 5'),
            refusal: nothingToCompute,
          ).toast,
          isNull,
        );
        expect(
          CalculatorState(
            tape: pressed('1 2 ft'),
            refusal: nothingToCompute,
          ).toast,
          isNull,
        );
      });
    });

    group('CA-1376 2/3: the % key, its chip and its red Alerts (Section 7, '
        '"Percent"; rule 4.12)', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());

      blocTest<CalculatorBloc, CalculatorState>(
        'the % key presses the percent on the tape',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('5 0 + 1 0')),
        act: (bloc) => bloc.add(const CalculatorPercentPressed()),
        expect: () => [CalculatorState(tape: pressed('5 0 + 1 0 %'))],
      );

      test('the chip reads "+10%", and a bracket "(5+5)%" (row 386)', () {
        expect(
          [
            for (final chip in CalculatorState(
              tape: pressed('1 0 0 0 + 5 0 0 + 1 0 %'),
            ).chipsList)
              chip.value,
          ],
          ['1000', '+500', '+10%'],
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ( %'),
          ).chipsList.last.value,
          '(5+5)%',
          reason: 'the bracket chip draws its operator as its factor',
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ( %'),
          ).chipsList.last.type,
          CoreCalculatorChipType.editable,
          reason: 'the closed-bracket chip has no place for a % after its )',
        );
        expect(
          CalculatorState(
            tape: pressed('2 0 0 + ( 5 + 5 ('),
          ).chipsList.last.type,
          CoreCalculatorChipType.bracketClosed,
        );
      });

      test('a reopened percent bracket reads like any open bracket, "5+5" in '
          'the open-bracket chip, and shows its % again once it closes', () {
        final reopened = CalculatorState(
          tape: pressed('2 0 0 + ( 5 + 5 ( % + 3 tap:1'),
        ).chipsList[1];
        expect(reopened.value, '5+5');
        expect(reopened.type, CoreCalculatorChipType.bracketOpen);

        final closedAgain = CalculatorState(
          tape: pressed('2 0 0 + ( 5 + 5 ( % + 3 tap:1 ('),
        ).chipsList[1];
        expect(closedAgain.value, '(5+5)%');
        expect(closedAgain.type, CoreCalculatorChipType.editable);
      });

      test('each refusal raises its red Alert in the words of rule 4.12', () {
        final cases = {
          '1 2 +': (
            TapeRefusal.percentNeedsANumber,
            const CalculatorPercentNeedsANumberToast(operator: '+'),
            'Type a number first',
            'Type the number after +, then press %.',
          ),
          '( 1 2': (
            TapeRefusal.percentNeedsAnOperator,
            const CalculatorPercentNeedsAnOperatorToast(insideABracket: true),
            '% needs an operator first',
            'Press ) and +, −, × or ÷, then the percent.',
          ),
          '1 2': (
            TapeRefusal.percentNeedsAnOperator,
            const CalculatorPercentNeedsAnOperatorToast(insideABracket: false),
            '% needs an operator first',
            'Press +, −, × or ÷, then the percent.',
          ),
          '2 0 0 × 1 0 %': (
            TapeRefusal.alreadyAPercent,
            const CalculatorAlreadyAPercentToast(),
            'Already a percent',
            'Press +, −, × or ÷ to go on, or ⌫ to remove the %.',
          ),
          '5 0 + 1 0 %': (
            TapeRefusal.percentTakesNoUnit,
            const CalculatorPercentTakesNoUnitToast(),
            'That number is a percent',
            'A percent has no unit. Press +, −, × or ÷ to go on.',
          ),
          '5 ft + 1 0 ft': (
            TapeRefusal.percentHasNoUnit,
            const CalculatorPercentHasNoUnitToast(),
            'A percent has no unit',
            'Press ⌫ to remove the unit, then press %.',
          ),
          '5 ÷ ( 2 − 2 (': (
            TapeRefusal.percentDividesByZero,
            const CalculatorPercentDividesByZeroToast(bracket: '(2−2)'),
            'Cannot divide by zero',
            'The bracket (2−2) is 0. Press ⌫ to change the bracket.',
          ),
        };
        for (final MapEntry(key: keys, value: (reason, toast, title, body))
            in cases.entries) {
          final state = CalculatorState(
            tape: pressed(keys),
            refusal: TapeRefused(reason),
          );
          expect(state.toast, toast, reason: keys);
          expect(labels.toastTitle(toast), title, reason: keys);
          expect(labels.toastBody(toast), body, reason: keys);
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        '5 ÷ ( 2 − 2 ) then % is refused and the Alert names the bracket',
        build: () => bloc,
        seed: () => CalculatorState(tape: pressed('5 ÷ ( 2 − 2 (')),
        act: (bloc) => bloc.add(const CalculatorPercentPressed()),
        expect: () => [
          CalculatorState(
            tape: pressed('5 ÷ ( 2 − 2 ('),
            refusal: const TapeRefused(TapeRefusal.percentDividesByZero),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorPercentDividesByZeroToast(bracket: '(2−2)'),
        ),
      );
    });

    group('CA-1376 3/3: the percent tip (Section 1.8, "A percent tip"; '
        'Section 7, "Percent")', () {
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());
      String? tipOf(String keys) =>
          switch (CalculatorState(tape: pressed(keys)).stripNote) {
            final CalculatorPercentTipNote tip => labels.noteText(tip),
            _ => null,
          };

      test('the tip says what the percent adds or takes off, of the total or '
          'of the bracket, in the total\'s unit (rows 386, 387, 389, 390, '
          '393)', () {
        expect(
          tipOf('1 0 0 0 + 5 0 0 + 1 0 %'),
          'Adds 10% of the total 1,500 = 150.',
        );
        expect(
          tipOf('1 0 0 0 − 1 0 %'),
          'Takes off 10% of the total 1,000 = 100.',
        );
        expect(tipOf('5 0 + 1 0 %'), 'Adds 10% of the total 50 = 5.');
        expect(
          tipOf('5 0 + 1 0 % + 1 0 %'),
          'Adds 10% of the total 55 = 5.5.',
          reason: 'each % follows its own +, so two tips show',
        );
        expect(
          tipOf('1 3 7 ft ft + 1 0 %'),
          'Adds 10% of the total 137ft² = 13.7ft².',
        );
        expect(tipOf('5 ft + 1 0 %'), 'Adds 10% of the total 5ft = 6in.');
        expect(
          tipOf('1 0 ft + 1 0 %'),
          'Adds 10% of the total 10ft = 1ft.',
          reason: 'only a length shorter than a foot is spelled in inches',
        );
        expect(
          tipOf('( 1 0 0 0 + 5 0 0 + 1 0 %'),
          'Adds 10% of the bracket 1,500 = 150.',
        );
        expect(
          tipOf('( 1 0 0 0 − 1 0 %'),
          'Takes off 10% of the bracket 1,000 = 100.',
        );
        expect(
          tipOf('2 0 0 + ( 5 + 5 ( %'),
          'Adds (5+5)% of the total 200 = 20.',
        );
      });

      test('no tip after × or ÷, where the percent is only the number ÷ 100 '
          '(row 388)', () {
        expect(tipOf('2 0 0 ÷ 1 0 %'), isNull);
        expect(tipOf('2 0 0 × 1 0 %'), isNull);
        expect(
          CalculatorState(tape: pressed('2 0 0 ÷ 1 0 %')).stripNote,
          isNull,
        );
      });

      test('the tip closes on the next key: =, +, ⌫ and C, and a refused '
          'digit; a warning wins over it (row 392)', () {
        expect(tipOf('5 0 + 1 0 % ='), isNull);
        expect(tipOf('5 0 + 1 0 % +'), isNull);
        expect(tipOf('5 0 + 1 0 % ⌫'), isNull);
        expect(
          CalculatorState(
            tape: pressed('5 0 + 1 0 %'),
            refusal: const TapeRefused(TapeRefusal.alreadyAPercent),
          ).stripNote,
          isNull,
          reason: 'a refused key is the next key too',
        );
        expect(
          CalculatorState(
            tape: pressed('[Pitch] 9 5 [Run] 1 0 ft + 1 0 %'),
          ).stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
      });

      test('a tip over 52 characters shows its short form (Section 1.8)', () {
        const tip = CalculatorPercentTipNote(
          addsToTheTotal: true,
          percent: '12.5%',
          total: '1,234,567,890',
          amount: '154,320,986.25',
          ofTheBracket: false,
        );
        expect(
          AppLocalizationsEn()
              .calculatorNotePercentAddsOfTheTotal(
                tip.percent,
                tip.total,
                tip.amount,
              )
              .length,
          greaterThan(CalculatorLabelFormatter.longestNote),
        );
        expect(labels.noteText(tip), 'Adds 12.5% of the total so far.');
        expect(
          labels.noteText(
            const CalculatorPercentTipNote(
              addsToTheTotal: false,
              percent: '12.5%',
              total: '123,456,789',
              amount: '15,432,098.63',
              ofTheBracket: true,
            ),
          ),
          'Takes off 12.5% of the total so far.',
        );
        expect(
          labels.noteText(
            const CalculatorPercentTipNote(
              addsToTheTotal: true,
              percent: '10%',
              total: '1,234,567,890',
              amount: '1',
              ofTheBracket: false,
            ),
          ),
          'Adds 10% of the total 1,234,567,890 = 1.',
          reason: 'a tip within the limit is shown whole',
        );
      });
    });

    group('U2 (CA-1098): the history stage reads the store back (Section '
        '1.6, rule 4.13)', () {
      CalculatorBloc watching() {
        history.watchesChanges = true;
        return Modular.get<CalculatorBloc>();
      }

      Future<CalculatorState> historyOf(
        CalculatorBloc bloc,
        bool Function(List<HistoryEntry> history) test,
      ) => bloc.stream.firstWhere((state) => test(state.history));

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the sessions history holds arrive newest first with their tapes '
        'restored, dated Today when banked on the day they are read '
        '(walkthrough 13.3)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('1 2 ft × 5 ft ='));
        },
        build: watching,
        skip: 1,
        expect: () => [
          CalculatorState(
            history: [
              HistoryEntry(
                session: history.sessions[0],
                tape: pressed('1 2 ft × 5 ft ='),
                isToday: true,
              ),
              HistoryEntry(
                session: history.sessions[1],
                tape: pressed('1 + 1 ='),
                isToday: true,
              ),
            ],
          ),
        ],
        verify: (bloc) {
          final entries = bloc.state.history;
          expect(
            [for (final entry in entries) entry.session.id],
            ['session-2', 'session-1'],
          );
          expect(entries.first.session.resultText, '60ft²');
          expect(entries.first.isToday, isTrue);
          expect(entries.first.session.lastCalculationAt, history.now);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape banked on another day is dated by day, not Today',
        build: () {
          clock.set(DateTime.utc(2026, 1, 2, 9));
          return watching();
        },
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          await historyOf(bloc, (history) => history.isNotEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.history.single.isToday, isFalse);
          expect(
            bloc.state.history.single.session.lastCalculationAt,
            history.now,
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape a key banks joins the history behind its card, and Undo takes '
        'it out of the history again (walkthrough 13.2)',
        build: watching,
        act: (bloc) async {
          final arrived = historyOf(bloc, (history) => history.isNotEmpty);
          final carded = bloc.stream.firstWhere(
            (state) => state.bankedTape != null,
          );
          type(bloc, '2 + 3 = 9');
          await arrived;
          await carded;
          expect(bloc.state.history.single.tape, pressed('2 + 3 ='));
          expect(bloc.state.history.single.session.resultText, '5');
          bloc.add(const CalculatorUndoPressed());
          // Read before blocTest closes the bloc: leaving the calculator banks
          // the open tape, so the tape Undo brought back joins history again.
          await historyOf(bloc, (history) => history.isEmpty);
        },
        verify: (bloc) => expect(bloc.state.tape, pressed('2 + 3 =')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C keeps the cards: the history stage shows the past sessions above '
        'the empty tape',
        setUp: () async {
          await history.bankSession(pressed('2 + 3 ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          type(bloc, '7 C');
        },
        verify: (bloc) {
          expect(bloc.state.tape, const Tape());
          expect(bloc.state.history, hasLength(1));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the history is read again under the preferences in force: Metric '
        'chosen on the empty tape restores every stored tape under Metric '
        '(rule 4.14)',
        setUp: () async {
          await history.bankSession(pressed('1 2 ft × 1 ft ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          expect(
            bloc.state.history.single.tape.preferences.system,
            MeasurementSystem.imperial,
          );
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await historyOf(
            bloc,
            (history) =>
                history.isNotEmpty &&
                history.single.tape.preferences.system ==
                    MeasurementSystem.metric,
          );
        },
        verify: (bloc) => expect(
          bloc.state.history.single.tape.preferences,
          bloc.state.tape.preferences,
        ),
      );

      test('a change of the preferences leaves one watch open, the one '
          'under the preferences in force, and closing the bloc closes it '
          '(rule 4.14)', () async {
        await history.bankSession(pressed('1 2 ft × 1 ft ='));
        final watched = watching();
        await historyOf(watched, (history) => history.isNotEmpty);
        expect(history.liveWatches, 1);

        watched.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
        await historyOf(
          watched,
          (history) =>
              history.isNotEmpty &&
              history.single.tape.preferences.system ==
                  MeasurementSystem.metric,
        );
        expect(history.liveWatches, 1);

        await watched.close();
        expect(history.liveWatches, 0);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'an error on the watch is not thrown, and the stage keeps the cards '
        'it showed',
        setUp: () async {
          await history.bankSession(pressed('2 + 3 ='));
          history.watchError = StateError('the store went away');
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          type(bloc, '4');
          await bloc.stream.firstWhere((state) => state.valueText == '4');
        },
        verify: (bloc) => expect(bloc.state.history, hasLength(1)),
      );

      test('two states that differ only in their history are not equal, so '
          'the stage redraws when a session comes or goes', () async {
        await history.bankSession(pressed('2 + 3 ='));
        final entry = HistoryEntry(
          session: history.sessions.single,
          tape: pressed('2 + 3 ='),
          isToday: true,
        );
        expect(
          CalculatorState(history: [entry]),
          isNot(equals(const CalculatorState())),
        );
      });

      for (final stage in const [
        DisplayAreaStage.expandedCurrent,
        DisplayAreaStage.expandedPrevious,
        DisplayAreaStage.fullScreen,
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'C at the ${stage.name} stage puts the display back to its closed '
          'stage, then banks the finished tape and clears it as it always '
          'does (row 607)',
          build: watching,
          act: (bloc) async {
            bloc.add(CalculatorHistoryStageChanged(stage));
            type(bloc, '2 + 3 = C');
            await bloc.stream.firstWhere((state) => state.bankedTape != null);
          },
          verify: (bloc) {
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
            expect(bloc.state.historyStageResets, 1);
            expect(bloc.state.tape, const Tape());
            expect(bloc.state.bankedTape, pressed('2 + 3 ='));
            expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          },
        );
      }

      for (final stage in const [
        DisplayAreaStage.expandedCurrent,
        DisplayAreaStage.expandedPrevious,
        DisplayAreaStage.fullScreen,
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Undo on the "Saved to history" card at the ${stage.name} stage '
          'puts the display back to its closed stage, then brings the tape '
          'back and takes it out of history (row 607)',
          build: watching,
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await bloc.stream.firstWhere(
              (state) => state.bankedTape != null && state.history.isNotEmpty,
            );
            bloc
              ..add(CalculatorHistoryStageChanged(stage))
              ..add(const CalculatorUndoPressed());
            await historyOf(bloc, (history) => history.isEmpty);
          },
          verify: (bloc) {
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
            expect(bloc.state.historyStageResets, 1);
            expect(bloc.state.tape, pressed('2 + 3 ='));
            expect(bloc.state.bankedTape, isNull);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a reset at the fullScreen stage puts the display back to its closed '
        'stage with the empty tape, as C does (row 607)',
        build: watching,
        act: (bloc) async {
          bloc.add(
            const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
          );
          type(bloc, '2');
          await bloc.stream.firstWhere((state) => !state.tape.isEmpty);
          bloc.add(const CalculatorResetRequested());
          await bloc.stream.firstWhere((state) => state.tape.isEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          expect(bloc.state.historyStageResets, 1);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'every close counts: C at a stage, a pull down again and C again '
        'leave two resets, so the display is drawn anew each time (row 607)',
        build: watching,
        act: (bloc) async {
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          );
          type(bloc, '2 C');
          await bloc.stream.firstWhere(
            (state) => state.historyStageResets == 1,
          );
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedPrevious,
            ),
          );
          type(bloc, '3 C');
          await bloc.stream.firstWhere(
            (state) => state.historyStageResets == 2,
          );
        },
        verify: (bloc) =>
            expect(bloc.state.historyStage, DisplayAreaStage.collapsed),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C on the closed display leaves the stage and its count as they '
        'were: there is nothing pulled down to close (row 607)',
        build: watching,
        act: (bloc) async {
          type(bloc, '2');
          await bloc.stream.firstWhere((state) => !state.tape.isEmpty);
          type(bloc, 'C');
          await bloc.stream.firstWhere((state) => state.tape.isEmpty);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
          expect(bloc.state.historyStageResets, 0);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a session banked while the earlier session peeks leaves the stage '
        'where it was: C, Undo and reset close it (row 607)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
        },
        build: watching,
        act: (bloc) async {
          await historyOf(bloc, (history) => history.isNotEmpty);
          bloc.add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedPrevious,
            ),
          );
          type(bloc, '2 + 3 = 9');
          await historyOf(bloc, (history) => history.length == 2);
        },
        verify: (bloc) {
          expect(bloc.state.historyStage, DisplayAreaStage.expandedPrevious);
          expect(bloc.state.historyStageResets, 0);
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap on the System of units switch leaves the "Saved to history" '
        'card up: only a keypad key closes it (row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc
            ..add(const CalculatorUnitSystemChanged(UnitSystem.metric))
            ..add(const CalculatorGroupSelected(1));
          await bloc.stream.firstWhere((state) => state.currentGroupIndex == 1);
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          type(bloc, '8');
          await bloc.stream.firstWhere((state) => state.valueText == '98');
        },
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip lands on the new tape and leaves the "Saved to '
        'history" card up, and the keypad key after it closes the card '
        '(rows 56 and 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          final raised = bloc.state.toastsRaised;
          bloc.add(CalculatorSuggestionAccepted(bloc.state.conversions.first));
          await bloc.stream.firstWhere((state) => state.valueText == '108in');
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          expect(bloc.state.bankedTape, pressed('1 2 ft × 5 ft ='));
          expect(bloc.state.toastsRaised, raised);
          type(bloc, '+');
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.bankedSessionId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip after the user closed the "Saved to history" card '
        'leaves it closed: the strip raises no card (row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = 9 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc
            ..add(const CalculatorToastClosed())
            ..add(CalculatorSuggestionAccepted(bloc.state.conversions.first));
          await bloc.stream.firstWhere((state) => state.valueText == '108in');
        },
        verify: (bloc) {
          expect(bloc.state.toastClosed, isTrue);
          expect(bloc.state.bankedTape, pressed('1 2 ft × 5 ft ='));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= that lands the answer the strip leads with is a keypad key: it '
        'closes the "Saved to history" card (row 56)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 + 1 = [Length] 2 0 ft [Width] 1 0 ft');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          expect(bloc.state.equalsLands, isNotNull);
          type(bloc, '=');
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.valueText, '200ft²');
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo after a units change brings the tape back in the newer unit '
        'setting (rule 4.14; row 609)',
        build: watching,
        act: (bloc) async {
          type(bloc, '1 2 ft × 5 ft = C');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (state) => state.currentUnitSystem == UnitSystem.metric,
          );
          expect(bloc.state.toast, isA<CalculatorSavedToHistoryToast>());
          bloc.add(const CalculatorUndoPressed());
          await bloc.stream.firstWhere((state) => state.bankedTape == null);
        },
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.metric);
          expect(
            bloc.state.tape,
            pressed('1 2 ft × 5 ft =').withPreferences(
              const CalculatorPreferences(system: MeasurementSystem.metric),
            ),
          );
        },
      );

      test('a closed display is the same state closed again, and a pulled '
          'down one closes with one more reset to draw it anew by', () {
        const closed = CalculatorState();
        expect(closed.withHistoryClosed(), same(closed));
        const peeking = CalculatorState(
          historyStage: DisplayAreaStage.expandedPrevious,
          historyStageResets: 2,
        );
        expect(
          peeking.withHistoryClosed(),
          const CalculatorState(historyStageResets: 3),
        );
        expect(
          const CalculatorState(historyStageResets: 1),
          isNot(equals(closed)),
        );
        expect(closed.copyWith(historyStageResets: 4).historyStageResets, 4);
        expect(peeking.copyWith().historyStageResets, 2);
      });
    });

    group('U2 2/2 (CA-1098): the history cards the display area draws '
        '(Section 1.6, "Session card")', () {
      CalculatorBloc watching() {
        history.watchesChanges = true;
        return Modular.get<CalculatorBloc>();
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the cards go oldest first, so the display area peeks at the newest '
        'and lists it beside the tape, and a card reads its session: the '
        'chips as the display draws a tape with nothing open, the result it '
        'was banked with, Today and when it was banked (walkthrough 13.3; '
        'row 322)',
        setUp: () async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('1 2 ft × 5 ft ='));
        },
        build: watching,
        verify: (bloc) {
          final cards = bloc.state.historyCards;
          expect(
            [for (final card in cards) card.id],
            ['session-1', 'session-2'],
          );
          expect(
            [
              for (final chip in cards.last.chips)
                '${chip.label} ${chip.value}',
            ],
            ['null 12ft', 'null ×5ft', 'Calc 60ft²'],
          );
          expect(
            [for (final chip in cards.last.chips) chip.type],
            [
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.editable,
              CoreCalculatorChipType.result,
            ],
          );
          expect(cards.last.resultText, '60ft²');
          expect(cards.last.isToday, isTrue);
          expect(cards.last.bankedAt, history.now);
        },
      );

      test('the cards are built once per history that lands: a state that '
          'keeps the history, copied or made anew as C makes it, keeps the '
          'very cards, and a new history builds new ones', () async {
        await history.bankSession(pressed('1 2 ft'));
        final entries = [
          HistoryEntry(
            session: history.sessions.single,
            tape: pressed('1 2 ft'),
            isToday: true,
          ),
        ];
        final landed = const CalculatorState().copyWith(history: entries);

        final typed = landed.copyWith(tape: pressed('5'));

        expect(identical(typed.historyCards, landed.historyCards), isTrue);
        expect(
          identical(
            CalculatorState(history: entries).historyCards,
            landed.historyCards,
          ),
          isTrue,
        );
        expect(typed.copyWith(history: const []).historyCards, isEmpty);
        expect(landed.historyCards.single.chips.single.value, '12ft');
      });

      test('a card of a tape banked on another day is not dated Today, and a '
          'tape banked without a result has no result text', () async {
        await history.bankSession(pressed('1 2 ft'));
        final card = CalculatorState(
          history: [
            HistoryEntry(
              session: history.sessions.single,
              tape: pressed('1 2 ft'),
              isToday: false,
            ),
          ],
        ).historyCards.single;

        expect(card.isToday, isFalse);
        expect(card.resultText, isNull);
        expect(card.chips.single.value, '12ft');
        expect(card.bankedAt, history.now);
      });

      test('two cards are the same card only when the session, its day, its '
          'chips and its result are the same', () {
        final chips = CalculatorState(tape: pressed('1 2 ft')).chipsList;
        final today = history.now;
        CalculatorHistoryCard card({
          required DateTime bankedAt,
          required List<CoreCalculatorChip> chips,
          String id = 'session-1',
          bool isToday = true,
          String? resultText = '12ft',
        }) => CalculatorHistoryCard(
          id: id,
          isToday: isToday,
          bankedAt: bankedAt,
          chips: chips,
          resultText: resultText,
        );
        final shown = card(bankedAt: today, chips: chips);

        expect(card(bankedAt: today, chips: chips), shown);
        expect(
          card(bankedAt: today, chips: chips, id: 'session-2'),
          isNot(shown),
        );
        expect(
          card(bankedAt: today, chips: chips, isToday: false),
          isNot(shown),
        );
        expect(
          card(bankedAt: today.add(const Duration(days: 1)), chips: chips),
          isNot(shown),
        );
        expect(card(bankedAt: today, chips: const []), isNot(shown));
        expect(
          card(bankedAt: today, chips: chips, resultText: null),
          isNot(shown),
        );
      });
    });

    group('S2b: the history stage and the keypad fold live in the bloc '
        '(Sections 1.4 and 1.6; CA-1091)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'the display pulled down and pushed back, and the keypad folded and '
        'unfolded, are states; the panel shows only with the keypad folded '
        'under a collapsed display',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          )
          ..add(const CalculatorHistoryStageChanged(DisplayAreaStage.collapsed))
          ..add(const CalculatorKeypadFoldChanged(false)),
        expect: () => [
          const CalculatorState(isKeypadFolded: true),
          const CalculatorState(
            isKeypadFolded: true,
            historyStage: DisplayAreaStage.expandedCurrent,
          ),
          const CalculatorState(isKeypadFolded: true),
          const CalculatorState(),
        ],
        verify: (bloc) => expect(bloc.state.showsDetailPanel, isFalse),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the display settling on the same stage twice, and the keypad folded '
        'twice over, are one state each: the next key is the next state',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          )
          ..add(
            const CalculatorHistoryStageChanged(
              DisplayAreaStage.expandedCurrent,
            ),
          )
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(const CalculatorKeypadFoldChanged(true))
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          const CalculatorState(historyStage: DisplayAreaStage.expandedCurrent),
          const CalculatorState(
            historyStage: DisplayAreaStage.expandedCurrent,
            isKeypadFolded: true,
          ),
          tapeState(pressed('9')).copyWith(
            historyStage: DisplayAreaStage.expandedCurrent,
            isKeypadFolded: true,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the keypad folded under a full-screen display shows no panel; the '
        'panel comes when the display is pushed back',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            const CalculatorHistoryStageChanged(DisplayAreaStage.fullScreen),
          )
          ..add(const CalculatorKeypadFoldChanged(true)),
        expect: () => [
          const CalculatorState(historyStage: DisplayAreaStage.fullScreen),
          const CalculatorState(
            historyStage: DisplayAreaStage.fullScreen,
            isKeypadFolded: true,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.showsDetailPanel, isFalse);
          expect(
            bloc.state
                .copyWith(historyStage: DisplayAreaStage.collapsed)
                .showsDetailPanel,
            isTrue,
          );
        },
      );

      test('the panel shows under no pulled-down display, full screen '
          'included, however the keypad stands', () {
        for (final stage in const [
          DisplayAreaStage.expandedCurrent,
          DisplayAreaStage.expandedPrevious,
          DisplayAreaStage.fullScreen,
        ]) {
          expect(
            CalculatorState(
              isKeypadFolded: true,
              historyStage: stage,
            ).showsDetailPanel,
            isFalse,
            reason: '$stage, folded',
          );
          expect(
            CalculatorState(historyStage: stage).showsDetailPanel,
            isFalse,
            reason: '$stage, unfolded',
          );
        }
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a reset keeps the fold and, as C does, puts the display back to '
        'its closed stage (row 607)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 =')).copyWith(
          isKeypadFolded: true,
          historyStage: DisplayAreaStage.expandedCurrent,
        ),
        act: (bloc) => bloc.add(const CalculatorResetRequested()),
        expect: () => [
          const CalculatorState(isKeypadFolded: true, historyStageResets: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.chips, isEmpty);
          expect(bloc.state.showsDetailPanel, isTrue);
        },
      );

      test('the panel shows under a collapsed display with the keypad '
          'folded, and not otherwise', () {
        expect(
          const CalculatorState(isKeypadFolded: true).showsDetailPanel,
          isTrue,
        );
        expect(const CalculatorState().showsDetailPanel, isFalse);
        expect(
          const CalculatorState(
            isKeypadFolded: true,
            historyStage: DisplayAreaStage.expandedPrevious,
          ).showsDetailPanel,
          isFalse,
        );
        expect(
          const CalculatorState(
            historyStage: DisplayAreaStage.collapsed,
          ).showsDetailPanel,
          isFalse,
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'C keeps the fold, as it keeps the group order, and puts the '
        'display back to its closed stage (row 607)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3 =')).copyWith(
          isKeypadFolded: true,
          historyStage: DisplayAreaStage.expandedCurrent,
        ),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.clearAll)),
        verify: (bloc) {
          expect(bloc.state.tape.chips, isEmpty);
          expect(bloc.state.isKeypadFolded, isTrue);
          expect(bloc.state.historyStage, DisplayAreaStage.collapsed);
        },
      );
    });

    group('S2b 2/2: the "Saved to history" card and the pending Undo '
        '(Section 1.7, term 2.19, rule 4.9; CA-1091)', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a banked tape shows the card with its result, and the next key '
        'closes the card and still does its job',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      test('the card names the key and the result the tape rendered, and '
          'says carried forward when an operator took it', () {
        expect(
          CalculatorState(bankedTape: pressed('2 + 3 =')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '5',
            carriedForward: false,
          ),
        );
        expect(
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedCarriedForward: true,
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '5',
            carriedForward: true,
          ),
        );
        expect(
          CalculatorState(bankedTape: pressed('[Length] 2 2 ft')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: null,
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo brings the banked tape back exactly and closes the card; Undo '
        'with no card does nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('[Length] 2 2 ft × 2 =')))
          ..add(const CalculatorUndoPressed())
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(
            bankedTape: pressed('[Length] 2 2 ft × 2 ='),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 2 2 ft × 2 =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.tape, pressed('[Length] 2 2 ft × 2 ='));
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'View closes the card and leaves the display on the stage it is on; '
        'a new bank replaces the card',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(
            CalculatorSessionBanked(pressed('4 × 5 ='), carriedForward: true),
          )
          ..add(const CalculatorHistoryViewPressed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          CalculatorState(
            bankedTape: pressed('4 × 5 ='),
            bankedCarriedForward: true,
            toastsRaised: 2,
          ),
          const CalculatorState(toastsRaised: 2),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.bankedCarriedForward, isFalse);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo and the next key each close a carried-forward card with its '
        '"carried forward" mark, so a later card never inherits it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), carriedForward: true),
          )
          ..add(const CalculatorDigitPressed('9'))
          ..add(
            CalculatorSessionBanked(pressed('4 × 5 ='), carriedForward: true),
          )
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedCarriedForward: true,
            toastsRaised: 1,
          ),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
          tapeState(pressed('9')).copyWith(
            bankedTape: () => pressed('4 × 5 ='),
            bankedCarriedForward: true,
            toastsRaised: 2,
          ),
          tapeState(pressed('4 × 5 =')).copyWith(toastsRaised: 2),
        ],
        verify: (bloc) => expect(bloc.state.bankedCarriedForward, isFalse),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'banking an empty tape shows the card with no result',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorSessionBanked(Tape())),
        expect: () => [
          const CalculatorState(bankedTape: Tape(), toastsRaised: 1),
        ],
        verify: (bloc) => expect(
          bloc.state.toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: null,
            carriedForward: false,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a tape that ended in an error banks with the card naming the keys '
        'and the error: 9999999 ft × 9999999 = (decision tree rows 35 and '
        '153)',
        build: () => bloc,
        act: (bloc) => bloc.add(
          CalculatorSessionBanked(
            pressed('9 9 9 9 9 9 9 ft × 9 9 9 9 9 9 9 ='),
          ),
        ),
        verify: (bloc) {
          expect(bloc.state.bankedTape!.chips.last, isA<ErrorChip>());
          expect(
            bloc.state.toast,
            const CalculatorSavedToHistoryToast(
              resultKey: null,
              resultText: '9999999ft × 9999999',
              error: CalculationError.outOfRange,
              carriedForward: false,
            ),
          );
        },
      );

      test('an error tape that went on from a result names that result and '
          'the steps after it, not the steps before it', () {
        expect(
          CalculatorState(
            bankedTape: pressed(
              '2 ft + 3 ft = × 2 = × 9 9 9 9 9 9 9 × 9 9 9 9 9 9 9 =',
            ),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '10ft 0in × 9999999 × 9999999',
            error: CalculationError.outOfRange,
            carriedForward: false,
          ),
        );
      });

      test('a tape that ended in a dimension error names its keys with '
          'their units', () {
        expect(
          CalculatorState(bankedTape: pressed('7 lbs ÷ 1 2 ft =')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '7lbs ÷ 12ft',
            error: CalculationError.dimensionError,
            carriedForward: false,
          ),
        );
      });

      test('an error tape names a bracket in its chain as the tape spells '
          'it, with its operator once', () {
        expect(
          CalculatorState(
            bankedTape: pressed('9 9 9 9 9 9 9 ft × ( 9 9 9 9 9 9 9 ( ='),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: null,
            resultText: '9999999ft × (9999999)',
            error: CalculationError.outOfRange,
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the bank goes after the key that banked: that key leaves the card '
        'showing and the next key closes it, while a bank sent before its key '
        'is closed by that same key',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + 3')),
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('9'))
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('8'))
          ..add(CalculatorSessionBanked(pressed('2 + 3 9 8')))
          ..add(const CalculatorDigitPressed('7')),
        skip: 1,
        expect: () => [
          tapeState(
            pressed('2 + 3 9'),
          ).copyWith(bankedTape: () => pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('2 + 3 9 8')).copyWith(toastsRaised: 1),
          tapeState(
            pressed('2 + 3 9 8'),
          ).copyWith(bankedTape: () => pressed('2 + 3 9 8'), toastsRaised: 2),
          tapeState(pressed('2 + 3 9 8 7')).copyWith(toastsRaised: 2),
        ],
      );

      test('the card names the last chip of the banked tape, the answer the '
          'tape ended on, not the Calc before it: 1 ÷ 2 = [ASIN] reads '
          'Arcsine 30°', () {
        expect(
          CalculatorState(bankedTape: pressed('1 ÷ 2 = [ASIN]')).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Arcsine',
            resultText: '30°',
            carriedForward: false,
          ),
        );
      });

      test('the card reads a length, an angle and a number above '
          '19,999,999.99 as the tape\'s own chip does', () {
        for (final (keys, key, text) in const [
          ('5 ft + 7 ft =', 'Calc', '12ft 0in'),
          ('1 ÷ 2 = [ASIN]', 'Arcsine', '30°'),
          ('1 9 9 9 9 9 9 9 + 1 =', 'Calc', '20,000,000'),
        ]) {
          final banked = pressed(keys);
          expect(
            CalculatorState(bankedTape: banked).toast,
            CalculatorSavedToHistoryToast(
              resultKey: key,
              resultText: text,
              carriedForward: false,
            ),
            reason: keys,
          );
          expect(
            CalculatorState(tape: banked).chipsList.last.value,
            text,
            reason: keys,
          );
        }
      });

      test('the card renders a result with its unit as the tape did', () {
        expect(
          CalculatorState(
            bankedTape: pressed('[Length] 1 2 ft × 5 ft ='),
          ).toast,
          const CalculatorSavedToHistoryToast(
            resultKey: 'Calc',
            resultText: '60ft²',
            carriedForward: false,
          ),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo after the next key closed the card does nothing: the typed key '
        'stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorDigitPressed('9'))
          ..add(const CalculatorUndoPressed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.tape, pressed('9'));
          expect(bloc.state.bankedTape, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'View twice is one state: the next key is the next state, typed into '
        'the display on the stage it was on',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorHistoryViewPressed())
          ..add(const CalculatorHistoryViewPressed())
          ..add(const CalculatorDigitPressed('9')),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C after a bank closes the card with the tape, and a reset does too',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(CalculatorSessionBanked(pressed('4 × 5 =')))
          ..add(const CalculatorResetRequested()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
          CalculatorState(bankedTape: pressed('4 × 5 ='), toastsRaised: 2),
          const CalculatorState(toastsRaised: 2),
        ],
        verify: (bloc) {
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the close the card sends after its Undo or View hides the card and '
        'leaves the banked tape as it is',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorToastClosed()),
        expect: () => [
          CalculatorState(bankedTape: pressed('2 + 3 ='), toastsRaised: 1),
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            toastsRaised: 1,
            toastClosed: true,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toastClosed, isTrue);
          expect(bloc.state.bankedTape, pressed('2 + 3 ='));
        },
      );

      test('a bank while an edit\'s removed result is still to be said shows '
          'the removed-result Alert, not the card', () {
        expect(
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            removedResults: const ['Arcsine'],
          ).toast,
          const CalculatorResultRemovedToast(keys: ['Arcsine']),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a bank arriving while the removed-result Alert shows keeps that '
        'Alert, holds the tape for Undo behind it, and raises no new message, '
        'so the Alert is not said again',
        build: () => bloc,
        seed: () => const CalculatorState(removedResults: ['Arcsine']),
        act: (bloc) => bloc.add(CalculatorSessionBanked(pressed('2 + 3 ='))),
        expect: () => [
          CalculatorState(
            removedResults: const ['Arcsine'],
            bankedTape: pressed('2 + 3 ='),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.bankedTape, pressed('2 + 3 ='));
          expect(
            bloc.state.toast,
            const CalculatorResultRemovedToast(keys: ['Arcsine']),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a refused key after a bank closes the card too, and its Alert shows',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
          ..add(const CalculatorUnitSelected(Unit.foot)),
        skip: 1,
        verify: (bloc) {
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.refusal, isNotNull);
          expect(bloc.state.toast, isNot(isA<CalculatorSavedToHistoryToast>()));
        },
      );
    });

    group('U1 1/2 (CA-1097): the card names the session history keeps its '
        'tape under, and Undo takes that session out again (walkthrough '
        '13.2)', () {
      List<String> sessionIds() => [
        for (final session in history.sessions) session.id,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo brings the tape back and takes the session the card names out '
        'of history; the other sessions stay',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('1 + 1 ='));
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-2',
              ),
            )
            ..add(const CalculatorUndoPressed());
        },
        expect: () => [
          CalculatorState(
            bankedTape: pressed('2 + 3 ='),
            bankedSessionId: 'session-2',
            toastsRaised: 1,
          ),
          tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(sessionIds(), contains('session-1'));
          expect(sessionIds(), isNot(contains('session-2')));
          expect(history.tapes.keys, isNot(contains('session-2')));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a card that names no session undoes the tape and takes nothing out '
        'of history',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(CalculatorSessionBanked(pressed('2 + 3 =')))
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        expect: () => [tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1)],
        verify: (bloc) => expect(sessionIds(), contains('session-1')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'View forgets the session with the card, so an Undo after it takes '
        'nothing out of history',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorHistoryViewPressed())
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        expect: () => [const CalculatorState(toastsRaised: 1)],
        verify: (bloc) => expect(sessionIds(), contains('session-1')),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo on a card that arrived behind a refusal takes the refusal away '
        'with the tape it was about, so no Alert is left with an empty body',
        build: () => bloc,
        seed: () => tapeState(pressed('2 in in')),
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), sessionId: 'session-1'),
          )
          ..add(const CalculatorUndoPressed()),
        verify: (bloc) {
          expect(bloc.state.tape, pressed('2 + 3 ='));
          expect(bloc.state.refusal, isNull);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the next key forgets the session with the card, and so does a key '
        'the tape refuses',
        build: () => bloc,
        act: (bloc) async {
          await history.bankSession(pressed('2 + 3 ='));
          bloc
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorDigitPressed('9'))
            ..add(
              CalculatorSessionBanked(
                pressed('2 + 3 ='),
                sessionId: 'session-1',
              ),
            )
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorUndoPressed());
        },
        skip: 1,
        verify: (bloc) {
          expect(bloc.state.refusal, isNotNull);
          expect(bloc.state.bankedTape, isNull);
          expect(bloc.state.bankedSessionId, isNull);
          expect(sessionIds(), contains('session-1'));
        },
        expect: () => [
          tapeState(pressed('9')).copyWith(toastsRaised: 1),
          tapeState(pressed('9')).copyWith(
            bankedTape: () => pressed('2 + 3 ='),
            bankedSessionId: () => 'session-1',
            toastsRaised: 2,
          ),
          isA<CalculatorState>()
              .having((state) => state.tape, 'tape', pressed('9'))
              .having((state) => state.refusal, 'refusal', isNotNull)
              .having((state) => state.bankedTape, 'card', isNull)
              .having((state) => state.bankedSessionId, 'session', isNull),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Undo still brings the tape back when the session is gone from '
        'history already',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(
            CalculatorSessionBanked(pressed('2 + 3 ='), sessionId: 'session-9'),
          )
          ..add(const CalculatorUndoPressed()),
        skip: 1,
        expect: () => [tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1)],
      );

      test('two cards that name different sessions are different states', () {
        expect(
          const CalculatorState(bankedSessionId: 'session-1'),
          isNot(const CalculatorState(bankedSessionId: 'session-2')),
        );
        expect(
          const CalculatorState(bankedSessionId: 'session-1'),
          const CalculatorState(bankedSessionId: 'session-1'),
        );
      });
    });

    group(
      'U1 2/2 (CA-1097): a finished tape banks itself (rule 4.9, term 2.19; '
      'decision tree rows 5, 32, 317 to 319)',
      () {
        void type(CalculatorBloc bloc, String keys) {
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'in' => const CalculatorUnitSelected(Unit.inch),
              'yd' => const CalculatorUnitSelected(Unit.yard),
              'lbs' => const CalculatorKeySelected('lbs'),
              '×' => const CalculatorOperatorPressed(Operator.multiply),
              '÷' => const CalculatorOperatorPressed(Operator.divide),
              '+' => const CalculatorOperatorPressed(Operator.add),
              '−' => const CalculatorOperatorPressed(Operator.subtract),
              '=' => const CalculatorEqualsPressed(),
              '(' => const CalculatorControlActioned(ControlAction.paren),
              '⌫' => const CalculatorControlActioned(ControlAction.delete),
              'C' => const CalculatorControlActioned(ControlAction.clearAll),
              'SIN' || 'COS' || 'ATAN' => CalculatorKeySelected(key),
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

        /// [fresh] with the card of [banked] over it, as the state reads once
        /// the store has taken the tape.
        CalculatorState carded(
          Tape fresh,
          Tape banked, {
          String sessionId = 'session-1',
          bool carried = false,
        }) => CalculatorState(
          tape: fresh,
          bankedTape: banked,
          bankedSessionId: sessionId,
          bankedCarriedForward: carried,
          toastsRaised: 1,
        );

        Future<void> cardShows(CalculatorBloc bloc) =>
            bloc.stream.firstWhere((state) => state.bankedTape != null);

        /// [keys] with the leading suggestion landed, as = lands it.
        Tape landedLeading(String keys) {
          final tape = pressed(keys);
          final leading = CalculatorState(tape: tape).suggestions.first;
          return switch (tape.landAnswer(leading.key!, leading.value)) {
            TapeChanged(:final tape) => tape,
            _ => tape,
          };
        }

        /// The clean tape the last key of [keys] opened its chip on.
        Tape opened(String keys) => Tape(chips: [pressed(keys).chips.last]);

        blocTest<CalculatorBloc, CalculatorState>(
          'a digit after a result starts a clean tape at once, the finished '
          'tape goes to history whole, and the card names its result once the '
          'store has taken it (rows 5 and 317; S62)',
          build: () => bloc,
          act: (bloc) => type(bloc, '1 2 ft × 5 ft = 9'),
          skip: 7,
          expect: () => [
            tapeState(pressed('9')),
            carded(pressed('9'), pressed('1 2 ft × 5 ft =')),
          ],
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorSavedToHistoryToast(
                resultKey: 'Calc',
                resultText: '60ft²',
                carriedForward: false,
              ),
            );
            expect(history.sessions.single.resultText, '60ft²');
            expect(history.tapes['session-1'], pressed('1 2 ft × 5 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Undo brings the banked tape back, drops the tape typed since and '
          'takes the session out of history; the tape it brought back is '
          'banked again when the calculator is left (row 317; walkthrough '
          '13.2)',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await cardShows(bloc);
            bloc.add(const CalculatorUndoPressed());
          },
          skip: 6,
          expect: () => [
            tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1),
          ],
          verify: (bloc) {
            expect(bloc.state.bankedSessionId, isNull);
            expect(bloc.state.toast, isNull);
            expect(
              [for (final session in history.sessions) session.id],
              ['session-2'],
            );
            expect(history.tapes['session-2'], pressed('2 + 3 ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'typing after Undo banks the tape again, so the fresh-digit path has '
          'no hole (S78), and the second card replaces the first',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await cardShows(bloc);
            bloc.add(const CalculatorUndoPressed());
            await bloc.stream.firstWhere((state) => state.bankedTape == null);
            type(bloc, '8');
          },
          skip: 7,
          expect: () => [
            tapeState(pressed('8')).copyWith(toastsRaised: 1),
            carded(
              pressed('8'),
              pressed('2 + 3 ='),
              sessionId: 'session-2',
            ).copyWith(toastsRaised: 2),
          ],
          verify: (bloc) => expect(history.sessions, hasLength(1)),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'an operator after a result banks the tape and carries the result '
          'forward as the Calc chip of the new one; the card says so and the '
          'equals key reads Ans (row 318; S17, S22)',
          build: () => bloc,
          act: (bloc) => type(bloc, '3 6 ft ÷ 1 2 ft = × 8 9'),
          skip: 9,
          expect: () => [
            tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 8')),
            tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 8 9')),
            carded(
              carriedForward('3 6 ft ÷ 1 2 ft =', '× 8 9'),
              pressed('3 6 ft ÷ 1 2 ft ='),
              carried: true,
            ),
          ],
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorSavedToHistoryToast(
                resultKey: 'Calc',
                resultText: '3',
                carriedForward: true,
              ),
            );
            expect(bloc.state.equalsKeyId, CalculatorState.ansKey);
            expect(bloc.state.suggestions.single.text, '267');
            expect(history.tapes['session-1'], pressed('3 6 ft ÷ 1 2 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a named answer is carried forward as a Calc chip too: Area 180ft² '
          'then × opens the new tape on Calc 180ft² (rule 4.9: "the result '
          'opens the new tape as a Calc chip")',
          build: () => bloc,
          seed: () => tapeState(landedLeading('[Length] 2 0 ft [Height] 9 ft')),
          act: (bloc) => type(bloc, '×'),
          verify: (bloc) {
            expect(
              [
                for (final chip in bloc.state.chipsList)
                  '${chip.label} ${chip.value}',
              ],
              ['Calc 180ft²', 'null ×'],
            );
            expect(
              history.tapes['session-1'],
              landedLeading('[Length] 2 0 ft [Height] 9 ft'),
            );
            expect(history.sessions.last.resultText, '180ft²');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a function key after a result banks the tape and opens its chip on '
          'a clean one when the tape holds no named value: 38 SIN then Pitch '
          '(walkthrough 23.1, "Saved to history · Sine"; row 262)',
          build: () => bloc,
          act: (bloc) => type(bloc, '3 8 SIN [Pitch]'),
          skip: 3,
          expect: () => [
            tapeState(opened('3 8 [SIN] [Pitch]')),
            carded(opened('3 8 [SIN] [Pitch]'), pressed('3 8 [SIN]')),
          ],
          verify: (bloc) =>
              expect(history.sessions.single.resultText, '0.615661'),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a dimension key after an answer banks the tape whatever it holds '
          'and opens its chip on a clean one: Rise 6in Run 12in = then Width '
          'sends the pitch tape to history (decision tree row 32)',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '[Rise] 6 in [Run] 1 2 in =');
            final answered = await bloc.stream.firstWhere(
              (state) => state.tape.endsWithResult,
            );
            final carded = bloc.stream.firstWhere(
              (state) => state.bankedTape != null,
            );
            type(bloc, '[Width]');
            final banked = await carded;
            expect(banked.bankedTape, answered.tape);
            expect(answered.tape.chips.last, isA<ResultChip>());
            expect(history.tapes.values.single, answered.tape);
          },
          verify: (bloc) {
            expect(bloc.state.tape, pressed('[Width]'));
            expect(history.sessions, hasLength(1));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'an accepted answer counts as a result too: Diagonal accepted, then '
          'Height banks the room and opens Height alone (row 32; the doc\'s '
          'walkthrough 15.1 goes on with the tape, and the tree wins)',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '[Length] 2 2 ft [Width] 1 8 ft 8 in');
            final offered = await bloc.stream.firstWhere(
              (state) => state.valueText == '18ft 8in',
            );
            final carded = bloc.stream.firstWhere(
              (state) => state.bankedTape != null,
            );
            bloc.add(CalculatorSuggestionAccepted(offered.suggestions[1]));
            type(bloc, '[Height] 9 ft');
            await carded;
          },
          verify: (bloc) {
            expect(bloc.state.tape, pressed('[Height] 9 ft'));
            expect(
              [
                for (final chip in bloc.state.bankedTape!.chips)
                  if (chip case ResultChip(:final key)) key,
              ],
              [DeterministicRules.diagonalKey],
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'after an error a dimension key starts a clean tape whatever the '
          'tape held: Length 22ft ÷ 2lbs = then Width banks the error tape '
          '(rule 4.12)',
          build: () => bloc,
          act: (bloc) => type(bloc, '[Length] 2 2 ft ÷ 2 lbs = [Width]'),
          skip: 8,
          expect: () => [
            tapeState(pressed('[Width]')).copyWith(toastsRaised: 1),
            carded(
              pressed('[Width]'),
              pressed('[Length] 2 2 ft ÷ 2 lbs ='),
            ).copyWith(toastsRaised: 2),
          ],
          verify: (bloc) =>
              expect(history.tapes['session-1']!.endsWithError, isTrue),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'the bracket key after a result banks the tape, and the new tape '
          'starts with the open bracket (row 319, case 2)',
          build: () => bloc,
          act: (bloc) => type(bloc, '5 + 5 = ('),
          skip: 4,
          expect: () => [
            tapeState(pressed('(')),
            carded(pressed('('), pressed('5 + 5 =')),
          ],
          verify: (bloc) => expect(bloc.state.tape.openBracket, isNotNull),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a trig key that can use the result works on it and starts no new '
          'tape: 12 + 0 = then ATAN (rule 4.9; row 1)',
          build: () => bloc,
          act: (bloc) => type(bloc, '1 2 + 0 = ATAN'),
          skip: 5,
          expect: () => [tapeState(pressed('1 2 + 0 = [ATAN]'))],
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a trig key that cannot use the answer opens its chip on a clean '
          'tape, and the tape before it is banked: 38 SIN then COS (S96)',
          build: () => bloc,
          act: (bloc) => type(bloc, '3 8 SIN COS'),
          skip: 3,
          expect: () => [
            tapeState(opened('3 8 [SIN] [COS]')),
            carded(opened('3 8 [SIN] [COS]'), pressed('3 8 [SIN]')),
          ],
          verify: (bloc) =>
              expect(bloc.state.labelKeyId, TrigFunction.cosine.key),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key that works on the answer starts no session: a unit key '
          'converts it, an accepted chip lands beside it, and = says the '
          'result is shown',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '1 2 ft × 5 ft = yd =');
            await bloc.stream.firstWhere((state) => state.refusal != null);
            bloc.add(
              CalculatorSuggestionAccepted(bloc.state.conversions.first),
            );
          },
          skip: 7,
          verify: (bloc) {
            expect(bloc.state.bankedTape, isNull);
            expect(bloc.state.tape.chips, hasLength(3));
            expect(
              history.tapes.values.single.chips,
              bloc.state.tape.chips,
              reason: 'banked once, whole, when the calculator is left',
            );
          },
        );

        for (final (key, keys) in const [
          ('Msnry', '1 2 ft × 5 ft ='),
          ('Footng', '1 2 ft + 5 ft ='),
          ('Fence', '1 2 ft + 5 ft ='),
          ('Qty@OC', '1 2 ft + 5 ft ='),
          ('Cost', '1 2 ft × 5 ft ='),
          ('Weight', '1 2 ft × 5 ft × 2 ft ='),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            'the Materials key $key asks about the tape it is pressed on, so '
            'after a result of the kind it takes ($keys) it goes on with that '
            'tape and banks nothing (term 2.7)',
            build: () => bloc,
            act: (bloc) => type(bloc, '$keys [$key]'),
            skip: keys.split(' ').length,
            expect: () => [tapeState(pressed('$keys [$key]'))],
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'the Materials key Drywal goes on with the tape too: it names the '
          'result\'s area and banks nothing (term 2.7; walkthrough 19.1)',
          build: () => bloc,
          act: (bloc) async {
            final named = bloc.stream.firstWhere(
              (state) => state.labelKeyId == Trade.drywall.coveredAreaKey,
            );
            type(bloc, '1 2 ft × 5 ft = [Drywal]');
            await named;
          },
          verify: (bloc) {
            expect(bloc.state.bankedTape, isNull);
            expect(
              history.tapes.values.single,
              pressed('1 2 ft × 5 ft = [Drywal]'),
              reason: 'banked once, whole, when the calculator is left',
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'after an error a function key or a digit starts a clean tape and '
          'the error tape goes to history, its card naming the keys that '
          'failed and the error, with no result (rule 4.12; S71)',
          build: () => bloc,
          act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = [Length]'),
          skip: 8,
          expect: () => [
            tapeState(pressed('[Length]')).copyWith(toastsRaised: 1),
            carded(
              pressed('[Length]'),
              pressed('7 8 lbs ÷ 1 2 ft ='),
            ).copyWith(toastsRaised: 2),
          ],
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorSavedToHistoryToast(
                resultKey: null,
                resultText: '78lbs ÷ 12ft',
                error: CalculationError.dimensionError,
                carriedForward: false,
              ),
            );
            expect(history.sessions.single.resultText, isNull);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'after ÷ 0 = the next digit goes into the reopened divisor: no new '
          'tape and nothing banked by the key (rows 80 and 453)',
          build: () => bloc,
          act: (bloc) => type(bloc, '5 ÷ 0 = 7'),
          skip: 4,
          expect: () => [tapeState(pressed('5 ÷ 0 = 7'))],
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key that leaves an edit and opens a chip after the result banks '
          'the tape as the edit left it, its result worked out again',
          build: () => bloc,
          act: (bloc) => type(bloc, '2 + 3 = tap:0 ⌫ 7 [Width]'),
          skip: 7,
          expect: () => [
            tapeState(pressed('[Width]')),
            carded(
              pressed('[Width]'),
              Tape(
                chips: pressed('2 + 3 = tap:0 ⌫ 7 [Width]').chips.sublist(0, 3),
              ),
            ),
          ],
          verify: (bloc) => expect(history.sessions.single.resultText, '10'),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'C on a tape that holds a result clears it, banks it and shows the '
          'card, and Undo brings it back (row 319, case 1)',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '5 + 5 = C');
            await cardShows(bloc);
            bloc.add(const CalculatorUndoPressed());
          },
          skip: 4,
          expect: () => [
            CalculatorState.initial(),
            carded(const Tape(), pressed('5 + 5 =')),
            tapeState(pressed('5 + 5 =')).copyWith(toastsRaised: 1),
          ],
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'C on a tape with no result banks nothing, and C on a chain that '
          'went on from a carried result banks that chain too, since the tape '
          'holds a result',
          build: () => bloc,
          act: (bloc) => type(bloc, '5 + C 5 + 5 = × 2 C'),
          verify: (bloc) {
            expect(bloc.state.tape.chips, isEmpty);
            expect(
              [for (final session in history.sessions) session.resultText],
              [null, '10'],
              reason:
                  '5 + 5 = when × carried it forward, then Calc 10 × 2 when C '
                  'cleared it; never the 5 +',
            );
            expect(
              history.tapes['session-2'],
              carriedForward('5 + 5 =', '× 2'),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a tape the store refuses shows no card: the key still does its job '
          'and nothing claims to be saved',
          build: () => bloc,
          setUp: () => history.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          ),
          act: (bloc) => type(bloc, '2 + 3 = 9 C'),
          skip: 4,
          expect: () => [tapeState(pressed('9')), CalculatorState.initial()],
          verify: (bloc) {
            expect(history.bankCallCount, 1);
            expect(history.sessions, isEmpty);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with nobody signed in a bank is refused and Undo has nothing to '
          'bring back',
          build: () => bloc,
          setUp: () => history.signedIn = false,
          act: (bloc) {
            type(bloc, '2 + 3 = 9');
            bloc.add(const CalculatorUndoPressed());
          },
          skip: 4,
          expect: () => [tapeState(pressed('9'))],
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'View after a bank closes the card and forgets the pending Undo',
          build: () => bloc,
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await cardShows(bloc);
            bloc
              ..add(const CalculatorHistoryViewPressed())
              ..add(const CalculatorUndoPressed());
          },
          skip: 6,
          expect: () => [tapeState(pressed('9')).copyWith(toastsRaised: 1)],
          verify: (bloc) => expect(history.sessions, hasLength(1)),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          '⌫ on a result takes the result off and reopens the value before '
          'it: one chip fewer is no new tape, and nothing is banked (row 117)',
          build: () => bloc,
          act: (bloc) => type(bloc, '2 + 3 = ⌫'),
          skip: 4,
          expect: () => [tapeState(pressed('2 + 3 = ⌫'))],
          verify: (bloc) => expect(bloc.state.tape.chips, hasLength(2)),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'the key does its job before the store answers, and the card shows '
          'when it has: keys typed meanwhile are kept, and Undo then brings '
          'the banked tape back over them',
          build: () => bloc,
          setUp: () => history.gate = Completer<void>(),
          act: (bloc) async {
            type(bloc, '2 + 3 = 9 4');
            await bloc.stream.firstWhere((state) => state.valueText == '94');
            history.gate!.complete();
            await cardShows(bloc);
            bloc.add(const CalculatorUndoPressed());
          },
          skip: 4,
          expect: () => [
            tapeState(pressed('9')),
            tapeState(pressed('9 4')),
            carded(pressed('9 4'), pressed('2 + 3 =')),
            tapeState(pressed('2 + 3 =')).copyWith(toastsRaised: 1),
          ],
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a bank still on its way when the calculator is left shows no card '
          'and raises nothing: the tape is in history all the same',
          build: () => bloc,
          setUp: () => history.gate = Completer<void>(),
          act: (bloc) async {
            type(bloc, '2 + 3 = 9');
            await bloc.stream.firstWhere((state) => state.valueText == '9');
            final left = bloc.close();
            history.gate!.complete();
            await left;
          },
          skip: 4,
          expect: () => [tapeState(pressed('9'))],
          verify: (bloc) =>
              expect(history.tapes.values.single, pressed('2 + 3 =')),
        );

        group('leaving the calculator (term 2.19; Section 5.1, "Closes the '
            'calculator"; rows 421 and 422)', () {
          blocTest<CalculatorBloc, CalculatorState>(
            'banks the open tape, finished or not: 5 + is kept with no result',
            build: () => bloc,
            act: (bloc) => type(bloc, '5 +'),
            verify: (bloc) {
              expect(history.tapes.values.single, pressed('5 +'));
              expect(history.sessions.single.resultText, isNull);
            },
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks a finished tape once, with its result',
            build: () => bloc,
            act: (bloc) => type(bloc, '5 + 5 ='),
            verify: (bloc) => expect(history.sessions.single.resultText, '10'),
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks nothing from an empty tape (row 422, case 2)',
            build: () => bloc,
            act: (bloc) => type(bloc, '5 + C'),
            verify: (bloc) => expect(history.sessions, isEmpty),
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks nothing from a lone number that never sealed (rule 4.13)',
            build: () => bloc,
            act: (bloc) => type(bloc, '[Length] 5'),
            verify: (bloc) => expect(history.sessions, isEmpty),
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks nothing from the bracket a key opened after a result: 5 + '
            '5 = then ( leaves the one session the key banked',
            build: () => bloc,
            act: (bloc) => type(bloc, '5 + 5 = ('),
            verify: (bloc) =>
                expect(history.tapes.values.single, pressed('5 + 5 =')),
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks once, however often the bloc is closed',
            build: () => bloc,
            act: (bloc) => type(bloc, '5 +'),
            verify: (bloc) async {
              await bloc.close();

              expect(history.tapes.values.single, pressed('5 +'));
            },
          );

          blocTest<CalculatorBloc, CalculatorState>(
            'banks nothing more after a key already banked the tape: 2 + 3 = '
            'then 9 leaves one session',
            build: () => bloc,
            act: (bloc) => type(bloc, '2 + 3 = 9'),
            verify: (bloc) => expect(history.sessions, hasLength(1)),
          );

          test('the state says whether there is work to bank', () {
            expect(const CalculatorState().holdsWorkToBank, isFalse);
            expect(tapeState(pressed('5')).holdsWorkToBank, isFalse);
            expect(tapeState(pressed('[Length]')).holdsWorkToBank, isFalse);
            expect(tapeState(pressed('5 +')).holdsWorkToBank, isTrue);
            expect(tapeState(pressed('5 + 5 =')).holdsWorkToBank, isTrue);
            expect(tapeState(pressed('5 ft [Width]')).holdsWorkToBank, isTrue);
            expect(
              tapeState(carriedForward('5 + 5 =', '')).holdsWorkToBank,
              isTrue,
              reason: 'one finished chip and nothing being typed',
            );
            expect(tapeState(pressed('(')).holdsWorkToBank, isFalse);
            expect(tapeState(pressed('( 5')).holdsWorkToBank, isFalse);
            expect(tapeState(pressed('( 5 +')).holdsWorkToBank, isTrue);
            expect(tapeState(pressed('5 + (')).holdsWorkToBank, isTrue);
          });
        });
      },
    );

    group('T1b: the order of the function-key groups (Section 1.5)', () {
      const reorderedUnitFirst = [
        CalculatorGroupId.unit,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.trigonometry,
      ];

      final trigonometryFirst = [
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.unit,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
      ];
      const trigonometryBeforeDefault = [
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.unit,
      ];
      const unitThenTrigonometry = [
        CalculatorGroupId.unit,
        CalculatorGroupId.trigonometry,
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
      ];
      const unitSecond = [
        CalculatorGroupId.basicGeometry,
        CalculatorGroupId.unit,
        CalculatorGroupId.shapes,
        CalculatorGroupId.materials,
        CalculatorGroupId.trigonometry,
      ];

      Matcher showing(List<String> order, int index) => isA<CalculatorState>()
          .having((state) => state.groupOrder, 'groupOrder', order)
          .having(
            (state) => state.currentGroupIndex,
            'currentGroupIndex',
            index,
          );

      Future<List<String>> storedOrder() => groupOrder.watchGroupOrder().first;

      Iterable<String> orderWrites() => groupOrderDatabase.executed.where(
        (sql) => sql.contains(DatabaseConstants.calculatorGroupOrderTable),
      );

      Future<void> writesLanded() =>
          groupOrderDatabase.writeTransaction((_) async {});

      Future<void> showsOrder(CalculatorBloc bloc, List<String> order) async {
        if (listEquals(bloc.state.groupOrder, order)) return;
        await bloc.stream.firstWhere(
          (state) => listEquals(state.groupOrder, order),
        );
      }

      Future<void> clearForUserChange() => groupOrderDatabase.execute(
        'DELETE FROM ${DatabaseConstants.calculatorGroupOrderTable}',
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag in View all is written to the phone, and a drag that changes '
        'nothing writes nothing (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 2, newIndex: 2))
            ..add(const CalculatorGroupsReordered(oldIndex: 9, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
        },
        verify: (bloc) async {
          expect(await storedOrder(), reorderedUnitFirst);
          expect(orderWrites(), hasLength(1));
          expect(bloc.state.groupOrder, reorderedUnitFirst);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a restart the keyboard shows the order the phone keeps and '
        'opens on its first group (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) => showsOrder(bloc, reorderedUnitFirst),
        skip: 1,
        expect: () => [showing(reorderedUnitFirst, 0)],
        verify: (bloc) => expect(
          bloc.state.groupOrder[bloc.state.currentGroupIndex],
          CalculatorGroupId.unit,
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the first order the phone keeps arriving after a group was picked '
        'keeps that group on the keyboard at its place in it (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupSelected(2));
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [
          showing(CalculatorGroupId.defaultOrder, 2),
          showing(reorderedUnitFirst, 3),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order the store sends after its first one keeps the group on the '
        'keyboard, the first group too (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [showing(reorderedUnitFirst, 1)],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order arriving from the store while a group is on the keyboard '
        'keeps that group on the keyboard at its new place, and the same '
        'order arriving again changes nothing (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorGroupSelected(2));
          final arrived = bloc.stream.firstWhere(
            (s) => listEquals(s.groupOrder, reorderedUnitFirst),
          );
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await arrived;
          bloc.add(const CalculatorGroupOrderArrived(reorderedUnitFirst));
        },
        expect: () => [
          const CalculatorState(currentGroupIndex: 2),
          const CalculatorState(
            currentGroupIndex: 3,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order arriving without the group on the keyboard puts the first '
        'group of the new order on the keyboard (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupSelected(2))
          ..add(
            const CalculatorGroupOrderArrived([
              CalculatorGroupId.unit,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.trigonometry,
              'More',
            ]),
          ),
        expect: () => [
          const CalculatorState(currentGroupIndex: 2),
          const CalculatorState(
            currentGroupIndex: 0,
            groupOrder: [
              CalculatorGroupId.unit,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.trigonometry,
              'More',
            ],
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a save the phone refuses keeps the dragged order on the keyboard '
        'and raises no error (L3, CA-1307)',
        build: () {
          groupOrderDatabase.writeError = StateError('disk full');
          return bloc;
        },
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
        },
        expect: () => [showing(reorderedUnitFirst, 1)],
        errors: () => const <Object>[],
        verify: (bloc) async {
          expect(orderWrites(), hasLength(1));
          expect(await storedOrder(), CalculatorGroupId.defaultOrder);
          expect(bloc.state.groupOrder, reorderedUnitFirst);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a watch the store cannot read is no bloc error: the keyboard keeps '
        'the order it shows, and the next order stored still arrives',
        setUp: () => groupOrderDatabase.readError = StateError('disk I/O'),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          groupOrderDatabase.readError = null;
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        skip: 1,
        expect: () => [showing(reorderedUnitFirst, 0)],
        errors: () => isEmpty,
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two drags in a row show the first order, then the second, and '
        'never the first again: the store\'s echo of the first save, '
        'arriving after the second drag, is passed over',
        build: () => bloc,
        act: (bloc) async {
          final echoed = groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryFirst),
          );
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await echoed;
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
        ],
        verify: (_) async => expect(await storedOrder(), trigonometryFirst),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag made before the order the phone keeps arrives is the order '
        'shown: that order, arriving late, is passed over (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
          await groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryBeforeDefault),
          );
        },
        expect: () => [showing(trigonometryBeforeDefault, 1)],
        verify: (bloc) =>
            expect(bloc.state.groupOrder, trigonometryBeforeDefault),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the phone refuses before its first order arrives stops the '
        'wait: that order, arriving next, is shown (L3, CA-1307)',
        setUp: () => groupOrderDatabase.readError = StateError('disk I/O'),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await bloc.stream.first;
          await writesLanded();
          groupOrderDatabase.readError = null;
          await groupOrder.saveGroupOrder(reorderedUnitFirst);
          await showsOrder(bloc, reorderedUnitFirst);
        },
        expect: () => [
          showing(trigonometryBeforeDefault, 1),
          showing(reorderedUnitFirst, 1),
        ],
        verify: (_) async => expect(orderWrites(), hasLength(1)),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an order the store sends from outside the drags is shown even while '
        'a drag is being saved, once the echoes of earlier drags have '
        'arrived (L3, CA-1307)',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
            ..add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0));
          await writesLanded();
          await groupOrder.watchGroupOrder().firstWhere(
            (order) => listEquals(order, trigonometryFirst),
          );
          unawaited(groupOrder.saveGroupOrder(reorderedUnitFirst));
          final next = bloc.stream.take(3).toList();
          bloc.add(const CalculatorGroupsReordered(oldIndex: 1, newIndex: 0));
          await next;
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
          showing(unitThenTrigonometry, 2),
          showing(reorderedUnitFirst, 1),
          showing(unitThenTrigonometry, 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the store refuses to save keeps its order on the keyboard, '
        'and the next order stored still arrives',
        build: () => bloc,
        act: (bloc) async {
          groupOrderDatabase.writeError = StateError('disk full');
          bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0));
          await bloc.stream.first;
          // Writes take turns: this one runs once the drag's save has
          // been refused, and lets the next save through.
          unawaited(
            groupOrderDatabase.writeTransaction(
              (_) async => groupOrderDatabase.writeError = null,
            ),
          );
          await groupOrder.saveGroupOrder(trigonometryFirst);
          await showsOrder(bloc, trigonometryFirst);
        },
        expect: () => [
          showing(reorderedUnitFirst, 1),
          showing(trigonometryFirst, 2),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a different user signing in clears the order the phone keeps, and '
        'the open keyboard shows the default order again with its group '
        'kept (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          await showsOrder(bloc, reorderedUnitFirst);
          await clearForUserChange();
          await showsOrder(bloc, CalculatorGroupId.defaultOrder);
        },
        skip: 1,
        expect: () => [
          showing(reorderedUnitFirst, 0),
          showing(CalculatorGroupId.defaultOrder, 3),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag the phone refuses, then a drag back to the order it keeps, '
        'leaves the keyboard following the store: the order cleared for a '
        'different user brings the default back (L3, CA-1307)',
        setUp: () => groupOrder.saveGroupOrder(reorderedUnitFirst),
        build: () => Modular.get<CalculatorBloc>(),
        act: (bloc) async {
          await showsOrder(bloc, reorderedUnitFirst);
          groupOrderDatabase.writeError = StateError('disk full');
          bloc.add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: 1));
          await showsOrder(bloc, unitSecond);
          unawaited(
            groupOrderDatabase.writeTransaction(
              (_) async => groupOrderDatabase.writeError = null,
            ),
          );
          bloc.add(const CalculatorGroupsReordered(oldIndex: 1, newIndex: 0));
          await showsOrder(bloc, reorderedUnitFirst);
          await writesLanded();
          await clearForUserChange();
          await showsOrder(bloc, CalculatorGroupId.defaultOrder);
        },
        skip: 1,
        expect: () => [
          showing(reorderedUnitFirst, 0),
          showing(unitSecond, 1),
          showing(reorderedUnitFirst, 0),
          showing(CalculatorGroupId.defaultOrder, 3),
        ],
      );

      test('an order arriving from the phone after the bloc is closed does '
          'not throw and changes nothing (L3, CA-1307)', () async {
        await bloc.close();
        await expectLater(
          groupOrder.saveGroupOrder(reorderedUnitFirst),
          completes,
        );
        expect(bloc.isClosed, isTrue);
        expect(bloc.state.groupOrder, CalculatorGroupId.defaultOrder);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a group dragged to the front in View all leads the order, and the '
        'group on the keyboard follows to its new index',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupSelected(3))
          ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0)),
        skip: 1,
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 0,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a group dragged in front of the one on the keyboard moves that one '
        'back by a place',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 4, newIndex: 0)),
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: [
              CalculatorGroupId.trigonometry,
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.materials,
              CalculatorGroupId.unit,
            ],
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag that leaves the shown group where it is still changes the '
        'order',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 4)),
        expect: () => [
          const CalculatorState(
            groupOrder: [
              CalculatorGroupId.basicGeometry,
              CalculatorGroupId.shapes,
              CalculatorGroupId.materials,
              CalculatorGroupId.trigonometry,
              CalculatorGroupId.unit,
            ],
          ),
        ],
      );

      test('two states that differ only in the order of the groups are not '
          'equal, so the keyboard redraws after a drag', () {
        expect(
          const CalculatorState(groupOrder: reorderedUnitFirst),
          isNot(equals(const CalculatorState())),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag that ends where it started changes nothing',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const CalculatorGroupsReordered(oldIndex: 2, newIndex: 2)),
        expect: () => const <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a drag from or to a place outside the five groups changes nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: 5))
          ..add(const CalculatorGroupsReordered(oldIndex: 5, newIndex: 0))
          ..add(const CalculatorGroupsReordered(oldIndex: -1, newIndex: 0))
          ..add(const CalculatorGroupsReordered(oldIndex: 0, newIndex: -1)),
        expect: () => const <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C and a reset keep the order of the groups',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorGroupsReordered(oldIndex: 3, newIndex: 0))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorControlActioned(ControlAction.clearAll))
          ..add(const CalculatorDigitPressed('4'))
          ..add(const CalculatorResetRequested()),
        skip: 2,
        expect: () => [
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: reorderedUnitFirst,
          ),
          tapeState(
            pressed('4'),
          ).copyWith(currentGroupIndex: 1, groupOrder: reorderedUnitFirst),
          const CalculatorState(
            currentGroupIndex: 1,
            groupOrder: reorderedUnitFirst,
          ),
        ],
      );
    });

    group('S1b 2/4: the strip and the equals key', () {
      List<String> row1(CalculatorState state) => [
        for (final suggestion in state.suggestions)
          '${suggestion.key}: ${suggestion.text}',
      ];

      List<String> row2(CalculatorState state) => [
        for (final suggestion in state.conversions) suggestion.text,
      ];

      CalculatorSuggestion leadingOf(String keys) =>
          CalculatorState(tape: pressed(keys)).suggestions.first;

      CalculatorSuggestion conversionOf(String keys, {int index = 0}) =>
          CalculatorState(tape: pressed(keys)).conversions[index];

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            'yd' => const CalculatorUnitSelected(Unit.yard),
            'lbs' => const CalculatorKeySelected('lbs'),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '÷' => const CalculatorOperatorPressed(Operator.divide),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            '(' => const CalculatorControlActioned(ControlAction.paren),
            '/' => const CalculatorFractionPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'two named sides earn the rectangle answers on row 1, the value on '
        'screen its conversions on row 2, and the equals key reads Area (S01)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 2 ft [Width] 1 8 ft 8 in'),
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in')),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), [
            'Area: 410.67ft²',
            'Diagonal: 28.85ft',
            'Perimeter: 81.33ft',
          ]);
          expect(row2(bloc.state), ['224in', '5.69m']);
          expect([
            for (final s in bloc.state.suggestions) s.kind,
          ], everyElement(CalculatorSuggestionKind.answer));
          expect([
            for (final s in bloc.state.conversions) s.kind,
          ], everyElement(CalculatorSuggestionKind.conversion));
          expect(bloc.state.equalsKeyId, DeterministicRules.areaKey);
        },
      );

      test('Rise and Run earn the three pitch spellings first, and a landed '
          'spelling leaves the row (S08)', () {
        final offered = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft'),
        );
        expect(row1(offered), [
          'Pitch-rise per 12in run: 6in/12in',
          'Pitch-degrees: 26.57°',
          'Pitch-grade: 50%',
          'Diagonal: 13.42ft',
          'Arc angle: 180°',
          'Arc radius: 6ft',
          'Arc length: 18.85ft',
        ]);
        expect(offered.equalsKeyId, DeterministicRules.pitchRiseKey);
        final landed = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'),
        );
        expect(row1(landed), [
          'Pitch-degrees: 26.57°',
          'Pitch-grade: 50%',
          'Diagonal: 13.42ft',
          'Arc angle: 180°',
          'Arc radius: 6ft',
          'Arc length: 18.85ft',
        ]);
        expect(row2(landed), isEmpty);
      });

      test('row 2 offers no D:M:S under a pitch answer, which is not a pitch '
          'reading, while another angle answer still offers it', () {
        final degrees = CalculatorState(
          tape: pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch] [Pitch]'),
        );
        expect(degrees.valueText, '26.57°');
        expect(row2(degrees), isEmpty);
        expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
          '27°33\'10"',
        ]);
      });

      test('row 2 offers no lengths for a number typed under Pitch in inches, '
          'which is a rise per 12in, while a length under another key still '
          'converts', () {
        for (final keys in ['[Pitch] 8 in', '[Pitch] 0 in']) {
          expect(row2(CalculatorState(tape: pressed(keys))), isEmpty);
        }
        expect(row2(CalculatorState(tape: pressed('[Rise] 8 in'))), isNotEmpty);
      });

      test('a suggestion equals another with the same key, value, kind and '
          'text, so the same strip twice is one state, and differs when any '
          'of them differs', () {
        const sides = '[Length] 2 0 ft [Width] 1 0 ft';
        final area = CalculatorState(tape: pressed(sides)).suggestions.first;
        final again = CalculatorState(tape: pressed(sides)).suggestions.first;
        expect(identical(area, again), isFalse);
        expect(area, again);
        expect(
          area,
          isNot(
            CalculatorSuggestion(
              key: area.key,
              value: area.value,
              kind: CalculatorSuggestionKind.conversion,
              text: area.text,
            ),
          ),
        );
        expect(
          area,
          isNot(
            CalculatorSuggestion(
              key: Tape.calcKey,
              value: area.value,
              kind: area.kind,
              text: area.text,
            ),
          ),
        );
      });

      test('a division by zero silences the strip while it is typed, after '
          'the = that lands its error chip, and until the divisor is retyped '
          '(doc line 771)', () {
        const sides = '[Length] 2 2 ft [Width] 1 8 ft 8 in';
        final typed = CalculatorState(tape: pressed('$sides ÷ 0'));
        expect(row1(typed), isEmpty);
        expect(row2(typed), isEmpty);
        expect(typed.equalsKeyId, isNull);
        final landed = CalculatorState(tape: pressed('$sides ÷ 0 ='));
        expect(landed.tape.endsWithError, isFalse);
        expect(row1(landed), isEmpty);
        expect(row2(landed), isEmpty);
        expect(landed.equalsKeyId, isNull);
        final retyped = CalculatorState(tape: pressed('$sides ÷ 0 = 2'));
        expect(row1(retyped), ['Calc: 9ft 4in']);
        expect(retyped.equalsKeyId, Tape.calcKey);
      });

      test('the equals key names only an answer = lands: after a result or '
          'with an operator waiting for its number it reads =, though the '
          'strip still offers answers (term 2.15, Section 1.2)', () {
        const sides = '[Length] 2 0 ft [Width] 1 0 ft';
        final offered = CalculatorState(tape: pressed(sides));
        final CalculatorSuggestion(:value) = offered.suggestions.first;
        expect(offered.equalsLands, offered.suggestions.first);
        expect(offered.equalsKeyId, DeterministicRules.areaKey);
        final landed = pressed(
          sides,
        ).landAnswer(DeterministicRules.areaKey, value);
        for (final state in [
          CalculatorState(tape: (landed as TapeChanged).tape),
          CalculatorState(tape: pressed('$sides +')),
        ]) {
          expect(state.suggestions, isNotEmpty);
          expect(state.equalsLands, isNull);
          expect(state.equalsKeyId, isNull);
        }
      });

      test('after a result, = lands no rule answer the named values earned '
          'before it: Length 12 ft Width 10 ft, Area, 5 ft reads = and lands '
          'nothing, while a running total or a trig answer after the result '
          'still lands (term 2.15)', () {
        const sides = '[Length] 1 2 ft [Width] 1 0 ft';
        final area = CalculatorState(tape: pressed(sides)).suggestions.first;
        final landed =
            pressed(sides).landAnswer(DeterministicRules.areaKey, area.value)
                as TapeChanged;
        final typed = CalculatorState(tape: pressed('5 ft', tape: landed.tape));
        expect(
          typed.suggestions.map((suggestion) => suggestion.key),
          contains(DeterministicRules.diagonalKey),
        );
        expect(typed.equalsLands, isNull);
        expect(typed.equalsKeyId, isNull);
        final continued = CalculatorState(
          tape: pressed('× 2', tape: landed.tape),
        );
        expect(
          continued.equalsLands,
          isA<CalculatorSuggestion>().having(
            (suggestion) => suggestion.text,
            'text',
            '240ft²',
          ),
        );
        final sine = CalculatorState(
          tape: pressed('[SIN] 3 0', tape: landed.tape),
        );
        expect(
          sine.equalsLands,
          isA<CalculatorSuggestion>().having(
            (suggestion) => suggestion.key,
            'key',
            TrigFunction.sine.key,
          ),
        );
      });

      test('an error chip that ends the chain hides the rule answers the '
          'named values would earn, and a result after it starts a chain '
          'that is offered again', () {
        final error = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + 7 8 lbs ='),
        );
        expect(error.tape.endsWithError, isTrue);
        expect(row1(error), isEmpty);
        expect(row2(error), isEmpty);
        expect(error.equalsKeyId, isNull);
        expect(row1(CalculatorState(tape: pressed('5 ÷ 0 = 2 = + 1'))), [
          'Calc: 3.5',
        ]);
      });

      test('a new value typed after an error chip brings the strip back: the '
          'silence reaches back only to the chip that starts the chain, '
          'never past a chip with no operator', () {
        final bare = CalculatorState(tape: pressed('7 8 lbs ÷ 1 2 ft = 3 ft'));
        expect(row2(bare), ['36in', '1yd', '0.91m']);
        expect(bare.equalsKeyId, isNull);
        final named = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + 7 8 lbs = 3 ft'),
        );
        expect(row2(named), ['36in', '1yd', '0.91m']);
        expect(
          row1(named),
          isNot(isEmpty),
          reason: 'the named values before the error keep their answers',
        );
      });

      test('an open bracket after named values keeps the strip empty, with '
          'nothing on the equals key, until it closes (Section 7)', () {
        final open = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + ( 2'),
        );
        expect(row1(open), isEmpty);
        expect(row2(open), isEmpty);
        expect(open.equalsKeyId, isNull);
        final closed = CalculatorState(
          tape: pressed('[Length] 2 2 ft [Width] 1 8 ft + ( 2 ft ('),
        );
        expect(row1(closed), isNot(isEmpty));
        expect(closed.equalsKeyId, isNotNull);
      });

      test('a trig chip that continues a chain follows Calc, so = lands the '
          'chain; one that stands alone or builds its own ratio leads '
          '(term 2.15, rule 4.6, walkthrough 23.3)', () {
        final product = CalculatorState(tape: pressed('5 × [SIN] 3 0'));
        expect(row1(product), ['Calc: 2.5', 'Sine: 0.5']);
        expect(product.equalsKeyId, Tape.calcKey);
        final sum = CalculatorState(tape: pressed('5 + [SIN] 3 0'));
        expect(row1(sum), ['Calc: 5.5', 'Sine: 0.5']);
        expect(sum.equalsKeyId, Tape.calcKey);
        final reach = CalculatorState(tape: pressed('5 + [ATAN] 1 6 ÷ 1 2'));
        expect(row1(reach), ['Calc: 58.13°', 'Arctangent(16 ÷ 12): 53.13°']);
        expect(reach.equalsKeyId, Tape.calcKey);
        final alone = CalculatorState(tape: pressed('[ATAN] 1 6 ÷ 1 2'));
        expect(row1(alone), ['Arctangent(16 ÷ 12): 53.13°', 'Calc: 1.33']);
        expect(alone.equalsKeyId, 'Arctangent(16 ÷ 12)');
        final typed = CalculatorState(tape: pressed('[SIN] 3 0'));
        expect(row1(typed), ['Sine: 0.5']);
        expect(typed.equalsKeyId, 'Sine');
      });

      test('a bracket that continues a chain from a result offers Calc with '
          'Ans on the equals key (doc line 1011)', () {
        final group = CalculatorState(
          tape: pressed('3 6 ft ÷ 1 2 ft = × ( 4 + 1 ('),
        );
        expect(row1(group), ['Calc: 15']);
        expect(group.equalsKeyId, CalculatorState.ansKey);
        final open = CalculatorState(tape: pressed('3 6 ft ÷ 1 2 ft = × ( 4'));
        expect(row1(open), isEmpty);
        expect(open.equalsKeyId, isNull);
      });

      test('row 2 holds the value on screen in its other units: a typed '
          'length, a result, an angle answer (S03, S16)', () {
        final typed = CalculatorState(tape: pressed('[Length] 2 2 ft'));
        expect(row1(typed), isEmpty);
        expect(typed.equalsKeyId, isNull);
        expect(row2(typed), ['264in', '7.33yd', '6.71m']);
        expect(row2(CalculatorState(tape: pressed('[Length] 2 2 ft in'))), [
          '22ft 0in',
          '6,706mm',
        ]);
        expect(row2(CalculatorState(tape: pressed('1 2 ft × 5 ft ='))), [
          '6.67yd²',
          '8,640in²',
          '5.57m²',
        ]);
        expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
          '27°33\'10"',
        ]);
        expect([
          for (final s in typed.conversions) s.kind,
        ], everyElement(CalculatorSuggestionKind.conversion));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'an operator with values on both sides offers Calc, the equals key '
        'reads Calc, and = lands it (S14)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 × 5 6 ft ='),
        skip: 5,
        expect: () => [
          tapeState(pressed('7 8 × 5 6 ft')),
          tapeState(pressed('7 8 × 5 6 ft =')),
        ],
        verify: (bloc) {
          final before = CalculatorState(tape: pressed('7 8 × 5 6 ft'));
          expect(row1(before), ['Calc: 4368ft 0in']);
          expect(
            before.suggestions.single.kind,
            CalculatorSuggestionKind.runningTotal,
          );
          expect(before.equalsKeyId, Tape.calcKey);
          expect(row2(before), ['672in', '18.67yd', '17.07m']);
          expect(bloc.state.valueText, '4368ft 0in');
          expect(row1(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chain continuing from a result relabels the equals key Ans while '
        'the strip still says Calc (S22; rule 4.9)',
        build: () => bloc,
        act: (bloc) => type(bloc, '3 6 ft ÷ 1 2 ft = × 4'),
        skip: 9,
        expect: () => [
          tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 4')),
          tapeState(carriedForward('3 6 ft ÷ 1 2 ft =', '× 4')).copyWith(
            bankedTape: () => pressed('3 6 ft ÷ 1 2 ft ='),
            bankedSessionId: () => 'session-1',
            bankedCarriedForward: true,
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), ['Calc: 12']);
          expect(bloc.state.equalsKeyId, CalculatorState.ansKey);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chain started afresh after a result reads Calc again, not Ans',
        build: () => bloc,
        act: (bloc) => type(bloc, '3 6 ft ÷ 1 2 ft = [Length] 2 ft × 4'),
        skip: 12,
        expect: () => [
          tapeState(pressed('[Length] 2 ft × 4')),
          tapeState(pressed('[Length] 2 ft × 4')).copyWith(
            bankedTape: () => pressed('3 6 ft ÷ 1 2 ft ='),
            bankedSessionId: () => 'session-1',
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(row1(bloc.state), ['Calc: 8ft 0in']);
          expect(bloc.state.equalsKeyId, Tape.calcKey);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a pending trig chip leads the row with its answer and the ratio it '
        'builds across ÷ keeps the Calc beside it (S111)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[ATAN] 1 6 ÷ 1 2'),
        skip: 5,
        expect: () => [tapeState(pressed('[ATAN] 1 6 ÷ 1 2'))],
        verify: (bloc) {
          expect(row1(bloc.state), [
            'Arctangent(16 ÷ 12): 53.13°',
            'Calc: 1.33',
          ]);
          expect(bloc.state.equalsKeyId, 'Arctangent(16 ÷ 12)');
          expect(row2(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the strip is empty while a bracket is open and offers the whole '
        'chain\'s Calc once it closes (S128)',
        build: () => bloc,
        act: (bloc) => type(bloc, '2 + ( 3 × 4 ('),
        skip: 5,
        expect: () => [
          tapeState(pressed('2 + ( 3 × 4')),
          tapeState(pressed('2 + ( 3 × 4 (')),
        ],
        verify: (bloc) {
          final open = CalculatorState(tape: pressed('2 + ( 3 × 4'));
          expect(open.suggestions, isEmpty);
          expect(open.conversions, isEmpty);
          expect(open.equalsKeyId, isNull);
          expect(row1(bloc.state), ['Calc: 14']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after an error chip both rows stay empty on purpose',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          expect(bloc.state.suggestions, isEmpty);
          expect(bloc.state.conversions, isEmpty);
          expect(bloc.state.equalsKeyId, isNull);
        },
      );

      test('a typed angle, a bare number and a weight read as the doc says: '
          'no conversions for the first two, weights for the third', () {
        expect(
          row2(CalculatorState(tape: pressed('[Pitch] 8 . 4 5'))),
          isEmpty,
        );
        expect(row2(CalculatorState(tape: pressed('7 8'))), isEmpty);
        expect(row2(CalculatorState(tape: pressed('7 8 lbs'))), [
          '35.38kg',
          '0.04 ton',
        ]);
        expect(
          row2(
            CalculatorState(tape: pressed('[Length] 2 2 ft [Width] 1 8 ft 8')),
          ),
          isEmpty,
          reason: 'an unfinished compound has no value to convert yet',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting Area lands it as a result chip; the other answers stay on '
        'offer and the result\'s conversions take row 2',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Length'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Width'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSelected(Unit.inch))
          ..add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in'),
            ),
          ),
        skip: 10,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in').value,
              ),
            ),
          );
          // the store's answer for the new area follows the key (S2a 2/2)
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) {
          expect(
            [
              for (final chip in bloc.state.chipsList)
                '${chip.label}${chip.value}',
            ],
            ['Length22ft', 'Width18ft 8in', 'Area410.67ft²'],
          );
          expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          expect(bloc.state.valueText, '410.67ft²');
          expect(row1(bloc.state), [
            'Drywall: 12.83',
            'Drywall: 11.41',
            'Drywall: 10.27',
            'Diagonal: 28.85ft',
            'Perimeter: 81.33ft',
          ]);
          expect(row2(bloc.state), [
            '45.63yd²',
            '59,136in²',
            '38.15m²',
            '0.0094acre',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= lands the leading suggestion when the strip has one (Area), as '
        'accepting it would',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Width] 1 0 ft ='),
        skip: 8,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 0 ft [Width] 1 0 ft').value,
              ),
            ),
          );
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) => expect(bloc.state.valueText, '200ft²'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Rise and Run earn the three pitch spellings; the long name keeps the '
        'equals key\'s own id, and the accepted spelling leaves the row (S08)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Rise] 6 ft [Run] 1 2 ft');
          bloc.add(
            CalculatorSuggestionAccepted(leadingOf('[Rise] 6 ft [Run] 1 2 ft')),
          );
        },
        skip: 6,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft')),
          tapeState(
            pressed('[Rise] 6 ft [Run] 1 2 ft').append(
              ResultChip(
                key: DeterministicRules.pitchRiseKey,
                value: leadingOf('[Rise] 6 ft [Run] 1 2 ft').value,
              ),
            ),
          ),
        ],
        verify: (bloc) {
          final before = CalculatorState(
            tape: pressed('[Rise] 6 ft [Run] 1 2 ft'),
          );
          expect(row1(before).take(3), [
            'Pitch-rise per 12in run: 6in/12in',
            'Pitch-degrees: 26.57°',
            'Pitch-grade: 50%',
          ]);
          expect(before.equalsKeyId, DeterministicRules.pitchRiseKey);
          expect(bloc.state.valueText, '6in/12in');
          expect(row1(bloc.state).take(2), [
            'Pitch-degrees: 26.57°',
            'Pitch-grade: 50%',
          ]);
          expect(row2(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting a prefix trig answer lands the tape the postfix order '
        'lands (rule 4.11)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[SIN] 3 8');
          bloc.add(CalculatorSuggestionAccepted(leadingOf('[SIN] 3 8')));
        },
        skip: 3,
        expect: () => [tapeState(pressed('3 8 [SIN]'))],
        verify: (bloc) {
          expect(row1(CalculatorState(tape: pressed('[SIN] 3 8'))), [
            'Sine: 0.615661',
          ]);
          expect(row1(bloc.state), isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a typed length offers its conversions, and accepting one converts '
        'it in place through the unit key (S03, S05)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 2 ft');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('[Length] 2 2 ft')),
          );
        },
        skip: 3,
        expect: () => [
          tapeState(pressed('[Length] 2 2 ft')),
          tapeState(pressed('[Length] 2 2 ft in')),
        ],
        verify: (bloc) {
          final typed = CalculatorState(tape: pressed('[Length] 2 2 ft'));
          expect(row1(typed), isEmpty);
          expect(typed.equalsKeyId, isNull);
          expect(row2(typed), ['264in', '7.33yd', '6.71m']);
          expect(bloc.state.valueText, '264in');
          expect(row2(bloc.state), ['22ft 0in', '6,706mm']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a result offers its conversions and accepting one re-spells the '
        'result in place',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '1 2 ft × 5 ft =');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('1 2 ft × 5 ft =')),
          );
        },
        skip: 7,
        expect: () => [tapeState(pressed('1 2 ft × 5 ft = yd'))],
        verify: (bloc) {
          expect(row2(CalculatorState(tape: pressed('1 2 ft × 5 ft ='))), [
            '6.67yd²',
            '8,640in²',
            '5.57m²',
          ]);
          expect(bloc.state.valueText, '6.67yd²');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an angle answer offers its other spelling, and accepting it respells '
        'the answer as the D:M:S key does',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '1 2 ÷ 2 3 [ATAN]');
          bloc.add(
            CalculatorSuggestionAccepted(conversionOf('1 2 ÷ 2 3 [ATAN]')),
          );
        },
        skip: 6,
        expect: () => [tapeState(pressed('1 2 ÷ 2 3 [ATAN] [DMS]'))],
        verify: (bloc) {
          expect(row2(CalculatorState(tape: pressed('1 2 ÷ 2 3 [ATAN]'))), [
            '27°33\'10"',
          ]);
          expect(bloc.state.valueText, '27°33\'10"');
          expect(row2(bloc.state), ['27.55°']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer drops the empty chip a key had opened',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height]');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height]'),
            ),
          );
        },
        skip: 9,
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 0 ft [Width] 1 0 ft').value,
              ),
            ),
          );
          return [landed, landed.copyWith(stores: storesOf(landed))];
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer while a value is unfinished is refused the way '
        '= is, and the tape keeps the dangling number',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height] 8');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height] 8'),
            ),
          );
        },
        skip: 10,
        expect: () => [
          tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft [Height] 8'),
          ).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting an answer over a dangling fraction is refused with the '
        'fraction\'s own reason, as = refuses it',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6');
          bloc.add(
            CalculatorSuggestionAccepted(
              leadingOf('[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6'),
            ),
          );
        },
        skip: 13,
        expect: () => [
          tapeState(
            pressed('[Length] 2 0 ft [Width] 1 0 ft [Height] 7 / 1 6'),
          ).copyWith(
            refusal: () =>
                const TapeEntryRefused(EntryRefusal.fractionNeedsUnit),
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a chip the strip no longer offers, tapped again before the strip '
        'redrew, changes nothing',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 2 ft [Width] 1 8 ft 8 in');
          final area = leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in');
          bloc
            ..add(CalculatorSuggestionAccepted(area))
            ..add(CalculatorSuggestionAccepted(area));
        },
        skip: 11,
        // the second tap changes nothing; the one state left is the store's
        // answer for the Area the first tap landed (S2a 2/2)
        expect: () {
          final landed = tapeState(
            pressed('[Length] 2 2 ft [Width] 1 8 ft 8 in').append(
              ResultChip(
                key: DeterministicRules.areaKey,
                value: leadingOf('[Length] 2 2 ft [Width] 1 8 ft 8 in').value,
              ),
            ),
          );
          return [landed.copyWith(stores: storesOf(landed))];
        },
        verify: (bloc) => expect(
          [for (final chip in bloc.state.chipsList) chip.label],
          ['Length', 'Width', DeterministicRules.areaKey],
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a conversion of a bare number and an answer with no key, which the '
        'strip never offers, change nothing',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('5'))
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: null,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.conversion,
                text: '5',
              ),
            ),
          )
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: null,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.answer,
                text: '5',
              ),
            ),
          ),
        skip: 1,
        expect: () => <CalculatorState>[],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'with named values and an operator pending, the strip shows the '
        'running total in place of the rule answers, and = lands it (2.15; '
        'walkthrough 12.3)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Rise] 6 ft [Run] 1 2 ft × 2 ='),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft × 2')),
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft × 2 =')),
        ],
        verify: (bloc) {
          final pending = CalculatorState(
            tape: pressed('[Rise] 6 ft [Run] 1 2 ft × 2'),
          );
          expect(row1(pending), ['Calc: 24ft 0in']);
          expect(pending.equalsKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '24ft 0in');
          expect(bloc.state.labelKeyId, Tape.calcKey);
        },
      );
    });

    group('S1b 3/6: what = lands and what an accepted chip lands', () {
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
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      for (final (keys, calc) in const [
        ('5 + [SIN] 3 0 =', '5.5'),
        ('2 × [COS] 6 0 =', '1'),
        ('5 + [ATAN] 1 6 ÷ 1 2 =', '58.13°'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '= lands the chain a trig chip continues, not the trig answer: '
          '$keys is Calc $calc (term 2.15, rule 4.6)',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          skip: keys.split(' ').length - 1,
          expect: () => [tapeState(pressed(keys))],
          verify: (bloc) {
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.valueText, calc);
          },
        );
      }

      for (final operator in const ['+', '×']) {
        blocTest<CalculatorBloc, CalculatorState>(
          '= after a trailing $operator is refused with "Type a number '
          'first" / "Type the number after $operator, then press =." and '
          'keeps the operator, in place of landing the leading suggestion '
          'over it (rule 4.12; decision tree rows 108 and 115)',
          build: () => bloc,
          act: (bloc) =>
              type(bloc, '[Length] 2 0 ft [Width] 1 0 ft $operator ='),
          skip: 9,
          expect: () => [
            tapeState(
              pressed('[Length] 2 0 ft [Width] 1 0 ft $operator'),
            ).copyWith(
              refusal: () =>
                  const TapeRefused(TapeRefusal.operatorNeedsANumber),
              toastsRaised: 1,
            ),
          ],
          verify: (bloc) {
            expect(
              bloc.state.toast,
              CalculatorEqualsNeedsANumberToast(operator: operator),
            );
            expect(bloc.state.tape.endsWithOperator, isTrue);
            expect(
              bloc.state.suggestions.first.key,
              DeterministicRules.areaKey,
            );
            expect(
              [for (final chip in bloc.state.chipsList) chip.value],
              ['20ft', '10ft', operator],
            );
          },
        );
      }

      Tape landedOn(Tape tape, int offer) {
        final answer = CalculatorState(tape: tape).suggestions[offer];
        return switch (tape.landAnswer(answer.key!, answer.value)) {
          TapeChanged(:final tape) => tape,
          final other => throw StateError('$other'),
        };
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the first = lands Area; a second and a third = are refused as the '
        'result already shown, while a tapped chip still lands its answer',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 2 0 ft [Width] 1 0 ft = = =');
          bloc.add(
            CalculatorSuggestionAccepted(
              CalculatorState(
                tape: landedOn(pressed('[Length] 2 0 ft [Width] 1 0 ft'), 0),
              ).suggestions.first,
            ),
          );
        },
        skip: 8,
        expect: () {
          final area = landedOn(pressed('[Length] 2 0 ft [Width] 1 0 ft'), 0);
          // the store's answer for Area 200ft² is queued behind the three
          // keys and arrives once Diagonal is on the display: no longer
          // watched, it is dropped (S2a 2/2)
          return [
            tapeState(area),
            tapeState(area).copyWith(
              refusal: () => const TapeRefused(TapeRefusal.resultAlreadyShown),
            ),
            tapeState(landedOn(area, 0)),
          ];
        },
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.label],
            ['Length', 'Width', 'Area', 'Diagonal'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting the acre chip converts the area result in place '
        '(walkthrough 14.5), and the other conversions stay on offer',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '2 0 0 ft × 8 0 ft =');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('2 0 0 ft × 8 0 ft =').conversions.last,
            ),
          );
        },
        skip: 9,
        expect: () => [
          isA<CalculatorState>()
              .having((s) => s.valueText, 'valueText', '0.3673acre')
              .having((s) => s.labelKeyId, 'labelKeyId', Tape.calcKey)
              .having((s) => s.refusal, 'refusal', isNull),
        ],
        verify: (bloc) {
          expect(
            [for (final s in bloc.state.conversions) s.text],
            ['16,000ft²', '1,777.78yd²', '2,304,000in²', '1,486.45m²'],
          );
        },
      );

      for (final (keys, index, chip) in const [
        ('2 yd', 0, '6ft 0in'),
        ('2 6 4 in', 0, '22ft 0in'),
        ('1 m', 0, '3ft 3-3/8in'),
        ('1 m', 1, '39-3/8in'),
        ('[Width] 7 / 1 6 in', 0, '0ft 0-7/16in'),
        ('1 0 bf', 0, '0.83ft³'),
        ('5 0 0 0 lbs', 1, '2.5 ton'),
        ('1 2 ft × 5 ft =', 0, '6.67yd²'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'accepting the conversion chip "$chip" lands the text the chip '
          'shows: $keys (Section 1.2, walkthrough 14.2; decision tree row '
          '201)',
          build: () => bloc,
          act: (bloc) {
            type(bloc, keys);
            bloc.add(
              CalculatorSuggestionAccepted(stateOf(keys).conversions[index]),
            );
          },
          skip: keys.split(' ').length,
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', chip)
                .having((s) => s.refusal, 'refusal', isNull),
          ],
          verify: (bloc) => expect(stateOf(keys).conversions[index].text, chip),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while an operator waits for its number is '
        'refused as = is with "Type a number first" / "Type the number after '
        '×, or press ⌫.", and the operator and the chip stay (walkthrough '
        '21.3; Section 5.1; CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×'],
          );
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '×'),
          );
          expect(
            bloc.state.suggestions.first.key,
            DeterministicRules.areaKey,
            reason: 'the strip still offers Area for the next tap',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped twice while × waits is refused twice over, '
        '"Type a number first" each time, and the chips still end with × '
        '(rule 4.12; CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          final area = stateOf(
            '[Length] 1 2 ft [Width] 1 0 ft',
          ).suggestions.first;
          bloc.add(CalculatorSuggestionAccepted(area));
          bloc.add(CalculatorSuggestionAccepted(area));
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '×'),
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after "Type a number first" removes the waiting × and '
        'closes the Alert (CA-1515)',
        build: () => bloc,
        seed: () => tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')),
        act: (bloc) => bloc
          ..add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          )
          ..add(const CalculatorControlActioned(ControlAction.delete)),
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
          tapeState(
            pressed('[Length] 1 2 ft [Width] 1 0 ft × ⌫'),
          ).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while a reopened chip is emptied says "Finish '
        'this value first", not "Type a number first": the edit is refused '
        'before the waiting operator is (Section 5.5; CA-1515)',
        build: () => bloc,
        seed: () =>
            tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫')),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(
            stateOf('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫').suggestions
                .firstWhere((chip) => chip.key == DeterministicRules.areaKey),
          ),
        ),
        expect: () => [
          tapeState(
            pressed('[Length] 1 2 ft [Width] 1 0 ft × 2 = tap:2 ⌫'),
          ).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.finishThisValueFirst),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isA<CalculatorFinishValueToast>());
          expect(bloc.state.tape.editing, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= inside a bracket on a waiting × is refused with "Type a number '
        'first" / "Type the number after ×, then press =.", and the bracket '
        'and the × stay ( ( 12 × =; decision tree row 108)',
        build: () => bloc,
        seed: () => tapeState(pressed('( 1 2 ×')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        expect: () => [
          tapeState(pressed('( 1 2 ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.operatorNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorEqualsNeedsANumberToast(operator: '×'),
          );
          expect(bloc.state.tape.openBracket, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket key on a waiting × is refused with "Type a number '
        'first" / "Type the number after ×, then press ( ).", and the '
        'bracket stays open (decision tree row 154; Section 7)',
        build: () => bloc,
        seed: () => tapeState(pressed('2 + ( 3 ×')),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.paren)),
        expect: () => [
          tapeState(pressed('2 + ( 3 ×')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.bracketNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorBracketNeedsANumberToast(operator: '×'),
          );
          expect(bloc.state.tape.openBracket, isNotNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip tapped while ÷ waits for its divisor is refused with '
        '"Type a number first" / "Type the number after ÷, or press ⌫.", '
        'naming ÷, not with the divisor Alert, and the ÷ stays (CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ÷');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
        },
        skip: 9,
        expect: () => [
          tapeState(pressed('[Length] 1 2 ft [Width] 1 0 ft ÷')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.answerNeedsANumber),
            toastsRaised: 1,
          ),
        ],
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorTypeANumberFirstToast(operator: '÷'),
          );
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '÷'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the number typed after the refused tap takes the operator, and the '
        'leading strip chip, the running total, then lands as it does today '
        '(CA-1515)',
        build: () => bloc,
        act: (bloc) {
          type(bloc, '[Length] 1 2 ft [Width] 1 0 ft ×');
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft').suggestions.first,
            ),
          );
          bloc.add(const CalculatorDigitPressed('2'));
          bloc.add(
            CalculatorSuggestionAccepted(
              stateOf('[Length] 1 2 ft [Width] 1 0 ft × 2').suggestions.first,
            ),
          );
        },
        skip: 11,
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.refusal, isNull);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['12ft', '10ft', '×2', '20ft 0in'],
          );
          expect(bloc.state.tape.chips.last, isA<ResultChip>());
        },
      );
    });

    group('S1b 4/6: the label and the value', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test(
        'the label names the key, the operator of a chip with no key, or '
        'a bare value, with the reading of a bare number (S134, S42, S95)',
        () {
          expect(stateOf('').displayLabel, isNull);
          expect(
            stateOf('1 2 ft').displayLabel,
            const CalculatorDisplayLabel(),
          );
          expect(
            stateOf('5 ÷ 0 =').displayLabel,
            CalculatorDisplayLabel(keyId: CalculationError.divisionByZero.name),
            reason:
                'the reopened divisor is titled by its error, with no '
                'dots, while the value reads Error (Section 5.3)',
          );
          expect(
            stateOf('5 ÷ 0 = 2').displayLabel,
            const CalculatorDisplayLabel(operator: Operator.divide),
          );
          expect(stateOf('5 ÷ 0 =').valueReadsError, isTrue);
          expect(stateOf('5 ÷ 0 = 2').valueReadsError, isFalse);
          expect(stateOf('7 8 lbs ÷ 1 2 ft =').valueReadsError, isTrue);
          expect(
            stateOf('1 2').displayLabel,
            const CalculatorDisplayLabel(isTyping: true),
          );
          expect(
            stateOf('[Length] 2 2').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Length', isTyping: true),
          );
          expect(
            stateOf('[Length] 2 2 ft').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Length'),
          );
          expect(
            stateOf('5').displayLabel,
            const CalculatorDisplayLabel(isTyping: true),
          );
          expect(
            stateOf('2 + 1 2').displayLabel,
            const CalculatorDisplayLabel(operator: Operator.add),
          );
          expect(
            stateOf('2 × [Width] 1 8').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Width',
              operator: Operator.multiply,
              isTyping: true,
            ),
          );
          expect(
            stateOf('2 × [Pitch] 3 0 .').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              operator: Operator.multiply,
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Slope] 7').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Slope',
              reading: NumberReading.grade,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 8 in').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.risePerFoot,
            ),
          );
          expect(
            stateOf('[Pitch] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 6 / 1 2').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.risePerFoot,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[SIN]').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Sine',
              reading: NumberReading.degrees,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[ACOS] 0 . 5').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Arccosine',
              reading: NumberReading.ratio,
              isTyping: true,
            ),
          );
          expect(
            stateOf('3 8 [DMS] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              reading: NumberReading.degreesMinutesSeconds,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Pitch] 3 8 [DMS] 3 0').displayLabel,
            const CalculatorDisplayLabel(
              keyId: 'Pitch',
              reading: NumberReading.degreesMinutesSeconds,
              isTyping: true,
            ),
          );
          expect(
            stateOf('[Width]').displayLabel,
            const CalculatorDisplayLabel(keyId: 'Width', isTyping: true),
          );
          expect(
            stateOf('2 ft × 3 =').displayLabel,
            const CalculatorDisplayLabel(keyId: Tape.calcKey),
          );
          expect(
            stateOf('7 8 lbs ÷ 1 2 ft =').displayLabel,
            CalculatorDisplayLabel(keyId: CalculationError.dimensionError.name),
          );
        },
      );

      test('a bracket\'s factor is the icon of the operator that leads it, '
          'and none when the bracket starts the chain', () {
        expect(
          stateOf('2 + ( 3 (').chipsList.last.factor,
          CoreIcons.addOperator,
        );
        expect(
          stateOf('2 − ( 3 (').chipsList.last.factor,
          CoreIcons.subtractOperator,
        );
        expect(
          stateOf('2 × ( 3 (').chipsList.last.factor,
          CoreIcons.multiplyOperator,
        );
        expect(stateOf('2 ÷ ( 3 (').chipsList.last.factor, CoreIcons.divide);
        expect(stateOf('( 3 (').chipsList.last.factor, isNull);
        expect(stateOf('2 + 3').chipsList.last.factor, isNull);
      });

      test('a closed bracket is named by its operator and its inside, and '
          'the value row shows what it is worth (Section 7)', () {
        final closed = stateOf('2 + ( 3 × 4 (');
        expect(
          closed.displayLabel,
          const CalculatorDisplayLabel(
            operator: Operator.add,
            bracketExpression: '3×4',
          ),
        );
        expect(closed.valueText, '12');
        expect([for (final chip in closed.chipsList) chip.value], ['2', '3×4']);

        final first = stateOf('( 3 × 4 (');
        expect(
          first.displayLabel,
          const CalculatorDisplayLabel(bracketExpression: '3×4'),
        );
        expect(first.valueText, '12');

        final open = stateOf('2 + ( 3 × 4');
        expect(
          open.displayLabel,
          const CalculatorDisplayLabel(operator: Operator.multiply),
        );
        expect(open.valueText, '4');

        final empty = stateOf('2 + (');
        expect(empty.displayLabel, isNull);
        expect(empty.valueText, '');
        expect(
          stateOf('2 + ( 3 ×').displayLabel,
          const CalculatorDisplayLabel(
            operator: Operator.multiply,
            isTyping: true,
          ),
        );
        expect([for (final chip in empty.chipsList) chip.value], ['2', '']);
        expect(empty.chipsList.last.type, CoreCalculatorChipType.bracketOpen);
        expect(empty.chipsList.last.factor, CoreIcons.addOperator);
      });

      test('the value row and the tape write a bare number\'s reading after '
          'it: degrees, a grade, a rise per 12in; a point still open, a '
          'D:M:S spelling and a ratio are left as typed', () {
        expect(stateOf('[Pitch] 3 0').valueText, '30°');
        expect(stateOf('[Pitch] 8 .').valueText, '8.');
        expect(stateOf('[Pitch] 8 . 4 5', tape: metric).valueText, '8.45°');
        expect(stateOf('[Pitch] 8 in').valueText, '8in/12in');
        expect(stateOf('[Pitch] 6 / 1 2').valueText, '6/12');
        expect(
          [
            for (final chip in stateOf('[Pitch] 6 / 1 2 +').chipsList)
              chip.value,
          ],
          ['6in/12in', '+'],
        );
        expect(stateOf('[Pitch] 1 / 4 in').valueText, '1/4in/12in');
        expect(
          [
            for (final chip in stateOf('[Pitch] 1 / 4 in +').chipsList)
              chip.value,
          ],
          ['1/4in/12in', '+'],
        );
        expect(
          stateOf('[Pitch] 6 / 1 2 in').valueText,
          '6in/12in',
          reason:
              'a fraction over 12 closed with Inch is the rise in 12, '
              'never 6/12in/12in (CA-1541)',
        );
        expect(
          [
            for (final chip in stateOf('[Pitch] 6 / 1 2 in +').chipsList)
              chip.value,
          ],
          ['6in/12in', '+'],
        );
        expect(stateOf('[Pitch] 1 8 / 1 2 in').valueText, '18in/12in');
        expect(stateOf('[Pitch] 7 / 1 6 in').valueText, '7/16in/12in');
        expect(
          stateOf('[Pitch] 6 / 1 2 in').displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.risePerFoot,
          ),
        );
        expect(stateOf('[Slope] 7').valueText, '7%');
        expect(stateOf('[SIN] 3 8 . 3 0').valueText, '38.30°');
        expect(stateOf('[ACOS] 0 . 5').valueText, '0.5');
        expect(stateOf('3 8 [DMS] 3 0').valueText, '38°30\'00"');
        expect(stateOf('[Width] 1 8 ft 8').valueText, '18ft 8');
        expect(stateOf('[Pitch]').valueText, '');
        expect(
          [for (final chip in stateOf('[Pitch] 8 in').chipsList) chip.value],
          ['8in/12in'],
        );
        expect(
          [
            for (final chip in stateOf('3 8 [SIN]').chipsList)
              '${chip.label}${chip.value}',
          ],
          ['Sine38°', 'Sine0.615661'],
        );
      });
    });

    group('CA-1541: a plain Pitch number on an Imperial phone (product '
        'decision of 6 December 2026)', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      String? pillText(CalculatorState state) => switch (state.dependentKeys) {
        [CalculatorReadAsPill(:final sourceText, :final targetText)] =>
          '$sourceText → $targetText',
        _ => null,
      };

      test('1 to 24 reads in/12in on the value row and the tape, under the '
          'label "Pitch · in/12in…"; under 1, over 24 and on a Metric phone '
          'it stays degrees', () {
        for (final (keys, text) in const [
          ('[Pitch] 8', '8in/12in'),
          ('[Pitch] 1', '1in/12in'),
          ('[Pitch] 2 4', '24in/12in'),
          ('[Pitch] 8 . 5', '8.5in/12in'),
          ('[Pitch] 2 5', '25°'),
          ('[Pitch] 0 . 5', '0.5°'),
          ('[Pitch] 0 . 9 9', '0.99°'),
          ('[Pitch] 2 4 . 0 1', '24.01°'),
          ('[Pitch] 8 .', '8.'),
        ]) {
          expect(stateOf(keys).valueText, text, reason: keys);
        }
        expect(stateOf('[Pitch] 8', tape: metric).valueText, '8°');
        expect(
          [for (final chip in stateOf('[Pitch] 8 +').chipsList) chip.value],
          ['8in/12in', '+'],
        );
        expect(
          stateOf('[Pitch] 8').displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.risePerFoot,
            isTyping: true,
          ),
        );
      });

      test('the pill offers 8°, then 8in/12in; it hides while Run is typed '
          'and shows again on the reopened Pitch chip, with the same text', () {
        expect(pillText(stateOf('[Pitch] 8')), '8in/12in → 8°');
        final picked = stateOf('[Pitch] 8 pill');
        expect(picked.valueText, '8°');
        expect(
          picked.displayLabel,
          const CalculatorDisplayLabel(
            keyId: 'Pitch',
            reading: NumberReading.degrees,
            isTyping: true,
          ),
        );
        expect(pillText(picked), '8° → 8in/12in');
        expect(pillText(stateOf('[Pitch] 8 [Run] 1 1 ft 6 in')), isNull);
        expect(
          pillText(stateOf('[Pitch] 8 [Run] 1 1 ft 6 in tap:0')),
          '8in/12in → 8°',
        );
        expect(
          pillText(stateOf('[Pitch] 8 pill [Run] 1 1 ft 6 in tap:0')),
          '8° → 8in/12in',
        );
        expect(pillText(stateOf('[Pitch] 8', tape: metric)), '8° → 8in/12in');
      });

      test('Pitch 8 with Run 11ft 6in offers Rise and the Diagonal at once, '
          'and so does the reopened chip after "Use 8°"', () {
        final roof = stateOf('[Pitch] 8 [Run] 1 1 ft 6 in');
        expect(
          roof.suggestions.map((suggestion) => suggestion.key),
          containsAll(['Rise', 'Diagonal']),
        );
        final degrees = stateOf('[Pitch] 8 [Run] 1 1 ft 6 in tap:0 pill');
        expect(
          degrees.suggestions.map((suggestion) => suggestion.key),
          containsAll(['Rise', 'Diagonal']),
        );
      });

      void typeRoof(CalculatorBloc bloc) => bloc
        ..add(const CalculatorKeySelected('Pitch'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorKeySelected('Run'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorDigitPressed('6'))
        ..add(const CalculatorUnitSelected(Unit.inch));

      blocTest<CalculatorBloc, CalculatorState>(
        'Imperial Pitch 8 + Run 11ft 6in = gives Rise 7ft 8in, which the '
        'Rise answer writes in decimal feet as every Rise answer does today',
        build: () => bloc,
        act: (bloc) {
          typeRoof(bloc);
          bloc.add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Rise');
          expect(bloc.state.valueText, '7.67ft');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'after a tap on the Pitch chip and "Use 8°", = gives the 8° Rise, '
        '1ft 7-3/8in, written 1.62ft',
        build: () => bloc,
        act: (bloc) {
          typeRoof(bloc);
          bloc
            ..add(const CalculatorChipTapped(0))
            ..add(const CalculatorReadAsAccepted())
            ..add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, 'Rise');
          expect(bloc.state.valueText, '1.62ft');
        },
      );

      for (final (unitKey, unit, words) in const [
        ('lbs', Unit.pound, 'Pounds is a weight, not a pitch.'),
        ('kg', Unit.kilogram, 'Kilograms is a weight, not a pitch.'),
        ('ton', Unit.ton, 'Tons is a weight, not a pitch.'),
        ('mton', Unit.metricTon, 'Metric tons is a weight, not a pitch.'),
        ('bf', Unit.boardFoot, 'Board feet is not a pitch.'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Pitch 5 then $unitKey is refused, the value stays 5in/12in, and '
          'the Alert says the 5 stays a rise ($words)',
          build: () => bloc,
          act: (bloc) => bloc
            ..add(const CalculatorKeySelected('Pitch'))
            ..add(const CalculatorDigitPressed('5'))
            ..add(CalculatorKeySelected(unitKey)),
          skip: 2,
          expect: () => [
            isA<CalculatorState>()
                .having((s) => s.valueText, 'valueText', '5in/12in')
                .having(
                  (s) => s.refusal,
                  'refusal',
                  const TapeEntryRefused(EntryRefusal.needsLength),
                )
                .having(
                  (s) => s.toast,
                  'toast',
                  CalculatorPitchUnitToast(
                    unit: unit,
                    value: '5',
                    readsRise: true,
                  ),
                )
                .having(
                  (s) => CalculatorLabelFormatter(
                    AppLocalizationsEn(),
                  ).toastBody(s.toast!),
                  'toast body',
                  '5 stays as 5in/12in. $words',
                ),
          ],
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'the Metric switch with Pitch 8 on screen changes nothing: the tape '
        'keeps its system while it holds chips, so 8in/12in stays',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorUnitSystemChanged(UnitSystem.metric)),
        verify: (bloc) {
          expect(
            bloc.state.tape.preferences.system,
            MeasurementSystem.imperial,
          );
          expect(bloc.state.valueText, '8in/12in');
        },
      );
    });

    group('S1b 5/6: the pills', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test('the Read-as pill offers the other reading of the number on the '
          'display, as a sentence from its reading to the next (S86, S92, '
          'S115, S116)', () {
        CalculatorReadAsPill pillOf(String keys, {Tape tape = const Tape()}) =>
            stateOf(keys, tape: tape).dependentKeys.single
                as CalculatorReadAsPill;

        expect(pillOf('[Pitch] 8 . 4 5', tape: metric).sourceText, '8.45°');
        expect(
          pillOf('[Pitch] 8 . 4 5', tape: metric).targetText,
          '8.45in/12in',
        );
        expect(
          pillOf('[Pitch] 8 . 4 5', tape: metric).rebuildsAnAnswer,
          isFalse,
        );
        expect(pillOf('[Pitch] 8 in').sourceText, '8in/12in');
        expect(pillOf('[Pitch] 8 in').targetText, '8°');
        expect(
          stateOf('[Pitch] 8 .').dependentKeys,
          isEmpty,
          reason: 'D:M:S is no pitch reading (decision tree row 260)',
        );
        expect(pillOf('[Pitch] 8 . 4 5 .').sourceText, '8°45\'00"');
        expect(pillOf('[Pitch] 8 . 4 5 .').targetText, '8.45°');
        expect(pillOf('[Slope] 0 . 6 5').sourceText, '0.65%');
        expect(pillOf('[Slope] 0 . 6 5').targetText, '65%');
        expect(pillOf('[SIN] 3 8 . 3 0').sourceText, '38.30°');
        expect(pillOf('[SIN] 3 8 . 3 0').targetText, '38°30\'00"');
        expect(pillOf('3 8 . 3 0 [SIN]').sourceText, '38.30°');
        expect(pillOf('3 8 . 3 0 [SIN]').rebuildsAnAnswer, isTrue);
        expect(stateOf('[Pitch] 1 0 0').dependentKeys, isEmpty);
        expect(
          stateOf('[Rise] 6 ft [Run] 1 2 ft [Pitch]').dependentKeys,
          isEmpty,
          reason: 'a pitch answer carries no pill (Section 8)',
        );
        expect(stateOf('[Slope] 2 . 5').dependentKeys, isEmpty);
        expect(stateOf('[Length] 2 2 ft').dependentKeys, isEmpty);
        expect(stateOf('[ACOS] 0 . 5').dependentKeys, isEmpty);
      });

      test('two Read-as pills are equal when their offer and both texts are, '
          'so the same number twice is one state, and differ when the '
          'reading does', () {
        final pill = stateOf('[Pitch] 8 . 4 5').dependentKeys.single;
        final again = stateOf('[Pitch] 8 . 4 5').dependentKeys.single;
        expect(identical(pill, again), isFalse);
        expect(pill, again);
        expect(pill.hashCode, again.hashCode);
        expect(pill, isNot(stateOf('[Pitch] 8 in').dependentKeys.single));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'taking the Read-as pill re-reads the number from its digits, and a '
        'trig answer after it is rebuilt (S91)',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorDigitPressed('.'))
          ..add(const CalculatorDigitPressed('3'))
          ..add(const CalculatorDigitPressed('0'))
          ..add(const CalculatorKeySelected('SIN'))
          ..add(const CalculatorReadAsAccepted()),
        skip: 6,
        expect: () => [
          tapeState(switch (pressed('3 8 . 3 0 [SIN]').reInput()) {
            TapeChanged(:final tape) => tape,
            final other => throw StateError('$other'),
          }),
        ],
        verify: (bloc) {
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['38°30\'00"', '0.622515'],
          );
          expect(
            (bloc.state.dependentKeys.single as CalculatorReadAsPill)
                .targetText,
            '38.30°',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the Read-as pill tapped with nothing to re-read is refused',
        build: () => bloc,
        act: (bloc) => bloc.add(const CalculatorReadAsAccepted()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToReInput),
          ),
        ],
      );
    });

    group('S1b 6/6: the strip notes', () {
      CalculatorState stateOf(String keys, {Tape tape = const Tape()}) =>
          CalculatorState(tape: pressed(keys, tape: tape));

      test('a strip note equals and hashes like another of its kind and '
          'cause, so the same note twice is one state, and never equals a '
          'note of another kind', () {
        final notes = [
          stateOf('[Pitch] 9 0').stripNote,
          stateOf('[Pitch] 0 [Rise] 1 0 ft').stripNote,
          stateOf('[Slope] 0').stripNote,
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'))
              .copyWith(
                refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
              )
              .stripNote,
        ];
        final again = [
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
          const CalculatorFlatPitchHasNoRunNote(),
          const CalculatorSlopeOutOfRangeNote(),
          const CalculatorPitchHasNoDmsNote(),
        ];
        for (var i = 0; i < notes.length; i++) {
          expect(notes[i], again[i]);
          expect(notes[i].hashCode, again[i].hashCode);
          for (var j = 0; j < again.length; j++) {
            if (j != i) expect(notes[i], isNot(again[j]));
          }
        }
        expect(
          notes.first,
          isNot(
            const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: false),
          ),
        );
      });

      test('a pitch of 90° or more, a flat pitch with a Rise alone, and a '
          'slope of 0% say why the strip is empty, and keep saying it under '
          'a second value (S89); a flat pitch with a Run answers Rise 0ft', () {
        expect(
          stateOf('[Pitch] 8 9 9').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 8 9 9').suggestions, isEmpty);
        expect(
          stateOf('[Pitch] 9 0').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 0').stripNote, isNull);
        expect(
          [for (final s in stateOf('[Pitch] 0').suggestions) s.key],
          [
            DeterministicRules.pitchDegreesKey,
            DeterministicRules.pitchRiseKey,
            DeterministicRules.pitchGradeKey,
          ],
        );
        expect(stateOf('[Pitch] 0 [Run] 1 0 ft').stripNote, isNull);
        expect(
          [
            for (final s in stateOf('[Pitch] 0 [Run] 1 0 ft').suggestions)
              '${s.key}: ${s.text}',
          ],
          ['Rise: 0ft', 'Diagonal: 10ft'],
        );
        expect(
          stateOf('[Pitch] 0 [Rise] 1 0 ft').stripNote,
          const CalculatorFlatPitchHasNoRunNote(),
        );
        expect(stateOf('[Pitch] 0 [Rise] 1 0 ft').suggestions, isEmpty);
        expect(stateOf('[Pitch] 0 [Rise] 1 0 ft').conversions, isEmpty);
        expect(
          stateOf('[Pitch] 9 5 [Diag] 2 2 ft').stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('[Pitch] 9 5 [Diag] 2 2 ft').suggestions, isEmpty);
        expect(
          stateOf('[Slope] 0').stripNote,
          const CalculatorSlopeOutOfRangeNote(),
        );
        expect(stateOf('[Pitch] 0 in').stripNote, isNull);
        expect(
          stateOf('[Pitch] 9 5 [Run] 1 0 ft').conversions,
          isEmpty,
          reason: 'a note takes the place of both rows (Section 1.8)',
        );
        expect(stateOf('[Slope] 0 [Run] 1 0 ft').conversions, isEmpty);
        expect(stateOf('[Pitch] 9 5 [Diag] 2 2 ft').conversions, isEmpty);
        expect(stateOf('[Pitch] 8 in').stripNote, isNull);
        expect(stateOf('[Pitch] 8 9').stripNote, isNull);
        expect(stateOf('[Slope] 7').stripNote, isNull);
        expect(stateOf('').stripNote, isNull);
      });

      test('a prefix trig chip its function cannot answer says so while the '
          'operand stays (Section 5.4)', () {
        expect(
          stateOf('[ACOS] 4 5').stripNote,
          const CalculatorTrigCannotAnswerNote(TrigFunction.arccosine),
        );
        expect(
          stateOf('[TAN] 9 0').stripNote,
          const CalculatorTrigCannotAnswerNote(TrigFunction.tangent),
        );
        expect(stateOf('[ACOS] 0 . 5').stripNote, isNull);
        expect(stateOf('[ACOS] 4 5').suggestions, isEmpty);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the D:M:S key on a pitch answer changes nothing and the note says '
        'so until the next key, which brings the other spellings back',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorKeySelected('Rise'))
          ..add(const CalculatorDigitPressed('6'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Run'))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorKeySelected('Pitch'))
          ..add(const CalculatorKeySelected('DMS'))
          ..add(const CalculatorKeySelected('Pitch')),
        skip: 8,
        expect: () => [
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
          ),
          tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch] [Pitch]')),
        ],
        verify: (bloc) {
          final refused = tapeState(pressed('[Rise] 6 ft [Run] 1 2 ft [Pitch]'))
              .copyWith(
                refusal: () => const TapeRefused(TapeRefusal.pitchHasNoDms),
              );
          expect(refused.stripNote, const CalculatorPitchHasNoDmsNote());
          expect(refused.suggestions, isEmpty);
          expect(bloc.state.stripNote, isNull);
          expect(bloc.state.suggestions, isNotEmpty);
        },
      );

      test('a note never shows after an error chip or inside a bracket, and '
          'a warning outranks a key that changed nothing', () {
        expect(
          CalculatorState(
            tape: pressed('7 8 lbs ÷ 1 2 ft ='),
            refusal: const TapeRefused(TapeRefusal.pitchHasNoDms),
          ).stripNote,
          isNull,
        );
        expect(
          CalculatorState(
            tape: pressed('[Pitch] 9 5'),
            refusal: const TapeRefused(TapeRefusal.pitchHasNoDms),
          ).stripNote,
          const CalculatorPitchOutOfRangeNote(isAtLeastARightAngle: true),
        );
        expect(stateOf('2 + ( 3').stripNote, isNull);
      });
    });

    group('W1 1/4: the settings arrive and the pill saves', () {
      const longTon = CalculatorPreferences(
        tonDefinition: TonDefinition.longTon,
      );
      const metric = CalculatorState(
        tape: Tape(
          preferences: CalculatorPreferences(system: MeasurementSystem.metric),
        ),
      );

      Object? written(String key) =>
          harness.authRepository.mergePreferenceCalls.single.value[key];

      blocTest<CalculatorBloc, CalculatorState>(
        'the settings that arrive re-render every result on the tape and '
        'never what was typed (rule 4.14): 44,550lbs as a ton reads 22.28 '
        'under the short ton and 19.89 under the long ton',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          for (final digit in '44550'.split('')) {
            bloc.add(CalculatorDigitPressed(digit));
          }
          bloc
            ..add(const CalculatorKeySelected('lbs'))
            ..add(const CalculatorOperatorPressed(Operator.multiply))
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorEqualsPressed())
            ..add(const CalculatorKeySelected('ton'));
          await bloc.stream.firstWhere((s) => s.valueText == '22.28 ton');
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '19.89 ton');
        },
        skip: 10,
        expect: () => [
          tapeState(
            pressed('4 4 5 5 0 lbs × 1 = ton').withPreferences(longTon),
          ),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.preferences, longTon);
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['44550lbs', '×1', '19.89 ton'],
          );
        },
      );

      const metricPreferences = CalculatorPreferences(
        system: MeasurementSystem.metric,
        densityUnit: DensityUnit.kilogramsPerCubicMetre,
      );

      void typeKeys(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'm' => const CalculatorUnitSelected(Unit.metre),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '=' => const CalculatorEqualsPressed(),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String?> chipTexts(CalculatorState state) => [
        for (final chip in state.chipsList) chip.value,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        'a mixed result follows the System of units that arrives (rule '
        '4.14; Section 6): 12 ft + 1 m = reads Calc 15ft 3-3/8in, then Calc '
        '4.66m once Metric arrives from the profile',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          typeKeys(bloc, '1 2 ft + 1 m =');
          await bloc.stream.firstWhere((s) => s.valueText == '15ft 3-3/8in');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '4.66m');
        },
        skip: 7,
        expect: () => [
          tapeState(
            pressed('1 2 ft + 1 m =').withPreferences(metricPreferences),
          ),
        ],
        verify: (bloc) =>
            expect(chipTexts(bloc.state), ['12ft', '+1m', '4.66m']),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a mixed area follows it too: 12 ft² + 1 m² = reads Calc 22.76ft², '
        'then Calc 2.11m² once Metric arrives',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          typeKeys(bloc, '1 2 ft ft + 1 m m =');
          await bloc.stream.firstWhere((s) => s.valueText == '22.76ft²');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '2.11m²');
        },
        skip: 9,
        expect: () => [
          tapeState(
            pressed('1 2 ft ft + 1 m m =').withPreferences(metricPreferences),
          ),
        ],
        verify: (bloc) => expect(chipTexts(bloc.state).last, '2.11m²'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'from Metric to Imperial the same way: 12 ft + 1 m = under Metric '
        'reads Calc 4.66m, then Calc 15ft 3-3/8in once Imperial arrives',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric'},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          typeKeys(bloc, '1 2 ft + 1 m =');
          await bloc.stream.firstWhere((s) => s.valueText == '4.66m');
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'imperial'},
            }),
          );
          await bloc.stream.firstWhere((s) => s.valueText == '15ft 3-3/8in');
        },
        skip: 8,
        expect: () => [
          tapeState(
            pressed(
              '1 2 ft + 1 m =',
              tape: const Tape(preferences: metricPreferences),
            ).withPreferences(CalculatorPreferences.defaults),
          ),
        ],
        verify: (bloc) => expect(chipTexts(bloc.state).last, '15ft 3-3/8in'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s toggle is refused on a tape that is not empty, as the '
        'toggle is: after 12 ft + 1 m = it changes nothing and saves nothing',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) {
          typeKeys(bloc, '1 2 ft + 1 m =');
          bloc.add(const CalculatorUnitSystemToggled());
        },
        skip: 7,
        expect: () => <CalculatorState>[],
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.valueText, '15ft 3-3/8in');
          expect(harness.authRepository.updateProfileCalls, isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the System of units pill re-renders at once and saves the choice '
        'to the profile, with no toast (walkthrough 22.1)',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          final echoed = harness.repository.watchPreferences().skip(1).first;
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          await rowWritten;
          expect((await echoed).system, MeasurementSystem.metric);
          await bloc.close();
        },
        expect: () => [metric],
        verify: (bloc) {
          expect(bloc.state.settingSaveFailure, isNull);
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s tap switches to the other system each time, and the '
        'echo of each save is consumed rather than applied',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          expect(
            [for (final echo in await echoes) echo.system],
            [MeasurementSystem.metric, MeasurementSystem.imperial],
          );
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two Updates of the same setting with no key between raise two toast '
        'signals, since Update clears the old one first (R2, N7)',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'shortTon',
            ),
          );
          await bloc.stream.firstWhere(
            (s) =>
                s.settingSaved != null &&
                s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
        },
        expect: () => [
          isA<CalculatorState>()
              .having((s) => s.tape.preferences, 'preferences', longTon)
              .having((s) => s.settingSaved, 'settingSaved', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaved,
            'settingSaved',
            CalculatorSetting.tonDefinition,
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences,
                'preferences',
                const CalculatorPreferences(),
              )
              .having((s) => s.settingSaved, 'settingSaved', isNull),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences,
                'preferences',
                const CalculatorPreferences(),
              )
              .having(
                (s) => s.settingSaved,
                'settingSaved',
                CalculatorSetting.tonDefinition,
              ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a failed save\'s failure is cleared by the next Update, and by the '
        'pill, once a save works (R2, N7)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
          final signedIn = harness.userWith({
            'calculator': {'system': 'metric'},
          });
          harness.signIn(signedIn);
          harness.announce(signedIn);
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          harness.authManager.setAuthResponse(succeed: false);
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
          await pumpEventQueue();
          harness.authManager.setAuthResponse();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) =>
                s.currentUnitSystem == UnitSystem.imperial &&
                s.settingSaveFailure == null,
          );
        },
        verify: (bloc) => expect(bloc.state.settingSaveFailure, isNull),
        expect: () => containsAllInOrder([
          isA<CalculatorState>()
              .having((s) => s.tape.preferences, 'preferences', longTon)
              .having((s) => s.settingSaveFailure, 'failure', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaveFailure,
            'failure',
            isA<UserNotFoundFailure>(),
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'failure',
                isA<UserNotFoundFailure>(),
              ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.tonDefinition,
                'ton',
                TonDefinition.longTon,
              )
              .having((s) => s.settingSaveFailure, 'failure', isNull)
              .having((s) => s.settingSaved, 'saved', isNull),
          isA<CalculatorState>().having(
            (s) => s.settingSaved,
            'saved',
            CalculatorSetting.tonDefinition,
          ),
          isA<CalculatorState>().having(
            (s) => s.settingSaveFailure,
            'failure',
            isA<AuthFailure>(),
          ),
          // the echo of the Update's save shows the profile as it holds it,
          // metric, and leaves the failure in place until the next save
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'failure',
                isA<AuthFailure>(),
              ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.imperial,
              )
              .having((s) => s.settingSaveFailure, 'failure', isNull),
        ]),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a save with no profile signed in keeps the choice on screen and '
        'says why it was not saved',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
        },
        expect: () => [
          metric,
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.system,
                'system',
                MeasurementSystem.metric,
              )
              .having(
                (s) => s.settingSaveFailure,
                'settingSaveFailure',
                isA<UserNotFoundFailure>(),
              ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'two taps before either is handled switch the system twice, not to '
        'the same system',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc
            ..add(const CalculatorUnitSystemToggled())
            ..add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          await echoes;
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
      );

      late Completer<void> saveGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'two quick taps while the writes are held leave nothing in flight '
        'once both saves return, so every later change from another device '
        'is shown as the profile holds it',
        build: () {
          harness.signIn(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          saveGate.complete();
          await rowsWritten;
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric', 'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'imperial', 'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'system': 'metric', 'pounds_per_ton': 2000},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
        },
        expect: () => containsAllInOrder([
          metric,
          const CalculatorState(),
          // step 5: metric and long ton from another device are shown as
          // the profile holds them (a metric profile reads density in kg/m³)
          CalculatorState(
            tape: Tape(
              preferences: metric.tape.preferences.copyWith(
                tonDefinition: TonDefinition.longTon,
                densityUnit: DensityUnit.kilogramsPerCubicMetre,
              ),
            ),
          ),
          // step 6: imperial again
          CalculatorState(
            tape: Tape(
              preferences: const CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          // step 7: metric again, nothing in flight hides it
          CalculatorState(
            tape: Tape(
              preferences: metric.tape.preferences.copyWith(
                densityUnit: DensityUnit.kilogramsPerCubicMetre,
              ),
            ),
          ),
        ]),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the echo of a save that lands after a newer choice was made does '
        'not take that choice back',
        build: () {
          harness.signIn(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          saveGate.complete();
          await rowsWritten;
          await echoes;
          await bloc.close();
        },
        expect: () => [metric, const CalculatorState()],
        verify: (bloc) {
          expect(
            harness.authRepository.mergePreferenceCalls.map(
              (call) => call.value[CalculatorPreferencesDto.systemKey],
            ),
            ['metric', 'imperial'],
          );
        },
      );

      late Completer<void> fetchGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'a System of units change made before the saved settings arrive '
        'changes only the system: the profile keeps the long ton and the '
        '1/4in step, and the screen keeps metric when they land',
        build: () {
          harness.signIn(
            harness.userWith({
              'calculator': {
                'pounds_per_ton': 2240,
                'fractional_resolution': 4,
              },
            }),
          );
          fetchGate = Completer<void>();
          harness.authRepository.getUserProfileGate = fetchGate;
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          final echoed = harness.repository.watchPreferences().firstWhere(
            (preferences) => preferences.system == MeasurementSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          fetchGate.complete();
          await rowWritten;
          await echoed;
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
                fractionResolution: FractionResolution.quarter,
              ),
            ),
          ),
        ],
        verify: (bloc) {
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
          expect(written(CalculatorPreferencesDto.poundsPerTonKey), 2240);
          expect(written(CalculatorPreferencesDto.fractionResolutionKey), 4);
          expect(bloc.state.settingSaveFailure, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a change from another device that arrives while a save is in '
        'flight shows with the in-flight choice on top, and the save\'s own '
        'echo then wins: the newest write, in the order the server took them',
        build: () {
          harness.signIn(harness.userWith({}));
          harness.announce(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowWritten = harness.authRepository.profileUpdates.first;
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          saveGate.complete();
          await rowWritten;
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.shortTon,
          );
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          metric,
        ],
        verify: (bloc) async {
          expect(written(CalculatorPreferencesDto.systemKey), 'metric');
          expect(written(CalculatorPreferencesDto.poundsPerTonKey), 2000);
          expect(
            bloc.state.tape.preferences,
            await harness.repository.watchPreferences().firstWhere(
              (preferences) => preferences.system == MeasurementSystem.metric,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'once the echo of the newest save has come, a change from another '
        'device is shown as it is: no older save is applied on top of it',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoes = harness.repository
              .watchPreferences()
              .skip(1)
              .take(2)
              .toList();
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          await rowsWritten;
          await echoes;
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          await bloc.close();
        },
        expect: () => [
          metric,
          const CalculatorState(),
          const CalculatorState(tape: Tape(preferences: longTon)),
        ],
      );

      test('a profile change after the bloc is closed reaches nothing: '
          'close() ends the subscription', () async {
        harness.signIn(harness.userWith({}));
        await bloc.close();
        harness.announce(
          harness.userWith({
            'calculator': {'pounds_per_ton': 2240},
          }),
        );
        await harness.repository.watchPreferences().firstWhere(
          (preferences) => preferences.tonDefinition == TonDefinition.longTon,
        );
        expect(bloc.isClosed, isTrue);
      });

      test('the System of units pill shows only while the tape is empty', () {
        expect(CalculatorState.initial().showsUnitsPill, isTrue);
        expect(tapeState(pressed('5')).showsUnitsPill, isFalse);
        expect(tapeState(pressed('(')).showsUnitsPill, isFalse);
        expect(tapeState(pressed('[Width]')).showsUnitsPill, isFalse);
      });
    });

    group('W1 2/4: the setting sheets', () {
      blocTest<CalculatorBloc, CalculatorState>(
        'a setting sheet opens on request, closes without a change, and '
        'Update re-renders the results, saves and signals the toast '
        '(walkthrough 22.2)',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc
            ..add(const CalculatorDigitPressed('1'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.inch))
            ..add(const CalculatorOperatorPressed(Operator.divide))
            ..add(const CalculatorDigitPressed('3'))
            ..add(const CalculatorEqualsPressed())
            ..add(
              const CalculatorSettingSheetOpened(
                CalculatorSetting.fractionResolution,
              ),
            )
            ..add(const CalculatorSettingSheetClosed())
            ..add(
              const CalculatorSettingSheetOpened(
                CalculatorSetting.fractionResolution,
              ),
            )
            ..add(
              const CalculatorSettingUpdated(
                CalculatorSetting.fractionResolution,
                'half',
              ),
            );
          await bloc.stream.firstWhere(
            (s) => s.settingSaved == CalculatorSetting.fractionResolution,
          );
        },
        skip: 5,
        expect: () => [
          tapeState(pressed('1 0 in ÷ 3 =')),
          tapeState(pressed('1 0 in ÷ 3 =')).copyWith(
            openSettingSheet: () => CalculatorSetting.fractionResolution,
          ),
          tapeState(pressed('1 0 in ÷ 3 =')),
          tapeState(pressed('1 0 in ÷ 3 =')).copyWith(
            openSettingSheet: () => CalculatorSetting.fractionResolution,
          ),
          tapeState(
            pressed('1 0 in ÷ 3 =').withPreferences(
              const CalculatorPreferences(
                fractionResolution: FractionResolution.half,
              ),
            ),
          ),
          tapeState(
            pressed('1 0 in ÷ 3 =').withPreferences(
              const CalculatorPreferences(
                fractionResolution: FractionResolution.half,
              ),
            ),
          ).copyWith(settingSaved: () => CalculatorSetting.fractionResolution),
        ],
        verify: (bloc) {
          expect(tapeState(pressed('1 0 in ÷ 3 =')).valueText, '0ft 3-5/16in');
          expect(bloc.state.valueText, '0ft 3-1/2in');
          expect(
            [for (final chip in bloc.state.chipsList) chip.value],
            ['10in', '÷3', '0ft 3-1/2in'],
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the ton, metre and density sheets each apply their option, and the '
        'next key clears the toast signal',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.metreDisplay,
              'threeDecimals',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.densityUnit,
              'kilogramsPerCubicMetre',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(const CalculatorDigitPressed('5'));
        },
        skip: 6,
        expect: () => [
          tapeState(
            pressed(
              '5',
              tape: const Tape(
                preferences: CalculatorPreferences(
                  tonDefinition: TonDefinition.longTon,
                  metreDisplay: MetreDisplay.threeDecimals,
                  densityUnit: DensityUnit.kilogramsPerCubicMetre,
                ),
              ),
            ),
          ),
        ],
        verify: (bloc) async {
          expect(bloc.state.settingSaved, isNull);
          await harness.repository.watchPreferences().firstWhere(
            (preferences) =>
                preferences ==
                const CalculatorPreferences(
                  tonDefinition: TonDefinition.longTon,
                  metreDisplay: MetreDisplay.threeDecimals,
                  densityUnit: DensityUnit.kilogramsPerCubicMetre,
                ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an Update with no profile signed in keeps the choice on screen, says '
        'why it was not saved and raises no toast',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'longTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaveFailure != null);
        },
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
          ),
          isA<CalculatorState>()
              .having(
                (s) => s.tape.preferences.tonDefinition,
                'tonDefinition',
                TonDefinition.longTon,
              )
              .having(
                (s) => s.settingSaveFailure,
                'settingSaveFailure',
                isA<UserNotFoundFailure>(),
              )
              .having((s) => s.settingSaved, 'settingSaved', isNull),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a change from another device is applied before and after an '
        'Update, and leaves the toast signal of the save alone',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.tonDefinition,
              'shortTon',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          harness.announce(
            harness.userWith({
              'calculator': {'pounds_per_ton': 2240},
            }),
          );
          await bloc.stream.firstWhere(
            (s) => s.tape.preferences.tonDefinition == TonDefinition.longTon,
          );
        },
        skip: 1,
        expect: () => [
          const CalculatorState(),
          const CalculatorState(settingSaved: CalculatorSetting.tonDefinition),
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                tonDefinition: TonDefinition.longTon,
              ),
            ),
            settingSaved: CalculatorSetting.tonDefinition,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s tap switches to the other system, and the sheet\'s '
        'close after Update keeps the toast signal',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          bloc.add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.imperial,
          );
          bloc.add(
            const CalculatorSettingUpdated(
              CalculatorSetting.metreDisplay,
              'oneDecimal',
            ),
          );
          await bloc.stream.firstWhere((s) => s.settingSaved != null);
          bloc.add(const CalculatorSettingSheetClosed());
        },
        verify: (bloc) {
          expect(bloc.state.currentUnitSystem, UnitSystem.imperial);
          expect(bloc.state.settingSaved, CalculatorSetting.metreDisplay);
          expect(
            bloc.state.tape.preferences.metreDisplay,
            MetreDisplay.oneDecimal,
          );
        },
      );

      late Completer<void> saveGate;

      blocTest<CalculatorBloc, CalculatorState>(
        'the pill\'s save landing after an Update leaves the toast signal '
        'alone: only a key clears it',
        build: () {
          harness.signIn(harness.userWith({}));
          harness.announce(harness.userWith({}));
          saveGate = Completer<void>();
          harness.authRepository.updateUserProfileGate = saveGate;
          return bloc;
        },
        act: (bloc) async {
          final rowsWritten = harness.authRepository.profileUpdates
              .take(2)
              .toList();
          final echoed = harness.repository.watchPreferences().firstWhere(
            (preferences) => preferences.system == MeasurementSystem.metric,
          );
          bloc
            ..add(
              const CalculatorSettingUpdated(
                CalculatorSetting.tonDefinition,
                'longTon',
              ),
            )
            ..add(const CalculatorUnitSystemToggled());
          await bloc.stream.firstWhere(
            (s) => s.currentUnitSystem == UnitSystem.metric,
          );
          final toastRaised = bloc.stream.firstWhere(
            (s) => s.settingSaved != null,
          );
          saveGate.complete();
          await rowsWritten;
          await echoed;
          await toastRaised;
          await bloc.close();
        },
        skip: 2,
        expect: () => [
          const CalculatorState(
            tape: Tape(
              preferences: CalculatorPreferences(
                system: MeasurementSystem.metric,
                tonDefinition: TonDefinition.longTon,
              ),
            ),
            settingSaved: CalculatorSetting.tonDefinition,
          ),
        ],
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a sheet opening and closing keeps the Alert of the last key: = '
        'with nothing typed is still refused under the sheet and after it',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(const CalculatorSettingSheetClosed()),
        expect: () => [
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
            openSettingSheet: CalculatorSetting.fractionResolution,
          ),
          const CalculatorState(
            refusal: TapeRefused(TapeRefusal.nothingToCompute),
          ),
        ],
      );

      test('Update with a new choice and the pill keep the Alert and the save '
          'signal; only the next keypad key clears them (decision tree row '
          '208)', () async {
        harness.signIn(harness.userWith({}));
        const refused = TapeRefused(TapeRefusal.nothingToCompute);
        bloc
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(
            const CalculatorSettingUpdated(
              CalculatorSetting.fractionResolution,
              'half',
            ),
          );
        final saved = await bloc.stream.firstWhere(
          (state) => state.settingSaved != null,
        );
        expect(saved.refusal, refused);

        bloc.add(const CalculatorUnitSystemToggled());
        final toggled = await bloc.stream.firstWhere(
          (state) => state.tape.preferences.system == MeasurementSystem.metric,
        );
        expect(toggled.refusal, refused);
        expect(toggled.settingSaved, CalculatorSetting.fractionResolution);

        bloc.add(const CalculatorDigitPressed('1'));
        final typed = await bloc.stream.firstWhere(
          (state) => state.tape.chips.isNotEmpty,
        );
        expect(typed.refusal, isNull);
        expect(typed.settingSaved, isNull);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'Update on the choice already in force closes the sheet with no '
        'save and no toast',
        build: () {
          harness.signIn(harness.userWith({}));
          return bloc;
        },
        act: (bloc) => bloc
          ..add(
            const CalculatorSettingSheetOpened(
              CalculatorSetting.fractionResolution,
            ),
          )
          ..add(
            const CalculatorSettingUpdated(
              CalculatorSetting.fractionResolution,
              'sixteenth',
            ),
          ),
        expect: () => [
          const CalculatorState(
            openSettingSheet: CalculatorSetting.fractionResolution,
          ),
          const CalculatorState(),
        ],
        verify: (bloc) {
          expect(harness.authRepository.mergePreferenceCalls, isEmpty);
          expect(bloc.state.settingSaved, isNull);
        },
      );

      test('a sheet names its options by the setting\'s values and applies '
          'one by its id', () {
        expect(CalculatorSetting.fractionResolution.optionIds, [
          'half',
          'quarter',
          'eighth',
          'sixteenth',
          'thirtySecond',
          'sixtyFourth',
        ]);
        expect(CalculatorSetting.tonDefinition.optionIds, [
          'shortTon',
          'longTon',
        ]);
        expect(CalculatorSetting.metreDisplay.optionIds, [
          'oneDecimal',
          'twoDecimals',
          'threeDecimals',
        ]);
        expect(CalculatorSetting.densityUnit.optionIds, [
          'poundsPerCubicYard',
          'poundsPerCubicFoot',
          'tonsPerCubicYard',
          'kilogramsPerCubicMetre',
        ]);
        for (final setting in CalculatorSetting.values) {
          expect(
            setting.optionIds,
            contains(setting.selectedOptionId(CalculatorPreferences.defaults)),
          );
          for (final id in setting.optionIds) {
            expect(
              setting.selectedOptionId(
                setting.applied(CalculatorPreferences.defaults, id),
              ),
              id,
            );
          }
        }
        expect(
          () => CalculatorSetting.tonDefinition.applied(
            CalculatorPreferences.defaults,
            'stone',
          ),
          throwsArgumentError,
        );
      });
    });

    group('G2 (CA-1073): the lower rungs of the ladder as the state reads '
        'them (rule 4.4; terms 2.11 and 2.12; Section 1.2)', () {
      test('the strip shows its placeholder on an empty tape and under a '
          'bare number, and not while a value has its conversions, a note '
          'takes the strip or an error silences it (row 410)', () {
        expect(const CalculatorState().showsStripPlaceholder, isTrue);
        expect(
          CalculatorState(tape: pressed('7 8')).showsStripPlaceholder,
          isTrue,
        );
        expect(
          CalculatorState(
            tape: pressed('[Length] 2 2 ft'),
          ).showsStripPlaceholder,
          isFalse,
        );
        final noted = CalculatorState(tape: pressed('[Pitch] 9 5'));
        expect(noted.stripNote, isNotNull);
        expect(noted.showsStripPlaceholder, isFalse);
        expect(
          CalculatorState(
            tape: pressed('7 8 lbs ÷ 1 2 ft ='),
          ).showsStripPlaceholder,
          isFalse,
        );
      });

      test('row 2 yields to the pills: while the Read-as pill or a count\'s '
          'size pill shows under the value, and not before (rows 355 and '
          '455)', () {
        expect(
          CalculatorState(
            tape: pressed('[Length] 2 2 ft'),
          ).conversionsRowYields,
          isFalse,
        );
        final readAs = CalculatorState(tape: pressed('[Pitch] 8 . 4 5'));
        expect(readAs.dependentKeys.single, isA<CalculatorReadAsPill>());
        expect(readAs.conversionsRowYields, isTrue);

        final area = pressed('1 8 0 ft ft');
        final counted = CalculatorState(
          tape: area,
          stores: storesOf(tapeState(area)),
        );
        final landed = counted.copyWith(
          tape: switch (counted.tape.landAnswer(
            Trade.drywall.resultKey,
            counted.materialCounts.first.value,
            size: counted.materialCounts.first.size,
          )) {
            TapeChanged(:final tape) => tape,
            _ => throw StateError('the count did not land'),
          },
        );
        expect(landed.dependentKeys.single, isA<CalculatorStoredSizePill>());
        expect(landed.conversionsRowYields, isTrue);
      });
    });

    group('G2 (CA-1073): rung 5 after the product decision of 6 December '
        '2026, items 2 and 3', () {
      const metric = CalculatorPreferences(system: MeasurementSystem.metric);
      const box = '[Width] 3 0 ft [Length] 4 ft [Height] 4 in';

      List<String> rowTwo(CalculatorState state) => [
        for (final conversion in state.conversions) conversion.text,
      ];

      blocTest<CalculatorBloc, CalculatorState>(
        '= on Width 30ft, Length 4ft, Height 4in lands Volume 1.48yd³, the '
        'feet on row 2 with the rest of the volume list, while the offer '
        'before it still read 40ft³ (S383; row 338)',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) {
          final offer = bloc.state.suggestions.first;
          expect(
            (offer.key, offer.text),
            (DeterministicRules.volumeKey, '40ft³'),
          );
          bloc.add(const CalculatorEqualsPressed());
        },
        verify: (bloc) {
          expect(bloc.state.labelKeyId, DeterministicRules.volumeKey);
          expect(bloc.state.valueText, '1.48yd³');
          expect(rowTwo(bloc.state), ['40ft³', '1.13m³', '480bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting the Volume chip lands the same 1.48yd³ as =, and a second '
        '= changes nothing',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) => bloc
          ..add(CalculatorSuggestionAccepted(bloc.state.suggestions.first))
          ..add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '1.48yd³');
          expect(bloc.state.tape.chips.whereType<ResultChip>(), hasLength(1));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'under 27ft³ the box stays in feet with yd³ on row 2: Length 3ft, '
        'Width 3ft, Height 2ft lands 18ft³ (S383)',
        build: () => bloc,
        seed: () =>
            tapeState(pressed('[Length] 3 ft [Width] 3 ft [Height] 2 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '18ft³');
          expect(rowTwo(bloc.state), ['0.67yd³', '0.51m³', '216bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'under Metric the same box lands in feet, as it did before',
        build: () => bloc,
        seed: () =>
            tapeState(pressed(box, tape: const Tape(preferences: metric))),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) => expect(bloc.state.valueText, '40ft³'),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ right after the landed volume takes it off, and = lands it again '
        'in yd³',
        build: () => bloc,
        seed: () => tapeState(pressed(box)),
        act: (bloc) => bloc
          ..add(const CalculatorEqualsPressed())
          ..add(const CalculatorControlActioned(ControlAction.delete))
          ..add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '1.48yd³');
          expect(bloc.state.tape.chips.whereType<ResultChip>(), hasLength(1));
        },
      );

      for (final (width, text) in const [('3', '4ft³'), ('9 0', '4.44yd³')]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'a side reopened under the landed 1.48yd³ makes the volume again by '
          'the same rule (rule 4.8): Width ${width.replaceAll(' ', '')}ft '
          'makes $text',
          build: () => bloc,
          seed: () => tapeState(pressed(box)),
          act: (bloc) {
            bloc
              ..add(const CalculatorEqualsPressed())
              ..add(const CalculatorChipTapped(0));
            for (final key in ['⌫', '⌫', '⌫', ...width.split(' ')]) {
              bloc.add(
                key == '⌫'
                    ? const CalculatorControlActioned(ControlAction.delete)
                    : CalculatorDigitPressed(key),
              );
            }
            bloc
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorEqualsPressed());
          },
          verify: (bloc) {
            final volume = bloc.state.tape.chips.whereType<ResultChip>().last;
            expect(volume.key, DeterministicRules.volumeKey);
            expect(bloc.state.tape.formatter.format(volume.value), text);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a Calc follows the rule too: 50 Feet Feet × 9 Feet = is Calc '
        '450ft³ shown as 16.67yd³, with 450ft³ on row 2 (decision tree row '
        '589 Case 4, updated 11 December 2026)',
        build: () => bloc,
        seed: () => tapeState(pressed('5 0 ft ft × 9 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '16.67yd³');
          expect(rowTwo(bloc.state), ['450ft³', '12.74m³', '5,400bf']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a Calc under 27ft³ stays in feet: 2 Feet Feet × 13 Feet = is 26ft³ '
        'with 0.96yd³ on row 2, and under Metric 450ft³ stays in feet',
        build: () => bloc,
        seed: () => tapeState(pressed('2 ft ft × 1 3 ft')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.valueText, '26ft³');
          expect(rowTwo(bloc.state).first, '0.96yd³');
          expect(
            tapeState(
              pressed(
                '5 0 ft ft × 9 ft =',
                tape: const Tape(preferences: metric),
              ),
            ).valueText,
            '450ft³',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a small volume after a large Calc never reads 0yd³: 50 Feet Feet × 9 '
        'Feet = ÷ 4500 = is Calc 0.1ft³ (rule 4.15; R2, review of 16 '
        'December)',
        build: () => bloc,
        seed: () => tapeState(pressed('5 0 ft ft × 9 ft = ÷ 4 5 0 0')),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Tape.calcKey);
          expect(bloc.state.valueText, '0.1ft³');
        },
      );

      test('1000 Millimeter × 1000 Millimeter = under Imperial offers '
          '10.76ft², 1.2yd² and 1m² on row 2, no in² (CA-1073, item 3; R2, '
          'review of 16 December)', () {
        expect(rowTwo(tapeState(pressed('1 0 0 0 mm × 1 0 0 0 mm ='))), [
          '10.76ft²',
          '1.2yd²',
          '1m²',
        ]);
      });

      test('4.2m × 3.6m = under Imperial is 15.12m² with 162.75ft² and '
          '18.08yd² on row 2, no in² (and no acre, under 0.005 acre); under Metric the list keeps '
          'in² (S349)', () {
        final imperial = tapeState(pressed('4 . 2 m × 3 . 6 m ='));
        expect(imperial.valueText, '15.12m²');
        expect(rowTwo(imperial), ['162.75ft²', '18.08yd²']);

        final metricArea = tapeState(
          pressed('4 . 2 m × 3 . 6 m =', tape: const Tape(preferences: metric)),
        );
        expect(rowTwo(metricArea), ['162.75ft²', '18.08yd²', '23,436.05in²']);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a tap on 162.75ft² converts 15.12m² in place, and row 2 then lists '
        'the feet answer\'s own conversions (S349)',
        build: () => bloc,
        seed: () => tapeState(pressed('4 . 2 m × 3 . 6 m =')),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(bloc.state.conversions.first),
        ),
        verify: (bloc) {
          expect(bloc.state.valueText, '162.75ft²');
          expect(rowTwo(bloc.state), ['18.08yd²', '23,436.05in²', '15.12m²']);
        },
      );
    });

    group('T2a 1/2: the tiles of the detail panel (Section 1.4)', () {
      CalculatorState stateOf(String keys) =>
          CalculatorState(tape: pressed(keys));

      List<String> tiles(CalculatorState state) => [
        for (final dimension in state.dimensions)
          '${dimension.key}: ${dimension.text}',
      ];

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'two named sides give a tile for every value they work out',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Height] 9 ft'),
        skip: 6,
        expect: () => [tapeState(pressed('[Length] 2 0 ft [Height] 9 ft'))],
        verify: (bloc) {
          expect(tiles(bloc.state), [
            'Area: 180ft²',
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
          expect([
            for (final dimension in bloc.state.dimensions) dimension.kind,
          ], everyElement(CalculatorSuggestionKind.answer));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an accepted answer leaves the tiles: after Area 180ft² they read '
        'Diagonal 21.93ft and Perimeter 58ft (walkthrough 11.3, decision '
        'tree row 224)',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          expect(bloc.state.valueText, '180ft²');
          expect(tiles(bloc.state), ['Diagonal: 21.93ft', 'Perimeter: 58ft']);
        },
      );

      test('one named value gives the tiles of its shape (walkthrough '
          '18.1: Radius 6ft)', () {
        expect(tiles(stateOf('[Radius] 6 ft')), [
          'Diameter: 12ft',
          'Circle area: 113.1ft²',
          'Circumference: 37.7ft',
        ]);
      });

      test('the tiles are the tape\'s: they stay while Calc takes row 1 of '
          'the strip', () {
        final chained = stateOf('[Length] 2 0 ft [Height] 9 ft × 2');
        expect(
          [for (final suggestion in chained.suggestions) suggestion.kind],
          [CalculatorSuggestionKind.runningTotal],
        );
        expect(tiles(chained), [
          'Area: 180ft²',
          'Diagonal: 21.93ft',
          'Perimeter: 58ft',
        ]);
      });

      test('a tape with no named value has no tile', () {
        expect(CalculatorState.initial().dimensions, isEmpty);
        expect(stateOf('1 2 ft').dimensions, isEmpty);
        expect(stateOf('[Length] 2 0 ft').dimensions, isEmpty);
      });
    });

    group('S2a 1/2 (CA-1090): the sheet counts on the strip (rule 4.4; '
        'Section 9), with the store\'s answer in the state', () {
      /// Row 1 as the page writes it: the chip's name, its value and, for a
      /// count, the size it assumed.
      List<String> rowOne(CalculatorState state) => [
        for (final chip in state.suggestions)
          '${chip.key}: ${chip.text}'
              '${chip.basis == null ? '' : ' (${chip.basis})'}',
      ];

      const appendixB = [
        'Drywall: 5.63 (48in x 96in)',
        'Drywall: 5.00 (48in x 108in)',
        'Drywall: 4.50 (48in x 120in)',
      ];

      /// The state after [keys], with the store's answer for the area on
      /// the display, as the watch of 2/2 leaves it.
      CalculatorState withCounts(String keys, {Tape tape = const Tape()}) {
        final state = CalculatorState(tape: pressed(keys, tape: tape));
        return state.copyWith(stores: storesOf(state));
      }

      /// Length 20ft and Height 9ft with Area accepted from the strip.
      Tape areaAccepted() {
        final typed = pressed('[Length] 2 0 ft [Height] 9 ft');
        final area = CalculatorState(tape: typed).suggestions.first;
        return (typed.landAnswer(area.key!, area.value) as TapeChanged).tape;
      }

      test('after Area is accepted row 1 leads with the counts in the '
          'store\'s order, the rule answers behind them, and the equals key '
          'reads = (rule 4.4 rung 2a; walkthrough 11.1; rows 216, 218)', () {
        final state = withCounts('', tape: areaAccepted());
        expect(state.labelKeyId, DeterministicRules.areaKey);
        expect(rowOne(state), [
          ...appendixB,
          'Diagonal: 21.93ft',
          'Perimeter: 58ft',
        ]);
        expect([
          for (final chip in state.suggestions.take(3)) chip.kind,
        ], everyElement(CalculatorSuggestionKind.materialCount));
        expect([
          for (final chip in state.suggestions.take(3)) chip.count,
        ], sheetCountsOf(state));
        expect(state.equalsKeyId, isNull);
        expect(state.equalsLands, isNull);
      });

      test('a typed area is as good as a computed one: 180 ft ft leads with '
          'the counts, its conversions on row 2, and the equals key reads '
          'Drywall (rule 4.4 rung 5; walkthrough 15.2; row 218 case 2)', () {
        final state = withCounts('1 8 0 ft ft');
        expect(state.valueText, '180ft²');
        expect(rowOne(state), appendixB);
        expect(
          [for (final chip in state.conversions) chip.text],
          ['20yd²', '25,920in²', '16.72m²'],
        );
        expect(state.equalsKeyId, Trade.drywall.offerKey);
        expect(state.equalsLands, state.suggestions.first);
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'accepting a count lands it under Number of sheets, and the other '
        'sizes stay on the strip (row 218; Section 9)',
        build: () => bloc,
        seed: () => withCounts('', tape: areaAccepted()),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(bloc.state.suggestions.first),
        ),
        verify: (bloc) {
          final state = bloc.state;
          expect(state.labelKeyId, Trade.drywall.resultKey);
          expect(state.valueText, '5.63');
          expect(
            state.tape.chips.last,
            ResultChip(
              key: Trade.drywall.resultKey,
              value: state.materialCounts.first.value,
              size: state.materialCounts.first.size,
            ),
            reason: 'the count lands with the size it was made at (rule 4.7)',
          );
          expect(rowOne(state), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
          expect(state.equalsKeyId, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '= on a typed area lands the leading count, as it lands any leading '
        'suggestion (term 2.15)',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) => bloc.add(const CalculatorEqualsPressed()),
        verify: (bloc) {
          expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
          expect(bloc.state.valueText, '5.63');
          expect(rowOne(bloc.state), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a count chip with no count behind it changes nothing, as an answer '
        'with no key does',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) => bloc.add(
          CalculatorSuggestionAccepted(
            CalculatorSuggestion(
              key: Trade.drywall.offerKey,
              value: bloc.state.suggestions.first.value,
              kind: CalculatorSuggestionKind.materialCount,
              text: '5.63',
            ),
          ),
        ),
        expect: () => <CalculatorState>[],
      );

      test('under Metric the counts follow the metric seeds, each size in '
          'millimetres (row 214; S24)', () {
        const metric = Tape(
          preferences: CalculatorPreferences(system: MeasurementSystem.metric),
        );
        // 180ft² ÷ (1.2m × 3m) is 4.6451; a seed keeps each side exact
        // (CA-1466), so the third count reads 4.65.
        expect(rowOne(withCounts('1 8 0 ft ft', tape: metric)), [
          'Drywall: 5.81 (1200mm x 2400mm)',
          'Drywall: 5.16 (1200mm x 2700mm)',
          'Drywall: 4.65 (1200mm x 3000mm)',
        ]);
      });

      test('the other sizes stay on offer while a chip before the count is '
          'reopened: the count on the tape names the area (row 219)', () {
        final landed = withCounts('', tape: areaAccepted());
        final count = landed.suggestions.first.count!;
        final counted =
            (landed.tape.landAnswer(
                      count.trade.resultKey,
                      count.value,
                      size: count.size,
                    )
                    as TapeChanged)
                .tape;
        final reopened = landed.copyWith(
          tape: (counted.tapChip(0) as TapeChanged).tape,
        );
        expect(reopened.tape.editing!.index, 0);
        expect(reopened.areaForCounts, landed.areaForCounts);
        expect(rowOne(reopened).take(2), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
      });

      test('no area on the display, no counts: a length alone (rung 3), a '
          'Calc that is an area (rung 4: its cost and conversions), a '
          'function key after the Area (rung 6), and a number under an '
          'operator', () {
        for (final keys in [
          '[Length] 2 0 ft',
          '1 2 ft × 5 ft =',
          '[Length] 2 0 ft [Height] 9 ft = [Length]',
          '1 8 0 ft ft × 2',
          '',
        ]) {
          expect(
            CalculatorState(tape: pressed(keys)).areaForCounts,
            isNull,
            reason: keys,
          );
        }
        expect(
          countOffers(
            CalculatorState(
              tape: pressed('[Length] 2 0 ft [Height] 9 ft = [Length]'),
            ),
          ),
          isEmpty,
        );
      });

      test('a silent strip keeps the table under it: an area typed in an '
          'open bracket, or in a chain that cannot be computed, shows no '
          'chip on row 1 and every stored size in the table (Section 1.4)', () {
        for (final keys in ['( 1 8 0 ft ft', '5 lbs + 1 8 0 ft ft']) {
          final silent = withCounts(keys);

          expect(silent.suggestions, isEmpty, reason: keys);
          expect(silent.areaForCounts, isNotNull, reason: keys);
          expect(silent.sizeTable!.rows, hasLength(3), reason: keys);
        }
      });

      test('the counts are always those of the area on the display: the '
          'ladder counts it over the stores in the state, so another area '
          'is counted at once and no count of an area that left can show; '
          'with no stores yet there is nothing to offer', () {
        final onScreen = CalculatorState(tape: pressed('1 8 0 ft ft'));
        final another = CalculatorState(tape: pressed('4 1 0 ft ft'));

        expect(countOffers(onScreen), isEmpty);
        expect(
          rowOne(onScreen.copyWith(stores: storesOf(onScreen))),
          appendixB,
        );
        expect(rowOne(another.copyWith(stores: storesOf(onScreen))), [
          'Drywall: 12.81 (48in x 96in)',
          'Drywall: 11.39 (48in x 108in)',
          'Drywall: 10.25 (48in x 120in)',
        ]);
      });

      /// [state] with the count at [index] of row 1 accepted; the store's
      /// answer stays in the state, as it does until the watch brings the
      /// next one.
      CalculatorState accepting(CalculatorState state, int index) {
        final count = state.suggestions[index].count!;
        return state.copyWith(
          tape:
              (state.tape.landAnswer(
                        count.trade.resultKey,
                        count.value,
                        size: count.size,
                      )
                      as TapeChanged)
                  .tape,
        );
      }

      test('an accepted count carries the stored size it was made at as a '
          'pill, Sheet size: 48in x 96in, and the next count accepted '
          'carries its own (rule 4.7; rows 217, 218)', () {
        final first = accepting(withCounts('1 8 0 ft ft'), 0);
        final second = accepting(first, 0);

        expect(first.dependentKeys, const [
          CalculatorStoredSizePill(
            id: DependentKeyId.sheetSize,
            sizeText: '48in x 96in',
            editorFields: ['48Inch', '96Inch'],
          ),
        ]);
        expect(second.dependentKeys, const [
          CalculatorStoredSizePill(
            id: DependentKeyId.sheetSize,
            sizeText: '48in x 108in',
            editorFields: ['48Inch', '108Inch'],
          ),
        ]);
      });

      test('the pill belongs to the count on the display: none before a '
          'count is accepted, none once a key puts another chip there or a '
          'tap reopens one, none under a count that names no size, and a '
          'masonry count carries its Piece size', () {
        final offered = withCounts('1 8 0 ft ft');
        final counted = accepting(offered, 0);
        final unnamed = offered.suggestions.first.count!;
        final piece = PieceSize(
          width: const Length(8 * Length.ticksPerInch, unit: Unit.inch),
          height: const Length(16 * Length.ticksPerInch, unit: Unit.inch),
        );

        expect(offered.dependentKeys, isEmpty);
        expect(
          counted
              .copyWith(tape: pressed('[Length]', tape: counted.tape))
              .dependentKeys,
          isEmpty,
        );
        expect(
          counted
              .copyWith(tape: (counted.tape.tapChip(0) as TapeChanged).tape)
              .dependentKeys,
          isEmpty,
          reason: 'the display reads the reopened area, not the count',
        );
        expect(
          tapeState(
            (offered.tape.landAnswer(Trade.drywall.resultKey, unnamed.value)
                    as TapeChanged)
                .tape,
          ).dependentKeys,
          isEmpty,
        );
        expect(
          tapeState(
            (offered.tape.landAnswer(
                      Trade.masonry.resultKey,
                      unnamed.value,
                      size: piece,
                    )
                    as TapeChanged)
                .tape,
          ).dependentKeys,
          const [
            CalculatorStoredSizePill(
              id: DependentKeyId.pieceSize,
              sizeText: '8in x 16in',
              editorFields: ['8Inch', '16Inch'],
            ),
          ],
        );
      });

      test('Drywal names the area on the tape Drywall covered area: an '
          'accepted Area in place with the counts left as they were, a '
          'typed area as a new chip, a Calc area counted from then on; on a '
          'tape with no area the key opens its chip as before (walkthrough '
          '19.1, step 9; Section 9)', () {
        final accepted = withCounts('[Length] 2 0 ft [Height] 9 ft');
        final area = accepted.copyWith(
          tape:
              (accepted.tape.landAnswer(
                        DeterministicRules.areaKey,
                        accepted.suggestions.first.value,
                      )
                      as TapeChanged)
                  .tape,
        );
        final named = area.copyWith(tape: pressed('[Drywal]', tape: area.tape));
        final typed = withCounts('1 8 0 ft ft [Drywal]');
        final calc = withCounts('1 2 ft × 1 5 ft = [Drywal]');
        final nothing = CalculatorState(
          tape: pressed('[Length] 3 ft [Drywal]'),
        );

        expect(named.labelKeyId, Trade.drywall.coveredAreaKey);
        expect(named.valueText, '180ft²');
        expect(rowOne(named), rowOne(area));
        expect(rowOne(named).take(3), appendixB);
        expect(typed.labelKeyId, Trade.drywall.coveredAreaKey);
        expect(typed.tape.chips, hasLength(2));
        expect(rowOne(typed), appendixB);
        expect(rowOne(calc), appendixB);
        expect(nothing.labelKeyId, 'Drywal');
        expect(nothing.tape.chips, hasLength(2));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'the Drywal key on the page\'s bloc names the Area and keeps the '
        'tape: nothing is banked, and the store is still watched for the '
        'named area',
        build: () => bloc,
        act: (bloc) async {
          bloc
            ..add(const CalculatorKeySelected('Length'))
            ..add(const CalculatorDigitPressed('2'))
            ..add(const CalculatorDigitPressed('0'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorKeySelected('Height'))
            ..add(const CalculatorDigitPressed('9'))
            ..add(const CalculatorUnitSelected(Unit.foot))
            ..add(const CalculatorEqualsPressed());
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final named = bloc.stream.firstWhere(
            (state) => state.labelKeyId == Trade.drywall.coveredAreaKey,
          );
          bloc.add(const CalculatorKeySelected('Drywal'));
          await named;
        },
        verify: (bloc) {
          expect(
            bloc.state.tape,
            pressed('[Length] 2 0 ft [Height] 9 ft = [Drywal]'),
          );
          expect(rowOne(bloc.state).take(3), appendixB);
          expect(bloc.state.bankedTape, isNull);
          expect(
            history.tapes.values.single,
            pressed('[Length] 2 0 ft [Height] 9 ft = [Drywal]'),
            reason: 'banked once, whole, when the calculator is left',
          );
        },
      );

      group('CA-1478: the Drywal key says why it cannot count (Section '
          '21.3, "Keys that must also answer"; Section 1.4, "A store may be '
          'empty")', () {
        const wallThenEquals = [
          CalculatorKeySelected('Length'),
          CalculatorDigitPressed('2'),
          CalculatorDigitPressed('0'),
          CalculatorUnitSelected(Unit.foot),
          CalculatorKeySelected('Height'),
          CalculatorDigitPressed('9'),
          CalculatorUnitSelected(Unit.foot),
          CalculatorEqualsPressed(),
        ];

        Future<void> deleteEverySheetSize() async {
          final sheets = await stores
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .first;
          for (final sheet in sheets) {
            await stores.deleteSize(sheet);
          }
        }

        void press(CalculatorBloc bloc, String keys) {
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'm' => const CalculatorUnitSelected(Unit.metre),
              '×' => const CalculatorOperatorPressed(Operator.multiply),
              '+' => const CalculatorOperatorPressed(Operator.add),
              '=' => const CalculatorEqualsPressed(),
              'C' => const CalculatorControlActioned(ControlAction.clearAll),
              _ when key.startsWith('[') => CalculatorKeySelected(
                key.substring(1, key.length - 1),
              ),
              _ => CalculatorDigitPressed(key),
            });
          }
        }

        bool namedOrTold(CalculatorState state) =>
            state.labelKeyId == Trade.drywall.coveredAreaKey ||
            state.toast != null;

        bool storesAnswered(CalculatorState state) =>
            state.stores.masonrySizes.isNotEmpty;

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 20 Feet, Height 9 Feet, =, then Drywal with no sheet size '
          'saved shows "No sheet sizes", and the Area keeps its name '
          '(acceptance criterion 2; row 411)',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            wallThenEquals.forEach(bloc.add);
            await bloc.stream.firstWhere(
              (state) => state.stores.masonrySizes.isNotEmpty,
            );
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc.add(const CalculatorKeySelected('Drywal'));
            await told;
          },
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorNoSizesToast(Trade.drywall),
            );
            expect(bloc.state.toastsRaised, 1);
            expect(
              [
                for (final chip in bloc.state.chipsList)
                  '${chip.label}${chip.value}',
              ],
              ['Length20ft', 'Height9ft', 'Area180ft²'],
              reason: 'the tape is as = left it',
            );
            expect(bloc.state.labelKeyId, DeterministicRules.areaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a store that holds sizes raises no Alert: Drywal on a typed area '
          'names it, pressed straight after the area too',
          build: () => bloc,
          act: (bloc) async {
            final named = bloc.stream.firstWhere(
              (state) => state.labelKeyId == Trade.drywall.coveredAreaKey,
            );
            bloc
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorKeySelected('Drywal'));
            await named;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 0 0 ft ft [Drywal]'));
          },
        );

        for (final (how, keys) in const [
          ('two sides', '[Length] 2 0 ft [Height] 9 ft'),
          ('a Calc that is an area', '1 2 ft × 1 5 ft ='),
          ('a typed area, pressed straight after it', '1 0 0 ft ft'),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            'with every sheet size deleted, Drywal on $how is refused with '
            '"No sheet sizes", watch or no watch: the store has answered '
            'empty, and the tape does not change',
            build: () => bloc,
            act: (bloc) async {
              await deleteEverySheetSize();
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '$keys [Drywal]');
              await told;
            },
            verify: (bloc) {
              expect(
                bloc.state.toast,
                const CalculatorNoSizesToast(Trade.drywall),
              );
              expect(bloc.state.tape, pressed(keys));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '1 0 0 Feet Feet, Drywal, then + 5 at once: Drywal names the area '
          'before + and 5 reach the tape, as when the keys are pressed one '
          'by one; + carries the covered area forward (rule 4.9)',
          build: () => bloc,
          act: (bloc) async {
            final typed = bloc.stream.firstWhere(
              (state) => state.valueText == '5',
            );
            press(bloc, '1 0 0 ft ft [Drywal] + 5');
            await typed;
          },
          verify: (bloc) {
            expect(history.tapes['session-1'], pressed('1 0 0 ft ft [Drywal]'));
            expect(
              bloc.state.tape,
              carriedForward('1 0 0 ft ft [Drywal]', '+ 5'),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, Drywal pressed before the store '
          'has answered is not refused: a store that has not answered is '
          'not called empty, and the area is named',
          setUp: () async {
            await deleteEverySheetSize();
            stores.gate = Completer();
          },
          build: () => Modular.get<CalculatorBloc>(),
          act: (bloc) async {
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '1 0 0 ft ft [Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 0 0 ft ft [Drywal]'));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, once the store has answered '
          'empty Drywal is refused with "No sheet sizes"',
          setUp: () async {
            await deleteEverySheetSize();
            stores.gate = Completer();
          },
          build: () => Modular.get<CalculatorBloc>(),
          act: (bloc) async {
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 0 ft ft');
            final gate = stores.gate;
            expect(gate, isNotNull);
            gate!.complete();
            await answered;
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(
              bloc.state.toast,
              const CalculatorNoSizesToast(Trade.drywall),
            );
            expect(bloc.state.tape, pressed('1 0 0 ft ft'));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every Imperial sheet size deleted, the store is watched '
          'again under Metric: Drywal on a metric area is not refused, '
          'since the Metric store holds its sizes',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
            press(bloc, '1 0 m m');
            await answered;
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.labelKeyId, Trade.drywall.coveredAreaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every Imperial sheet size deleted, Drywal pressed under '
          'Metric before the Metric store has answered is not refused: the '
          'Imperial answer does not stand for the Metric store',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 ft ft');
            await answered;
            final cleared = bloc.stream.firstWhere(
              (state) => state.tape.isEmpty,
            );
            press(bloc, 'C');
            await cleared;
            stores.gate = Completer();
            final done = bloc.stream.firstWhere(namedOrTold);
            bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
            press(bloc, '1 0 m m [Drywal]');
            await done;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.labelKeyId, Trade.drywall.coveredAreaKey);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with every sheet size deleted, a store that then cannot be read '
          'keeps its last answer: Drywal is still refused with "No sheet '
          'sizes", and the error is not thrown',
          build: () => bloc,
          act: (bloc) async {
            await deleteEverySheetSize();
            final answered = bloc.stream.firstWhere(storesAnswered);
            press(bloc, '1 0 0 ft ft');
            await answered;
            stores.failWatches(StateError('the store could not be read'));
            final done = bloc.stream.firstWhere(namedOrTold);
            press(bloc, '[Drywal]');
            await done;
          },
          errors: () => isEmpty,
          verify: (bloc) => expect(
            bloc.state.toast,
            const CalculatorNoSizesToast(Trade.drywall),
          ),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          '( 0 Feet − 12 Feet ) × 10 Feet = then Drywal is refused with '
          '"Area must be more than zero": the display keeps the area and '
          'the chip stays Calc (row 457)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc
              ..add(const CalculatorControlActioned(ControlAction.paren))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorOperatorPressed(Operator.subtract))
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('2'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorControlActioned(ControlAction.paren))
              ..add(const CalculatorOperatorPressed(Operator.multiply))
              ..add(const CalculatorDigitPressed('1'))
              ..add(const CalculatorDigitPressed('0'))
              ..add(const CalculatorUnitSelected(Unit.foot))
              ..add(const CalculatorEqualsPressed())
              ..add(const CalculatorKeySelected('Drywal'));
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('( 0 ft − 1 2 ft ( × 1 0 ft ='));
          },
        );

        test('each refusal of a trade key has its own Alert, the empty '
            'store named for the trade', () {
          CalculatorToast? toastOf(TapeRefusal reason) =>
              const CalculatorState()
                  .copyWith(refusal: () => TapeRefused(reason))
                  .toast;

          expect(
            toastOf(TapeRefusal.areaMustBeMoreThanZero),
            const CalculatorAreaMoreThanZeroToast(),
          );
          expect(
            toastOf(TapeRefusal.noSheetSizes),
            const CalculatorNoSizesToast(Trade.drywall),
          );
          expect(
            toastOf(TapeRefusal.noPieceSizes),
            const CalculatorNoSizesToast(Trade.masonry),
          );
          expect(
            const CalculatorNoSizesToast(Trade.drywall),
            isNot(const CalculatorNoSizesToast(Trade.masonry)),
          );
        });
      });

      group('CA-1582: Footng, Fence, Qty@OC, Weight and Cost say why they '
          'cannot answer (Section 21.3, "Keys that must also answer")', () {
        void press(CalculatorBloc bloc, String keys) {
          for (final key in keys.split(' ')) {
            bloc.add(switch (key) {
              'ft' => const CalculatorUnitSelected(Unit.foot),
              'lbs' => const CalculatorKeySelected('lbs'),
              '×' => const CalculatorOperatorPressed(Operator.multiply),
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

        for (final (how, keys) in const [
          ('a negative Calc, 5 Feet − 10 Feet =', '5 ft − 1 0 ft ='),
          ('a typed 0 Feet', '0 ft'),
          (
            'a closed bracket worth -5ft, ( 0 Feet − 5 Feet )',
            '( 0 ft − 5 ft (',
          ),
        ]) {
          for (final key in const ['Footng', 'Fence', 'Qty@OC']) {
            blocTest<CalculatorBloc, CalculatorState>(
              '$how then $key is refused with "Length must be more than '
              'zero", and the tape does not change (acceptance criterion 1; '
              'rows 407 and 466)',
              build: () => bloc,
              act: (bloc) async {
                final told = bloc.stream.firstWhere(
                  (state) => state.toast != null,
                );
                press(bloc, '$keys [$key]');
                await told;
              },
              verify: (bloc) {
                expect(
                  bloc.state.toast,
                  const CalculatorLengthMoreThanZeroToast(),
                );
                expect(bloc.state.toastsRaised, 1);
                expect(bloc.state.tape, pressed(keys));
              },
            );
          }
        }

        final labels = CalculatorLabelFormatter(AppLocalizationsEn());

        for (final (keys, title, body) in const [
          (
            '5 lbs [Fence]',
            'Fence needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 lbs [Footng]',
            'Footing needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 lbs [Qty@OC]',
            'Qty@OC needs a length',
            '5lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 ft [Msnry]',
            'Masonry needs an area',
            '5ft is a length. Work out an area first, such as 18ft × 4ft.',
          ),
          (
            '5 ft [Drywal]',
            'Drywall needs an area',
            '5ft is a length. Work out an area first, such as 18ft × 4ft.',
          ),
          (
            '2 . 5 0 lbs [Fence]',
            'Fence needs a length',
            '2.50lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '5 ft ft [Weight]',
            'Weight needs a volume',
            '5ft² is an area. Work out a volume first, such as 18ft × 4ft × '
                '2ft.',
          ),
          (
            '[Fence]',
            'Fence needs a length',
            'Type a Length first, such as Length 75ft. Then press Fence.',
          ),
          (
            '[Footng]',
            'Footing needs a length',
            'Type a Length first, such as Length 75ft. Then press Footing.',
          ),
          (
            '[Qty@OC]',
            'Qty@OC needs a length',
            'Type a Length first, such as Length 75ft. Then press Qty@OC.',
          ),
          (
            '[Msnry]',
            'Masonry needs an area',
            'Work out an area first, such as 18ft × 4ft. Then press Masonry.',
          ),
          (
            '[Drywal]',
            'Drywall needs an area',
            'Work out an area first, such as 18ft × 4ft. Then press Drywall.',
          ),
          (
            '[Weight]',
            'Weight needs a volume',
            'Work out a volume first, such as 18ft × 4ft × 2ft. Then press '
                'Weight.',
          ),
          (
            '5 lbs + 5 lbs = [Fence]',
            'Fence needs a length',
            '10lbs is a weight. Type a Length first, such as Length 75ft.',
          ),
          (
            '( 2 lbs + 3 lbs ( [Fence]',
            'Fence needs a length',
            '(2lbs+3lbs) is a weight. Type a Length first, such as Length '
                '75ft.',
          ),
          (
            '( 2 ft × 3 ft ( [Fence]',
            'Fence needs a length',
            '(2ft×3ft) is an area. Type a Length first, such as Length 75ft.',
          ),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$keys is refused with "$title" / "$body", and the tape does not '
            'change (K13; decision tree row 623)',
            build: () => bloc,
            act: (bloc) async {
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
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

        blocTest<CalculatorBloc, CalculatorState>(
          'Cost on a length or an empty screen is not refused for its kind: '
          'what Cost takes comes with the cost rule (K13 leaves Cost to E1, '
          'CA-1067)',
          build: () => bloc,
          act: (bloc) => press(bloc, '5 ft [Cost] C [Cost]'),
          verify: (bloc) => expect(
            bloc.state.toast,
            isNot(isA<CalculatorMaterialsKeyNeedsToast>()),
          ),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 20 Feet, Width 10 Feet, then Fence reads the Length and is '
          'not refused: the key does what it did before (row 485)',
          build: () => bloc,
          act: (bloc) async {
            final opened = bloc.stream.firstWhere(
              (state) => switch (state.tape.beingTyped) {
                ValueChip(key: final typed) => typed == 'Fence',
                _ => false,
              },
            );
            press(bloc, '[Length] 2 0 ft [Width] 1 0 ft [Fence]');
            await opened;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(
              bloc.state.tape,
              pressed('[Length] 2 0 ft [Width] 1 0 ft [Fence]'),
            );
          },
        );

        for (final key in const ['Footng', 'Qty@OC']) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$key on Length 20 Feet raises no Alert and does what it did '
            'before: what it lands on a length is not built here',
            build: () => bloc,
            act: (bloc) async {
              final opened = bloc.stream.firstWhere(
                (state) => switch (state.tape.beingTyped) {
                  ValueChip(key: final typed) => typed == key,
                  _ => false,
                },
              );
              press(bloc, '[Length] 2 0 ft [$key]');
              await opened;
            },
            verify: (bloc) {
              expect(bloc.state.toast, isNull);
              expect(bloc.state.tape, pressed('[Length] 2 0 ft [$key]'));
            },
          );
        }

        for (final key in const ['Weight', 'Cost']) {
          blocTest<CalculatorBloc, CalculatorState>(
            '0 Feet Feet Feet then $key is refused with "Volume must be '
            'more than zero", and the tape does not change (row 407)',
            build: () => bloc,
            act: (bloc) async {
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '0 ft ft ft [$key]');
              await told;
            },
            verify: (bloc) {
              expect(
                bloc.state.toast,
                const CalculatorVolumeMoreThanZeroToast(),
              );
              expect(bloc.state.toastsRaised, 1);
              expect(bloc.state.tape, pressed('0 ft ft ft'));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '0 Feet × 10 Feet = then Cost is refused with "Area must be more '
          'than zero", and no Cost chip lands (row 460)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            press(bloc, '0 ft × 1 0 ft = [Cost]');
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('0 ft × 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Length 0 Feet + 5 Lbs = then Footng is not refused by the Length '
          'behind the Dimension Error chip: no "Length must be more than '
          'zero", the Footng chip opens as before (Section 5.3)',
          build: () => bloc,
          act: (bloc) async {
            final answered = bloc.stream.firstWhere(
              (state) =>
                  state.toastsRaised == 2 ||
                  switch (state.tape.chips.lastOrNull) {
                    ValueChip(key: 'Footng') => true,
                    _ => false,
                  },
            );
            press(bloc, '[Length] 0 ft + 5 lbs = [Footng]');
            await answered;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.toastsRaised, 1);
          },
        );

        for (final (keys, key, toast) in const [
          ('5 ft − 1 0 ft =', 'Fence', CalculatorLengthMoreThanZeroToast()),
          ('0 ft ft ft', 'Weight', CalculatorVolumeMoreThanZeroToast()),
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            'with the store unreadable and the user signed out, $keys then '
            '$key is still refused with its Alert, and no error is thrown: '
            'the refusal reads the tape, not a store',
            build: () => bloc,
            act: (bloc) async {
              stores
                ..signedIn = false
                ..failWatches(StateError('the store could not be read'));
              final told = bloc.stream.firstWhere(
                (state) => state.toast != null,
              );
              press(bloc, '$keys [$key]');
              await told;
            },
            errors: () => isEmpty,
            verify: (bloc) {
              expect(bloc.state.toast, toast);
              expect(bloc.state.tape, pressed(keys));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'the same key twice on Calc -5ft raises the Alert twice, and the '
          'tape still does not change (rule 4.12)',
          build: () => bloc,
          act: (bloc) async {
            final twice = bloc.stream.firstWhere(
              (state) => state.toastsRaised == 2,
            );
            press(bloc, '5 ft − 1 0 ft = [Footng] [Footng]');
            await twice;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorLengthMoreThanZeroToast());
            expect(bloc.state.tape, pressed('5 ft − 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          '0 Feet reopened by a tap, then Qty@OC pressed inside the edit, '
          'raises no Alert: the key does in the edit what it did before',
          build: () => bloc,
          act: (bloc) async {
            final expected = pressed('0 ft tap:0 [Qty@OC]');
            final answered = bloc.stream.firstWhere(
              (state) => state.tape == expected || state.toast != null,
            );
            press(bloc, '0 ft');
            bloc.add(const CalculatorChipTapped(0));
            press(bloc, '[Qty@OC]');
            await answered;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('0 ft tap:0 [Qty@OC]'));
          },
        );

        for (final keys in const [
          '[Length] 0 ft + 5 ft',
          '[Length] 0 ft × 1 0 ft ft',
        ]) {
          blocTest<CalculatorBloc, CalculatorState>(
            '$keys then Footng raises no Alert: the Length 0ft is read only '
            'behind another named side, never behind an operator or an area '
            '(row 485; point 9), and the key does what it did before',
            build: () => bloc,
            act: (bloc) async {
              final expected = pressed('$keys [Footng]');
              final answered = bloc.stream.firstWhere(
                (state) => state.tape == expected || state.toast != null,
              );
              press(bloc, '$keys [Footng]');
              await answered;
            },
            verify: (bloc) {
              expect(bloc.state.toast, isNull);
              expect(bloc.state.tape, pressed('$keys [Footng]'));
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          '( 0 Feet − 12 Feet ) × 10 Feet = then Msnry is refused with "Area '
          'must be more than zero": the display keeps the area and the chip '
          'stays Calc (row 458)',
          build: () => bloc,
          act: (bloc) async {
            final told = bloc.stream.firstWhere((state) => state.toast != null);
            bloc.add(const CalculatorControlActioned(ControlAction.paren));
            press(bloc, '0 ft − 1 2 ft');
            bloc.add(const CalculatorControlActioned(ControlAction.paren));
            press(bloc, '× 1 0 ft = [Msnry]');
            await told;
          },
          verify: (bloc) {
            expect(bloc.state.toast, const CalculatorAreaMoreThanZeroToast());
            expect(bloc.state.labelKeyId, Tape.calcKey);
            expect(bloc.state.tape, pressed('( 0 ft − 1 2 ft ( × 1 0 ft ='));
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Msnry on an area above zero, with every block size deleted or '
          'not, raises no Alert and does what it did before: the piece '
          'counts are held (rows 239 and 513) and the block table its Alert '
          'would point at is not built (row 599)',
          build: () => bloc,
          act: (bloc) async {
            final pieces = await stores
                .watchSizes(SizeStore.masonry, MeasurementSystem.imperial)
                .first;
            for (final piece in pieces) {
              await stores.deleteSize(piece);
            }
            final expected = pressed('1 8 0 ft ft [Msnry]');
            final opened = bloc.stream.firstWhere(
              (state) => state.tape == expected || state.toast != null,
            );
            press(bloc, '1 8 0 ft ft [Msnry]');
            await opened;
          },
          verify: (bloc) {
            expect(bloc.state.toast, isNull);
            expect(bloc.state.tape, pressed('1 8 0 ft ft [Msnry]'));
          },
        );

        test('each refusal of a Materials key has its own Alert', () {
          CalculatorToast? toastOf(TapeRefusal reason) =>
              const CalculatorState()
                  .copyWith(refusal: () => TapeRefused(reason))
                  .toast;

          expect(
            toastOf(TapeRefusal.lengthMustBeMoreThanZero),
            const CalculatorLengthMoreThanZeroToast(),
          );
          expect(
            toastOf(TapeRefusal.volumeMustBeMoreThanZero),
            const CalculatorVolumeMoreThanZeroToast(),
          );
        });
      });

      group('CA-1581: a unit key under Sides says Sides is a count '
          '(decision tree row 595)', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());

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
            build: () => bloc,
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
          build: () => bloc,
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

      group('CA-1548: a number typed after feet waits for Inch or =, with '
          'its red Alert (rule 4.5; decision tree rows 77, 101, 337 and '
          '547)', () {
        final labels = CalculatorLabelFormatter(AppLocalizationsEn());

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
          build: () => bloc,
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
          build: () => bloc,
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
          build: () => bloc,
          act: (bloc) async {
            await pressAll(bloc, '[Length] 2 0 ft [Height] 9 ft 5 0 ft');
            final carried = bloc.stream.firstWhere(
              (state) => state.toast == null,
            );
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
          build: () => bloc,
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
          build: () => bloc,
          act: (bloc) async {
            final landed = bloc.stream.firstWhere(
              (state) => state.tape.endsWithResult,
            );
            for (final key
                in '[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft 5 ='.split(
                  ' ',
                )) {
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
          build: () => bloc,
          act: (bloc) => pressAll(
            bloc,
            '[Length] 1 2 ft [Width] 1 0 ft [Height] 8 ft 5 5 =',
          ),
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
          build: () => bloc,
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
          build: () => bloc,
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
          build: () => bloc,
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
          'and says nothing more, as before: no answer to land, no second = '
          '(row 79)',
          build: () => bloc,
          act: (bloc) async {
            final closed = bloc.stream.firstWhere(
              (state) => state.notice != null,
            );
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
            expect(bloc.state.toastsRaised, 0);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'D:M:S after 12 Feet 5 reads "5 has no unit yet" too, rather than '
          'being refused with no word (Section 6: "a key other than Inch and '
          '= is refused")',
          build: () => bloc,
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
          build: () => bloc,
          act: (bloc) async {
            await pressAll(bloc, '1 2 ft 5 [Width]');
            final plus = bloc.stream.firstWhere(
              (state) => state.toastsRaised == 2,
            );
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
            build: () => bloc,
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
                expect(
                  labels.toastBody(told),
                  '$body Or press ⌫, then + or ×.',
                );
              }
            },
          );
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'an older chain is not read: after 5 + 3 = the 1 starts a new tape, '
          'and 12 Feet 5 then Feet there reads the row 101 Alert',
          build: () => bloc,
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
            build: () => bloc,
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
          build: () => bloc,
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
          build: () => bloc,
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
          build: () => bloc,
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

      for (final keys in [
        '[Length] 3 ft',
        '× 2 =',
        '+ 3 =',
        '÷ 4 =',
        '× 2 = 7',
      ]) {
        test('a key after an accepted count takes the counts off the strip '
            'with the area: 180 ft ft, Drywall 5.63 accepted, then $keys '
            '(B1; rule 4.4)', () {
          final counted = accepting(withCounts('1 8 0 ft ft'), 0);
          expect(
            rowOne(counted),
            ['Drywall: 5.00 (48in x 108in)', 'Drywall: 4.50 (48in x 120in)'],
            reason: 'right after the count the other sizes stay (row 218)',
          );

          final after = counted.copyWith(
            tape: pressed(keys, tape: counted.tape),
          );
          expect(after.areaForCounts, isNull);
          expect(countOffers(after), isEmpty);
          expect(
            after.equalsLands,
            isNot(
              isA<CalculatorSuggestion>().having(
                (chip) => chip.kind,
                'kind',
                CalculatorSuggestionKind.materialCount,
              ),
            ),
            reason: '= never lands a sheet count of an area the user left',
          );
        });
      }

      test('every size not yet accepted stays on offer, after a second count '
          'and after the last, and no rule answer follows them: the ladder '
          'stops at the other sizes once a count is accepted (rule 4.4, rung '
          '2; Section 9, "the other sizes stay on the strip")', () {
        final area = withCounts('', tape: areaAccepted());
        expect(rowOne(area).skip(3), ['Diagonal: 21.93ft', 'Perimeter: 58ft']);
        final one = accepting(area, 0);
        expect(rowOne(one), [
          'Drywall: 5.00 (48in x 108in)',
          'Drywall: 4.50 (48in x 120in)',
        ]);
        final two = accepting(one, 0);
        expect(two.areaForCounts, one.areaForCounts);
        expect(rowOne(two), ['Drywall: 4.50 (48in x 120in)']);
        final three = accepting(two, 0);
        expect(three.areaForCounts, one.areaForCounts);
        expect(rowOne(three), isEmpty);
        expect(
          three.dimensions.map((tile) => tile.key),
          ['Diagonal', 'Perimeter'],
          reason: 'the detail panel keeps its tiles (Section 1.4)',
        );
      });

      test('a count accepted from an earlier area hides no count of the area '
          'now on the display, the same value included: a typed 180ft² '
          'counted as 5.00, then 160 ft ft (Section 9, "One chip per stored '
          'size"; the first area is typed, since a typed area never sits '
          'beside named sizes, row 585)', () {
        final counted = accepting(withCounts('1 8 0 ft ft'), 1);
        final typed = CalculatorState(
          tape: pressed('1 6 0 ft ft', tape: counted.tape),
        );
        final next = typed.copyWith(stores: storesOf(typed));
        expect(rowOne(next).take(3), [
          'Drywall: 5.00 (48in x 96in)',
          'Drywall: 4.44 (48in x 108in)',
          'Drywall: 4.00 (48in x 120in)',
        ]);
      });

      test('two stored sizes that count the same do not leave together: with '
          '48in x 96in and 96in x 48in stored, accepting one 5.63 leaves the '
          'other on the strip (N2)', () {
        final sheets = appendixBSheets();
        final turned = PieceSize(
          width: sheets.first.height,
          height: sheets.first.width,
        );
        final area = CalculatorState(tape: areaAccepted());
        final stored = area.copyWith(
          stores: TradeStores(sheetSizes: [sheets.first, turned, sheets[1]]),
        );
        expect(rowOne(stored).take(3), [
          'Drywall: 5.63 (48in x 96in)',
          'Drywall: 5.63 (96in x 48in)',
          'Drywall: 5.00 (48in x 108in)',
        ]);
        expect(rowOne(accepting(stored, 0)), [
          'Drywall: 5.63 (96in x 48in)',
          'Drywall: 5.00 (48in x 108in)',
        ]);
      });

      test('Calc takes row 1 from the counts while an operator has values on '
          'both sides, as it does from the rule answers (term 2.15)', () {
        final chained = CalculatorState(tape: pressed('1 8 0 ft ft × 2'));
        final withStale = chained.copyWith(
          stores: storesOf(CalculatorState(tape: pressed('1 8 0 ft ft'))),
        );
        expect(
          withStale.suggestions.single.kind,
          CalculatorSuggestionKind.runningTotal,
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'C clears the counts with the tape',
        build: () => bloc,
        seed: () => withCounts('1 8 0 ft ft'),
        act: (bloc) =>
            bloc.add(const CalculatorControlActioned(ControlAction.clearAll)),
        verify: (bloc) {
          expect(bloc.state.materialCounts, isEmpty);
          expect(bloc.state.areaForCounts, isNull);
          expect(bloc.state.suggestions, isEmpty);
        },
      );
    });

    group('S2a 2/2 (CA-1090): the bloc watches the store for the area on the '
        'display (requirement R9)', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String> rowOne(CalculatorState state) => [
        for (final chip in state.suggestions)
          '${chip.key}: ${chip.text}'
              '${chip.basis == null ? '' : ' (${chip.basis})'}',
      ];

      const appendixB = [
        'Drywall: 5.63 (48in x 96in)',
        'Drywall: 5.00 (48in x 108in)',
        'Drywall: 4.50 (48in x 120in)',
      ];

      StoredSize sheet(int widthInches, int heightInches) => StoredSize(
        store: SizeStore.sheet,
        width: Length(widthInches * Length.ticksPerInch, unit: Unit.inch),
        height: Length(heightInches * Length.ticksPerInch, unit: Unit.inch),
        position: 0,
      );

      /// Runs [act] and waits for the first state after it that [holds],
      /// listening before the act so that no state is missed.
      Future<void> until(
        CalculatorBloc bloc,
        bool Function(CalculatorState state) holds,
        FutureOr<void> Function() act,
      ) async {
        final arrived = bloc.stream.firstWhere(holds);
        await act();
        await arrived;
      }

      bool offersThreeCounts(CalculatorState state) =>
          countOffers(state).length == 3;

      blocTest<CalculatorBloc, CalculatorState>(
        'the store answers behind the key that puts an area on the display: '
        'Area accepted from the strip, and a typed 180 ft ft',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, 'C 1 8 0 ft ft'),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), appendixB);
          expect(bloc.state.materialCounts, sheetCountsOf(bloc.state));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a size added to the store shows as one more chip with no key '
        'pressed (requirement R9; row 224 case 2)',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          await until(
            bloc,
            (state) => countOffers(state).length == 4,
            () => stores.addSize(sheet(48, 100)),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Drywall: 5.40 (48in x 100in)',
            'Diagonal: 21.93ft',
            'Perimeter: 58ft',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the watch asks under the unit system in force: with Metric chosen '
        'on the empty tape the store answers with the metric seeds (row 214; '
        'S24)',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(const CalculatorUnitSystemChanged(UnitSystem.metric));
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state).take(3), [
            'Drywall: 5.81 (1200mm x 2400mm)',
            'Drywall: 5.16 (1200mm x 2700mm)',
            'Drywall: 4.65 (1200mm x 3000mm)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the watch follows the area: after C a new area is answered with its '
        'own counts',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, 'C 4 1 0 ft ft'),
          );
        },
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            'Drywall: 12.81 (48in x 96in)',
            'Drywall: 11.39 (48in x 108in)',
            'Drywall: 10.25 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the other sizes stay on offer while a chip before the count is '
        'reopened: the count on the tape keeps the watch on its area (row '
        '219)',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            offersThreeCounts,
            () => type(bloc, '[Length] 2 0 ft [Height] 9 ft ='),
          );
          await until(
            bloc,
            (state) =>
                state.labelKeyId == Trade.drywall.resultKey &&
                countOffers(state).length == 2,
            () => bloc.add(
              CalculatorSuggestionAccepted(bloc.state.suggestions.first),
            ),
          );
          await until(
            bloc,
            (state) => state.tape.editing != null,
            () => bloc.add(const CalculatorChipTapped(0)),
          );
        },
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(rowOne(bloc.state).take(2), [
            'Drywall: 5.00 (48in x 108in)',
            'Drywall: 4.50 (48in x 120in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a new value after an accepted count ends the watch: the counts '
        'leave the state and the strip, and a size added afterwards brings '
        'none back (F3; rule 4.4)',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            (state) =>
                state.labelKeyId == Trade.drywall.resultKey &&
                countOffers(state).length == 2,
            () => bloc.add(
              CalculatorSuggestionAccepted(bloc.state.suggestions.first),
            ),
          );
          await until(
            bloc,
            (state) =>
                state.valueText == '3ft' && state.stores == const TradeStores(),
            () => type(bloc, '[Length] 3 ft'),
          );
          await stores.addSize(sheet(48, 100));
        },
        verify: (bloc) {
          expect(bloc.state.areaForCounts, isNull);
          expect(bloc.state.materialCounts, isEmpty);
          expect(
            bloc.state.stores,
            const TradeStores(),
            reason: 'the stores leave the state with the area',
          );
          expect(
            rowOne(bloc.state),
            isNot(contains(startsWith(Trade.drywall.offerKey))),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'stores that answer with no area on the display are not kept: an '
        'answer that arrives after its area left changes nothing',
        build: () => bloc,
        act: (bloc) async {
          await until(
            bloc,
            (state) => state.valueText == '3ft',
            () => type(bloc, '[Length] 3 ft'),
          );
          bloc.add(CalculatorTradeStoresArrived(storesOf(bloc.state)));
        },
        skip: 3,
        expect: () => const <CalculatorState>[],
        verify: (bloc) => expect(bloc.state.stores, const TradeStores()),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a store error on the watch is not thrown, and the strip keeps the '
        'counts it showed (F2)',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          stores.failWatches(StateError('the store could not be read'));
          await until(
            bloc,
            (state) => countOffers(state).length == 4,
            () => stores.addSize(sheet(48, 100)),
          );
        },
        errors: () => isEmpty,
        verify: (bloc) {
          expect(rowOne(bloc.state), [
            ...appendixB,
            'Drywall: 5.40 (48in x 100in)',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C ends the watch with the tape: a size added afterwards changes '
        'nothing',
        build: () => bloc,
        act: (bloc) async {
          await until(bloc, offersThreeCounts, () => type(bloc, '1 8 0 ft ft'));
          await until(
            bloc,
            (state) => state.areaForCounts == null,
            () => type(bloc, 'C'),
          );
          await stores.addSize(sheet(48, 100));
        },
        verify: (bloc) {
          expect(bloc.state.materialCounts, isEmpty);
          expect(bloc.state.suggestions, isEmpty);
        },
      );
    });

    group('T2a 2/3: the sheet table of the detail panel (Section 1.4, '
        '"sheet sizes with the count for each")', () {
      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            '=' => const CalculatorEqualsPressed(),
            _ when key.startsWith('[') => CalculatorKeySelected(
              key.substring(1, key.length - 1),
            ),
            _ => CalculatorDigitPressed(key),
          });
        }
      }

      List<String> rows(CalculatorState state) => [
        for (final row in state.sizeTable!.rows)
          '${row.sizeText} ${row.countText}',
      ];

      const appendixBRows = [
        '48in x 96in 5.63',
        '48in x 108in 5.00',
        '48in x 120in 4.50',
      ];

      late Tape landedTape;
      late TradeStores priced;
      late CalculatorState deleted;

      Future<List<StoredSize>> storedSheets() =>
          stores.watchSizes(SizeStore.sheet, MeasurementSystem.imperial).first;

      blocTest<CalculatorBloc, CalculatorState>(
        'after Area 180ft² the table counts the area at every stored size, '
        'the one accepted from the strip included (walkthrough 11.3)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '[Length] 2 0 ft [Height] 9 ft =');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
        },
        verify: (bloc) {
          expect(bloc.state.sizeTable!.areaText, '180ft²');
          expect(rows(bloc.state), appendixBRows);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a typed 180ft² has no tiles but has the table, so the panel has '
        'details',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 8 0 ft ft'),
        verify: (bloc) {
          expect(bloc.state.dimensions, isEmpty);
          expect(rows(bloc.state), appendixBRows);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Radius 6ft has tiles and no table, and the panel has details',
        build: () => bloc,
        act: (bloc) => type(bloc, '[Radius] 6 ft'),
        verify: (bloc) {
          expect(bloc.state.sizeTable, isNull);
          expect(bloc.state.dimensions, isNotEmpty);
          expect(bloc.state.hasDetails, isTrue);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a length is not an area: no table and nothing in the panel',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 8 0 ft'),
        verify: (bloc) {
          expect(bloc.state.sizeTable, isNull);
          expect(bloc.state.hasDetails, isFalse);
        },
      );

      test('a count with no stored row behind it is named by its size and '
          'the rows before it that show the same size', () {
        final typed = tapeState(pressed('1 8 0 ft ft'));
        final sheet = appendixBSheets().first;
        final unnamed = PieceSize(width: sheet.width, height: sheet.height);
        final state = typed.copyWith(
          stores: TradeStores(sheetSizes: [unnamed, sheet, unnamed]),
        );
        expect(state.sizeTable!.rows.map((row) => row.id), [
          '48in x 96in#0',
          'sheet_48x96in',
          '48in x 96in#2',
        ]);
      });

      test('the rows are the counts of the area on the display: until the '
          'stores answer the table has its title and no row, and with them '
          'a new area is counted at once', () {
        final waiting = tapeState(pressed('4 1 0 ft ft'));
        expect(waiting.sizeTable!.areaText, '410ft²');
        expect(waiting.sizeTable!.rows, isEmpty);

        final answered = waiting.copyWith(stores: storesOf(waiting));
        expect(answered.sizeTable!.rows.map((row) => row.countText), [
          '12.81',
          '11.39',
          '10.25',
        ]);
      });

      test('the same counts for the same area make an equal table, row for '
          'row; another area or another size makes a different one', () {
        CalculatorState countedAt(String keys, List<PieceSize> sizes) =>
            tapeState(
              pressed(keys),
            ).copyWith(stores: TradeStores(sheetSizes: sizes));

        final sheets = appendixBSheets();
        final table = countedAt('1 8 0 ft ft', sheets).sizeTable!;
        final again = countedAt('1 8 0 ft ft', sheets).sizeTable!;
        expect(identical(again, table), isFalse);
        expect(again, table);
        expect(again.rows.first, table.rows.first);
        expect(countedAt('4 1 0 ft ft', sheets).sizeTable, isNot(table));
        expect(
          countedAt('1 8 0 ft ft', sheets.take(2).toList()).sizeTable,
          isNot(table),
        );
        expect(table.rows[1], isNot(table.rows.first));
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a size the store holds twice gets a row each, each named by its own '
        'stored row',
        build: () => bloc,
        act: (bloc) async {
          await stores.addSize((await storedSheets()).first);
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
        },
        verify: (bloc) async {
          expect(bloc.state.sizeTable!.rows.map((row) => row.id), [
            'sheet_48x96in',
            'sheet_48x108in',
            'sheet_48x120in',
            (await storedSheets()).last.id,
          ]);
          expect(rows(bloc.state), [...appendixBRows, '48in x 96in 5.63']);
        },
      );

      for (final (which, deletedRow, keptSeeds) in const [
        ('first', 0, ['sheet_48x108in', 'sheet_48x120in', null]),
        ('second', 3, ['sheet_48x96in', 'sheet_48x108in', 'sheet_48x120in']),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'deleting the $which of two rows with one size removes that stored '
          'row alone, and the other keeps its name, so the table never hands '
          'a swiped row\'s place to the row that stays (B1)',
          build: () => bloc,
          act: (bloc) async {
            await stores.addSize((await storedSheets()).first);
            type(bloc, '1 8 0 ft ft');
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 4,
            );
            final before = bloc.state.sizeTable!.rows;
            final kept = before[3 - deletedRow].id;
            final shrunk = bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 3,
            );
            bloc.add(CalculatorSizeRowDeleted(before[deletedRow].id));
            final after = await shrunk;
            expect(
              after.sizeTable!.rows.map((row) => row.id),
              contains(kept),
              reason: 'the row that stays is still named as it was',
            );
            expect(
              after.sizeTable!.rows.map((row) => row.id),
              isNot(contains(before[deletedRow].id)),
            );
            expect(
              after.stores.masonrySizes,
              hasLength(2),
              reason: 'a deleted sheet size leaves the other store alone',
            );
          },
          verify: (bloc) async {
            expect(
              rows(bloc.state).where((row) => row == '48in x 96in 5.63'),
              hasLength(1),
            );
            expect((await storedSheets()).map((size) => size.seed), keptSeeds);
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'deleting a row takes it off the table and the strip at once and '
        'removes the size from the store; the tape stays',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(bloc.state.tape, pressed('1 8 0 ft ft'));
          expect((await storedSheets()).map((size) => size.seed), [
            'sheet_48x96in',
            'sheet_48x120in',
          ]);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'deleting a sheet row keeps the masonry sizes, the densities and the '
        'rates the stores hold beside it',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          final counted = await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(
            CalculatorTradeStoresArrived(
              TradeStores(
                sheetSizes: counted.stores.sheetSizes,
                masonrySizes: counted.stores.masonrySizes,
                densities: counted.stores.densities,
                rates: const [
                  CostRate(unit: RateUnit.squareFoot, dollars: 6.5),
                ],
              ),
            ),
          );
          await bloc.stream.firstWhere(
            (state) => state.stores.rates.isNotEmpty,
          );
          priced = bloc.state.stores;
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
          deleted = await bloc.stream.firstWhere(
            (state) => rows(state).length == 2,
          );
        },
        verify: (_) {
          expect(rows(deleted), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(deleted.stores.rates, const [
            CostRate(unit: RateUnit.squareFoot, dollars: 6.5),
          ]);
          expect(deleted.stores.densities, priced.densities);
          expect(deleted.stores.masonrySizes, priced.masonrySizes);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a Drywall result already on the tape keeps its count when its size '
        'is deleted (Section 1.4)',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(CalculatorSuggestionAccepted(bloc.state.suggestions.first));
          await bloc.stream.firstWhere((state) => state.tape.endsWithResult);
          landedTape = bloc.state.tape;
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x96in'));
        },
        verify: (bloc) {
          expect(bloc.state.tape, landedTape);
          expect(rows(bloc.state), ['48in x 108in 5.00', '48in x 120in 4.50']);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a delete the store refuses takes the row off at once, before the '
        'store answers, then puts it back',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          bloc.add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        expect: () => predicate<List<CalculatorState>>(
          (states) => equals([
            ['48in x 96in 5.63', '48in x 120in 4.50'],
            appendixBRows,
          ]).matches(states.skip(states.length - 2).map(rows).toList(), {}),
          'ends with the row taken off, then put back',
        ),
        verify: (bloc) async {
          expect(await storedSheets(), hasLength(3));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a row no longer on the table, deleted twice before the table '
        'redrew, changes nothing more',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '1 8 0 ft ft');
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc
            ..add(const CalculatorSizeRowDeleted('sheet_48x108in'))
            ..add(const CalculatorSizeRowDeleted('sheet_48x108in'));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), ['48in x 96in 5.63', '48in x 120in 4.50']);
          expect(await storedSheets(), hasLength(2));
        },
      );
    });

    group('T2a 3/3: "+ Add size" in the sheet table (Section 1.4; term '
        '2.18)', () {
      List<String> rows(CalculatorState state) => [
        for (final row in state.sizeTable!.rows)
          '${row.sizeText} ${row.countText}',
      ];

      List<String> stripSizes(CalculatorState state) => [
        for (final chip in countOffers(state)) chip.basis!,
      ];

      void type180SquareFeet(CalculatorBloc bloc) => bloc
        ..add(const CalculatorDigitPressed('1'))
        ..add(const CalculatorDigitPressed('8'))
        ..add(const CalculatorDigitPressed('0'))
        ..add(const CalculatorUnitSelected(Unit.foot))
        ..add(const CalculatorUnitSelected(Unit.foot));

      blocTest<CalculatorBloc, CalculatorState>(
        '4 [Feet] by 12 [Feet] adds 48in x 144in at 3.75 after the last row, '
        'with its chip at the end of the strip; the tape stays (walkthrough '
        '11.4)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
        },
        verify: (bloc) {
          expect(rows(bloc.state), [
            '48in x 96in 5.63',
            '48in x 108in 5.00',
            '48in x 120in 4.50',
            '48in x 144in 3.75',
          ]);
          expect(stripSizes(bloc.state).last, '48in x 144in');
          expect(bloc.state.tape, pressed('1 8 0 ft ft'));
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a number with no unit adds no size, in either field: nothing says '
        'whether 8 is inches or feet (B3; term 2.16)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final added = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
          bloc
            ..add(const CalculatorSizeEditorClosed(['4Feet', '8']))
            ..add(const CalculatorSizeEditorClosed(['48', '8Feet']))
            ..add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          await added;
        },
        verify: (bloc) {
          expect(bloc.state.materialCounts, hasLength(4));
          expect(rows(bloc.state).last, '48in x 144in 3.75');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'Add is the equals key: 4 [Feet] 6 by 8 [Feet] adds 54in x 96in at '
        '5.00, and 48 [Inch] 1 / 2 by 96 [Inch] adds 48.5in x 96in (B1; rule '
        '4.5; Section 6)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final four = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 4,
          );
          bloc.add(const CalculatorSizeEditorClosed(['4Feet6', '8Feet']));
          await four;
          final five = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == 5,
          );
          bloc.add(const CalculatorSizeEditorClosed(['48Inch1/2', '96Inch']));
          await five;
        },
        verify: (bloc) {
          expect(rows(bloc.state).skip(3), [
            '54in x 96in 5.00',
            '48.5in x 96in 5.57',
          ]);
        },
      );

      for (final (length, width) in const [
        ('0Feet', '12Feet'),
        ('4Feet', '0'),
        ('4Feet', ''),
        ('4+2Feet', '12Feet'),
        ('4Feet4Feet', '8Feet'),
        ('4Feet20CM', '8Feet'),
        ('6Inch4Feet', '8Feet'),
        ('0.0001Inch', '96Inch'),
        ('99999999999999Inch', '96Inch'),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          'Length "$length" by Width "$width" spells no size and adds nothing',
          build: () => bloc,
          act: (bloc) async {
            type180SquareFeet(bloc);
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.isNotEmpty,
            );
            bloc.add(CalculatorSizeEditorClosed([length, width]));
          },
          verify: (bloc) async {
            expect(rows(bloc.state), hasLength(3));
            expect(
              await stores
                  .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                  .first,
              hasLength(3),
            );
          },
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a size the store refuses is said so in a red Alert, "Size not '
        'added", which the next key clears, and no row is added (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          final refused = bloc.stream.firstWhere((state) => state.sizeNotAdded);
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          final told = await refused;
          expect(told.toast, const CalculatorSizeNotAddedToast());
          expect(told.toastsRaised, 1);
          expect(rows(told), hasLength(3));
          final cleared = bloc.stream.firstWhere(
            (state) => !state.sizeNotAdded,
          );
          bloc.add(const CalculatorDigitPressed('7'));
          expect((await cleared).toast, isNull);
        },
        verify: (bloc) async {
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a key the tape refuses clears "Size not added" too, as any key '
        'clears the last one\'s message (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.writeFailure = const CalculatorFailure(
            errorType: CalculatorErrorType.storageError,
          );
          final refused = bloc.stream.firstWhere((state) => state.sizeNotAdded);
          bloc.add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']));
          await refused;
          final cleared = bloc.stream.firstWhere(
            (state) => !state.sizeNotAdded,
          );
          bloc.add(const CalculatorFractionPressed());
          expect((await cleared).refusal, isNotNull);
        },
        verify: (bloc) async {
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      test('two states that differ only in "Size not added" are not equal, '
          'so the page draws the Alert and takes it down again', () {
        expect(
          const CalculatorState(sizeNotAdded: true),
          isNot(equals(const CalculatorState())),
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'with nobody signed in the add says nothing of its own: the app '
        'answers that with the sign-in screen (N2)',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          stores.signedIn = false;
          bloc
            ..add(const CalculatorSizeEditorClosed(['4Feet', '12Feet']))
            ..add(const CalculatorGroupSelected(1));
          await bloc.stream.firstWhere((state) => state.currentGroupIndex == 1);
        },
        verify: (bloc) {
          expect(bloc.state.sizeNotAdded, isFalse);
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the editor closed without Add adds nothing',
        build: () => bloc,
        act: (bloc) async {
          type180SquareFeet(bloc);
          await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          bloc.add(const CalculatorSizeEditorClosed([]));
        },
        verify: (bloc) async {
          expect(rows(bloc.state), hasLength(3));
          expect(
            await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first,
            hasLength(3),
          );
        },
      );

      group('T2b 2/3 (CA-1096): Update in the editor of a count\'s pill '
          'rewrites the stored size and makes the count again in place '
          '(rule 4.7; walkthrough 19.1; rows 220, 409)', () {
        const sheetSize = DependentKeyId.sheetSize;

        /// Types 180ft² and accepts the first sheet count, 5.63 at 48in x
        /// 96in, so the display reads the count with its pill.
        Future<void> acceptFirstCount(CalculatorBloc bloc) async {
          type180SquareFeet(bloc);
          final offered = await bloc.stream.firstWhere(
            (state) => state.materialCounts.isNotEmpty,
          );
          final counted = bloc.stream.firstWhere(
            (state) => state.countOnDisplay != null,
          );
          bloc.add(CalculatorSuggestionAccepted(offered.suggestions.first));
          await counted;
        }

        bool saysTheSize(CalculatorState state, String sizeText) => state
            .dependentKeys
            .whereType<CalculatorStoredSizePill>()
            .any((pill) => pill.id == sheetSize && pill.sizeText == sizeText);

        Future<List<String>> storedSheets() async => [
          for (final size
              in await stores
                  .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                  .first)
            const QuantityFormatter().formatPieceSize(size.piece),
        ];

        blocTest<CalculatorBloc, CalculatorState>(
          '48 [Inch] by 100 [Inch]: the count reads 5.40 where it stood, '
          'its pill says 48in x 100in, the first stored row is rewritten '
          'and the other sizes stay on the strip',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final updated = bloc.stream.firstWhere(
              (state) =>
                  saysTheSize(state, '48in x 100in') &&
                  rows(state).first == '48in x 100in 5.40',
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await updated;
          },
          verify: (bloc) async {
            expect(bloc.state.valueText, '5.40');
            expect(
              [for (final chip in bloc.state.chipsList) chip.value],
              ['180ft²', '5.40'],
            );
            expect(bloc.state.labelKeyId, Trade.drywall.resultKey);
            expect(rows(bloc.state), [
              '48in x 100in 5.40',
              '48in x 108in 5.00',
              '48in x 120in 4.50',
            ]);
            expect(stripSizes(bloc.state), ['48in x 108in', '48in x 120in']);
            expect(await storedSheets(), [
              '48in x 100in',
              '48in x 108in',
              '48in x 120in',
            ]);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'the editor closed without Update, a field that spells no size, '
          'and an Update with no count on the display change nothing',
          build: () => bloc,
          act: (bloc) async {
            type180SquareFeet(bloc);
            await bloc.stream.firstWhere(
              (state) => state.materialCounts.isNotEmpty,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await acceptFirstCount(bloc);
            bloc
              ..add(const CalculatorSizePillEdited([]))
              ..add(const CalculatorSizePillEdited(['48', '100Inch']))
              ..add(const CalculatorSizePillEdited(['48Inch', '100']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) async {
            expect(saysTheSize(bloc.state, '48in x 96in'), isTrue);
            expect(bloc.state.valueText, '5.63');
            expect((await storedSheets()).first, '48in x 96in');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a size deleted from the table while its count stayed is added '
          'back as a new row by Update, and the count is made again at it '
          '(row 409)',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final deleted = bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 2,
            );
            bloc.add(
              CalculatorSizeRowDeleted(bloc.state.sizeTable!.rows.first.id),
            );
            await deleted;
            final updated = bloc.stream.firstWhere(
              (state) =>
                  saysTheSize(state, '48in x 100in') && rows(state).length == 3,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await updated;
          },
          verify: (bloc) async {
            expect(bloc.state.valueText, '5.40');
            // where the new row goes is the repository's to say, and its
            // own test says after the last one
            expect(
              await storedSheets(),
              unorderedEquals(['48in x 108in', '48in x 120in', '48in x 100in']),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key pressed while the store answers keeps the tape it made: '
          'the store has the new size and the new tape is left alone',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            final typed = bloc.stream.firstWhere(
              (state) => state.valueText == '7',
            );
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '100Inch']))
              ..add(const CalculatorDigitPressed('7'));
            await typed;
            await bloc.stream.firstWhere((state) => state.bankedTape != null);
          },
          verify: (bloc) async {
            expect(bloc.state.tape, pressed('7'));
            expect((await storedSheets()).first, '48in x 100in');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'an Update the store refuses raises the same red Alert as Add, '
          '"Size not added", which the next key clears; the count, its pill '
          'and the store stay (decision tree rows 505 and 525)',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.writeFailure = const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            );
            final refused = bloc.stream.firstWhere(
              (state) => state.sizeNotAdded,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            final told = await refused;
            expect(told.toast, const CalculatorSizeNotAddedToast());
            expect(told.valueText, '5.63');
            expect(saysTheSize(told, '48in x 96in'), isTrue);
            final cleared = bloc.stream.firstWhere(
              (state) => !state.sizeNotAdded,
            );
            bloc.add(const CalculatorKeySelected('Length'));
            expect((await cleared).toast, isNull);
          },
          verify: (bloc) async =>
              expect((await storedSheets()).first, '48in x 96in'),
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a key the tape refuses clears that Alert too, after an Update',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.writeFailure = const CalculatorFailure(
              errorType: CalculatorErrorType.storageError,
            );
            final refused = bloc.stream.firstWhere(
              (state) => state.sizeNotAdded,
            );
            bloc.add(const CalculatorSizePillEdited(['48Inch', '100Inch']));
            await refused;
            final cleared = bloc.stream.firstWhere(
              (state) => !state.sizeNotAdded,
            );
            bloc.add(const CalculatorFractionPressed());
            expect((await cleared).refusal, isNotNull);
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with nobody signed in the Update says nothing of its own: the '
          'app answers that with the sign-in screen',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            stores.signedIn = false;
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '100Inch']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) {
            expect(bloc.state.sizeNotAdded, isFalse);
            expect(bloc.state.toast, isNull);
            expect(bloc.state.valueText, '5.63');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'a field left as the editor opened it keeps the stored measure '
          'exactly: 7-5/8in shows as 7.63Inch, and Update on the other '
          'field alone leaves it 7-5/8in (row 513)',
          build: () => bloc,
          act: (bloc) async {
            await stores.addSize(
              StoredSize(
                store: SizeStore.sheet,
                width: bloc.state.sizeEntryLength('7Inch5/8')!,
                height: bloc.state.sizeEntryLength('15Inch5/8')!,
                position: 0,
              ),
            );
            type180SquareFeet(bloc);
            final offered = await bloc.stream.firstWhere(
              (state) => state.materialCounts.length == 4,
            );
            final counted = bloc.stream.firstWhere(
              (state) => state.countOnDisplay != null,
            );
            bloc.add(CalculatorSuggestionAccepted(countOffers(offered).last));
            final pill =
                (await counted).dependentKeys.single
                    as CalculatorStoredSizePill;
            expect(pill.editorFields, ['7.63Inch', '15.63Inch']);
            final updated = bloc.stream.firstWhere(
              (state) => saysTheSize(state, '7.63in x 16in'),
            );
            bloc.add(
              CalculatorSizePillEdited([pill.editorFields.first, '16Inch']),
            );
            await updated;
          },
          verify: (bloc) async {
            final stored = await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first;
            expect(
              stored.map((size) => size.width.inches),
              contains(const Rational(61, 8)),
            );
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'Update with both fields as the editor opened them writes '
          'nothing: the default stays a default',
          build: () => bloc,
          act: (bloc) async {
            await acceptFirstCount(bloc);
            bloc
              ..add(const CalculatorSizePillEdited(['48Inch', '96Inch']))
              ..add(const CalculatorGroupSelected(1));
            await bloc.stream.firstWhere(
              (state) => state.currentGroupIndex == 1,
            );
          },
          verify: (bloc) async {
            final stored = await stores
                .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
                .first;
            expect(stored.first.id, isNull);
            expect(bloc.state.valueText, '5.63');
          },
        );
      });

      group('Update of a count whose stored row was deleted, with the size '
          'kept as the editor opened it, goes to the store over the real '
          'chain (rows 409, 527)', () {
        late FakeTradeStoresDatabase database;
        late TradeStoresRepositoryImpl repository;
        late CalculatorBloc storedBloc;

        setUp(() {
          database = FakeTradeStoresDatabase();
          repository = TradeStoresRepositoryFactory.create(
            database,
            now: DateTime.utc(2026, 12, 9, 10),
          );
          Modular.replaceInstance<TradeStoresRepository>(repository);
          storedBloc = Modular.get<CalculatorBloc>();
        });

        tearDown(() async {
          await storedBloc.close();
          repository.dispose();
          await database.closeChanges();
        });

        Future<List<StoredSize>> storedSheets() => repository
            .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
            .first;

        /// Types 180ft², accepts the count at the first stored row, 48in x
        /// 96in, deletes that row from the table while its count stays and
        /// waits until the store has dropped it, then
        /// answers the pill's fields as the editor opens them.
        Future<List<String>> countThenDeleteItsRow(
          CalculatorBloc bloc, {
          required int counts,
        }) async {
          type180SquareFeet(bloc);
          final offered = await bloc.stream.firstWhere(
            (state) => state.materialCounts.length == counts,
          );
          final counted = bloc.stream.firstWhere(
            (state) => state.countOnDisplay != null,
          );
          bloc.add(CalculatorSuggestionAccepted(countOffers(offered).first));
          final pill =
              (await counted).dependentKeys.single as CalculatorStoredSizePill;
          expect(bloc.state.countOnDisplay!.size.id, 'sheet_48x96in');
          final deleted = bloc.stream.firstWhere(
            (state) => state.materialCounts.length == counts - 1,
          );
          bloc.add(
            CalculatorSizeRowDeleted(bloc.state.sizeTable!.rows.first.id),
          );
          await deleted;
          await repository
              .watchSizes(SizeStore.sheet, MeasurementSystem.imperial)
              .firstWhere((sizes) => sizes.length == counts - 1);
          return pill.editorFields;
        }

        blocTest<CalculatorBloc, CalculatorState>(
          'with 48in x 96in stored twice, Update on the deleted first row '
          'rewrites the equal row still stored and the pill now names it: '
          'three rows, the count 5.63 (row 527)',
          build: () => storedBloc,
          act: (bloc) async {
            await repository.addSize(
              StoredSize(
                store: SizeStore.sheet,
                width: bloc.state.sizeEntryLength('48Inch')!,
                height: bloc.state.sizeEntryLength('96Inch')!,
                position: 0,
              ),
            );
            final fields = await countThenDeleteItsRow(bloc, counts: 4);
            final updated = bloc.stream.firstWhere(
              (state) => switch (state.countOnDisplay) {
                final count? => count.size.id != 'sheet_48x96in',
                null => false,
              },
            );
            bloc.add(CalculatorSizePillEdited(fields));
            await updated;
          },
          verify: (bloc) async {
            final stored = await storedSheets();
            expect(
              [
                for (final size in stored)
                  const QuantityFormatter().formatPieceSize(size.piece),
              ],
              ['48in x 108in', '48in x 120in', '48in x 96in'],
            );
            expect(bloc.state.countOnDisplay!.size.id, stored.last.id);
            expect(bloc.state.valueText, '5.63');
          },
        );

        blocTest<CalculatorBloc, CalculatorState>(
          'with 48in x 96in stored once, Update on its deleted row adds it '
          'back as a new row and the pill names that row: three rows, the '
          'count 5.63 (row 409)',
          build: () => storedBloc,
          act: (bloc) async {
            final fields = await countThenDeleteItsRow(bloc, counts: 3);
            final updated = bloc.stream.firstWhere(
              (state) =>
                  state.materialCounts.length == 3 &&
                  switch (state.countOnDisplay) {
                    final count? => count.size.id != 'sheet_48x96in',
                    null => false,
                  },
            );
            bloc.add(CalculatorSizePillEdited(fields));
            await updated;
          },
          verify: (bloc) async {
            final stored = await storedSheets();
            expect(
              [
                for (final size in stored)
                  const QuantityFormatter().formatPieceSize(size.piece),
              ],
              ['48in x 108in', '48in x 120in', '48in x 96in'],
            );
            expect(bloc.state.countOnDisplay!.size.id, stored.last.id);
            expect(bloc.state.valueText, '5.63');
          },
        );
      });

      test('the editor reads a field under the unit system in force: 0.4mm '
          'is a size under Imperial and rounds to 0mm under Metric, and a '
          'number with no unit is a size under neither', () {
        final imperial = CalculatorState.initial();
        final metric = tapeState(
          const Tape(
            preferences: CalculatorPreferences(
              system: MeasurementSystem.metric,
            ),
          ),
        );
        expect(imperial.sizeEntryLength('0.4MM'), isNotNull);
        expect(
          metric.sizeEntry('0.4MM'),
          const SizeEntryRefused(
            SizeEntryRefusal.roundsToZero,
            typed: '0.4mm',
            shownAs: '0mm',
          ),
        );
        for (final state in [imperial, metric]) {
          expect(state.sizeEntryLength('1200'), isNull);
          expect(
            state.sizeEntry('1200'),
            const SizeEntryRefused(SizeEntryRefusal.noUnit, typed: '1200'),
          );
        }
        expect(metric.sizeEntryLength('0'), isNull);
        expect(
          metric.sizeEntry('0'),
          const SizeEntryRefused(SizeEntryRefusal.zero),
        );
        expect(
          imperial.sizeEntry('4Feet20CM'),
          const SizeEntryRefused(SizeEntryRefusal.otherSystem),
        );
      });
    });

    test(
      'the initial state is an empty imperial tape with the first group',
      () {
        final state = CalculatorState.initial();
        expect(state.tape, const Tape());
        expect(state.currentGroupIndex, 0);
        expect(state.groupOrder, CalculatorGroupId.defaultOrder);
        expect(state.currentUnitSystem, UnitSystem.imperial);
        expect(state.tape.beingTyped, isNull);
        expect(state.labelKeyId, isNull);
        expect(state.valueText, '');
        expect(state.chipsList, isEmpty);
        expect(state.notice, isNull);
        expect(state.refusal, isNull);
      },
    );

    group('CA-1551: the red Alert "Calculation can\'t be processed" names '
        'the two values that did not fit with their kinds, then the next step '
        '(Section 5.3; decision tree rows 294, 298 and 598; S18, S73)', () {
      const pounds = Weight(7800, unit: Unit.pound);
      const twelveFeet = Length(12 * Length.ticksPerFoot, unit: Unit.foot);
      final labels = CalculatorLabelFormatter(AppLocalizationsEn());

      void type(CalculatorBloc bloc, String keys) {
        for (final key in keys.split(' ')) {
          bloc.add(switch (key) {
            'ft' => const CalculatorUnitSelected(Unit.foot),
            'in' => const CalculatorUnitSelected(Unit.inch),
            'lbs' => const CalculatorKeySelected('lbs'),
            '×' => const CalculatorOperatorPressed(Operator.multiply),
            '÷' => const CalculatorOperatorPressed(Operator.divide),
            '+' => const CalculatorOperatorPressed(Operator.add),
            '−' => const CalculatorOperatorPressed(Operator.subtract),
            '=' => const CalculatorEqualsPressed(),
            '(' => const CalculatorControlActioned(ControlAction.paren),
            '⌫' => const CalculatorControlActioned(ControlAction.delete),
            'C' => const CalculatorControlActioned(ControlAction.clearAll),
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

      String bodyOf(CalculatorState state) => switch (state.toast) {
        final toast? => labels.toastBody(toast),
        null => '',
      };

      blocTest<CalculatorBloc, CalculatorState>(
        '78 Lbs ÷ 12 Feet = lands the Dimension Error chip and the Alert '
        'reads "78lbs is a weight and 12ft is a length. Tap 12ft to change '
        'it." (row 598, case 3; S18)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
        ],
        verify: (bloc) {
          const landed = CalculatorIncompatibleKindsToast(
            left: pounds,
            leftText: '78lbs',
            right: twelveFeet,
            rightText: '12ft',
            insideABracket: false,
          );
          expect(bloc.state.toast, landed);
          expect(labels.toastTitle(landed), "Calculation can't be processed");
          expect(
            bodyOf(bloc.state),
            '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
          );
          expect(bloc.state.valueText, '');
          expect(bloc.state.suggestions, isEmpty);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '12 Feet ÷ 78 Lbs = names the same two values the other way round, '
        'the running result first',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 2 ft ÷ 7 8 lbs ='),
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          '12ft is a length and 78lbs is a weight. Tap 78lbs to change it.',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '( 6 Feet + 2 Lbs then ( ) is refused: the bracket stays open with '
        'everything typed and the Alert reads "6ft is a length and 2lbs is a '
        'weight. Press ⌫ to change 2lbs." (row 598, case 1); ⌫, Feet and ( ) '
        'then close it and the Alert goes',
        build: () => bloc,
        act: (bloc) => type(bloc, '( 6 ft + 2 lbs ( ⌫ ft ('),
        skip: 6,
        expect: () => [
          tapeState(pressed('( 6 ft + 2 lbs')).copyWith(
            refusal: () => pressed('( 6 ft + 2 lbs').pressBracket(),
            toastsRaised: 1,
          ),
          tapeState(pressed('( 6 ft + 2 lbs ⌫')).copyWith(toastsRaised: 1),
          tapeState(pressed('( 6 ft + 2 lbs ⌫ ft')).copyWith(toastsRaised: 1),
          tapeState(pressed('( 6 ft + 2 lbs ⌫ ft (')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.tape.openBracket, isNull);
          expect(bloc.state.valueText, '8ft 0in');
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the bracket Alert names the value just typed and the running result '
        'inside the bracket',
        build: () => bloc,
        act: (bloc) => type(bloc, '( 6 ft + 2 lbs ('),
        verify: (bloc) {
          expect(bloc.state.tape.openBracket, isNotNull);
          expect(
            bodyOf(bloc.state),
            '6ft is a length and 2lbs is a weight. Press ⌫ to change 2lbs.',
          );
        },
      );

      for (final (keys, body) in const [
        (
          '1 + ( 1 ft + 2 (',
          '1ft has a unit and 2 has none. Press ⌫ to change 2.',
        ),
        ('( 1 ft + 2 =', '1ft has a unit and 2 has none. Press ⌫ to change 2.'),
        (
          '( 2 + 3 ft (',
          '2 has no unit and 3ft has a unit. Press ⌫ to change 3ft.',
        ),
        (
          '( 2 + 3 + 3 ft (',
          '5 has no unit and 3ft has a unit. Press ⌫ to change 3ft.',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys keeps the bracket open and the Alert says which value has no '
          'unit: "$body" (rows 294 and 598, case 2)',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) {
            expect(bloc.state.refusal, isA<TapeBracketFailed>());
            expect(bloc.state.tape.openBracket, isNotNull);
            expect(bodyOf(bloc.state), body);
          },
        );
      }

      for (final (keys, body, edge) in const [
        (
          '6 ft + 2 ft + 2 lbs =',
          '8ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a worked-out length drops its 0in part (Q56)',
        ),
        (
          '6 ft + 2 ft 1 0 in + 2 lbs =',
          '8ft 10in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a worked-out 10in keeps its inches',
        ),
        (
          '7 8 + 1 2 ft =',
          '78 has no unit and 12ft has a unit. Tap 12ft to change it.',
          'a number with no unit first (S73)',
        ),
        (
          '7 8 lbs ÷ 1 2 ft + 3 =',
          '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
          'the step that failed, not the last value typed',
        ),
        (
          '1 2 ft + ( 2 lbs + 3 lbs ( =',
          '12ft is a length and (2lbs+3lbs) is a weight. Tap (2lbs+3lbs) to '
              'change it.',
          'a closed bracket as the tape writes it',
        ),
        (
          '6 ft 0 in + 2 lbs =',
          '6ft 0in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed 0in stays, as the tape writes it',
        ),
        (
          '2 . 5 ft + 2 lbs =',
          '2.5ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed decimal as the tape writes it',
        ),
        (
          '0 ft + 2 lbs =',
          '0ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'zero typed',
        ),
        (
          '6 ft − 6 ft + 2 lbs =',
          '0ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'zero worked out',
        ),
        (
          '2 ft − 6 ft + 2 lbs =',
          '-4ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a negative result',
        ),
        (
          '0 . 0 0 0 1 in + 2 lbs =',
          '0.0001in is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a typed value that shows as 0',
        ),
        (
          '0 . 0 0 0 1 in + 0 . 0 0 0 1 in + 2 lbs =',
          '0ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a worked-out value that shows as 0',
        ),
        (
          '1 9 9 9 9 9 9 9 ft + 1 9 9 9 9 9 9 9 ft + 2 lbs =',
          '39999998ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a result above 19,999,999.99 as the tape writes that result',
        ),
        (
          '9 9 9 9 9 9 9 9 9 9 9 9 9 9 9 lbs ÷ 2 ft =',
          '999999999999999lbs is a weight and 2ft is a length. Tap 2ft to '
              'change it.',
          'the largest number the entry takes',
        ),
        (
          '[Length] 2 2 ft ÷ 2 lbs =',
          '22ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
          'a named value first, written as its chip writes its value',
        ),
        (
          '2 lbs + [Length] 2 2 ft =',
          '2lbs is a weight and 22ft is a length. Tap 22ft to change it.',
          'a named value joined',
        ),
        (
          '[Pitch] 3 0 × 2 ft =',
          '30° is an angle and 2ft is a length. Tap 2ft to change it.',
          'Pitch × length is a Dimension Error (row 301) with the one body of '
              'row 598, not a Run prompt',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys reads "$body": $edge',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) => expect(bodyOf(bloc.state), body),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        '5 Lbs + ATAN 16 ÷ 12 = names the Arctangent worked out across its ÷ '
        'as an angle: "5lbs is a weight and 53.13° is an angle."',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 lbs + [ATAN] 1 6 ÷ 1 2 ='),
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          startsWith('5lbs is a weight and 53.13° is an angle. '),
        ),
      );

      test('Calc 8ft 0in carried on to + 2 Lbs = reads 8ft too: a result on '
          'the tape is worked out, so its 0in part drops (Q56)', () {
        expect(
          bodyOf(
            tapeState(
              pressed('6 ft + 2 ft = + 2 lbs ='),
            ).copyWith(landedAnError: true),
          ),
          '8ft is a length and 2lbs is a weight. Tap 2lbs to change it.',
        );
      });

      blocTest<CalculatorBloc, CalculatorState>(
        'a second = has nothing more to land, and raises the same Alert again',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = ='),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(
            refusal: () => const TapeRefused(TapeRefusal.nothingToCompute),
            toastsRaised: 2,
          ),
        ],
        verify: (bloc) => expect(
          bodyOf(bloc.state),
          '78lbs is a weight and 12ft is a length. Tap 12ft to change it.',
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '⌫ after the error chip removes it and the Alert with it, and C '
        'after it clears the tape and the Alert',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = ⌫ C'),
        skip: 8,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft = ⌫')).copyWith(toastsRaised: 1),
          const CalculatorState(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'C straight after the error chip clears the tape and the Alert',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = C'),
        skip: 7,
        expect: () => [
          tapeState(
            pressed('7 8 lbs ÷ 1 2 ft ='),
          ).copyWith(toastsRaised: 1, landedAnError: true),
          const CalculatorState(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'only the key that lands the error chip raises the Alert: 78 Lbs ÷ '
        '12 Feet =, then 5 banks the tape, and Undo brings the error tape '
        'back with no Alert, since no key landed it',
        build: () => bloc,
        act: (bloc) async {
          type(bloc, '7 8 lbs ÷ 1 2 ft = 5');
          await bloc.stream.firstWhere((state) => state.bankedTape != null);
          bloc.add(const CalculatorUndoPressed());
        },
        skip: 10,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(toastsRaised: 2),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a strip chip no longer offered, accepted after the error chip, '
        'lands nothing and does not raise the Alert again',
        build: () => bloc,
        act: (bloc) => bloc
          ..add(const CalculatorDigitPressed('7'))
          ..add(const CalculatorDigitPressed('8'))
          ..add(const CalculatorKeySelected('lbs'))
          ..add(const CalculatorOperatorPressed(Operator.divide))
          ..add(const CalculatorDigitPressed('1'))
          ..add(const CalculatorDigitPressed('2'))
          ..add(const CalculatorUnitSelected(Unit.foot))
          ..add(const CalculatorEqualsPressed())
          ..add(
            const CalculatorSuggestionAccepted(
              CalculatorSuggestion(
                key: Tape.calcKey,
                value: Scalar(5),
                kind: CalculatorSuggestionKind.runningTotal,
                text: '5',
              ),
            ),
          ),
        skip: 8,
        expect: () => [
          tapeState(pressed('7 8 lbs ÷ 1 2 ft =')).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(bloc.state.toast, isNull),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'tapping a chip of the failed step and tapping it again with nothing '
        'changed lands nothing, so the Alert does not come back (S66)',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = tap:0 tap:0 tap:1 tap:1'),
        skip: 7,
        expect: () => [
          for (final keys in ['=', 'tap:0', 'tap:0', 'tap:1', 'tap:1'])
            isA<CalculatorState>().having(
              (state) => state.toastsRaised,
              'toastsRaised after $keys',
              1,
            ),
        ],
        verify: (bloc) {
          expect(bloc.state.tape.chips.last, isA<ErrorChip>());
          expect(bloc.state.toast, isNull);
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'in a chip edit the Alert names the edited chip: 10 Feet + 2 Feet =, '
        'tap 10ft, ⌫ ⌫ ⌫, 5, then Lbs is refused inside the edit with the chip '
        'kept open and the Alert "5lbs is a weight and 2ft is a length. Press '
        '⌫ to change 5lbs.", and Feet then gives Calc 7ft 0in (rows 416 and '
        '598, case 4)',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 lbs ft'),
        skip: 12,
        expect: () => [
          isA<CalculatorState>()
              .having(
                (state) => state.refusal,
                'refusal',
                isA<TapeEditFailed>(),
              )
              .having((state) => state.refusedUnit, 'refusedUnit', Unit.pound)
              .having((state) => state.toastsRaised, 'toastsRaised', 1)
              .having((state) => state.tape.editing!.index, 'editing', 0),
          tapeState(
            pressed('1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 ft'),
          ).copyWith(toastsRaised: 1),
        ],
        verify: (bloc) => expect(
          bloc.state.tape.chips.last,
          const ResultChip(
            key: Tape.calcKey,
            value: Length(7 * Length.ticksPerFoot, unit: Unit.footInch),
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'the refused unit inside the edit raises the Alert with both values '
        'and the ⌫ ending',
        build: () => bloc,
        act: (bloc) => type(bloc, '1 0 ft + 2 ft = tap:0 ⌫ ⌫ ⌫ 5 lbs'),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorIncompatibleKindsToast(
              left: Weight(500, unit: Unit.pound),
              leftText: '5lbs',
              right: Length(2 * Length.ticksPerFoot, unit: Unit.foot),
              rightText: '2ft',
              insideABracket: false,
              editedText: '5lbs',
            ),
          );
          expect(
            bodyOf(bloc.state),
            '5lbs is a weight and 2ft is a length. Press ⌫ to change 5lbs.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'when the edited chip is the first value, {A} is the value it is '
        'joined to: 2 Feet + 5 Feet =, 2ft edited into 2lbs, reads "2lbs is a '
        'weight and 5ft is a length. Press ⌫ to change 2lbs." (row 598, '
        'updated 2026-12-11, K12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '2 ft + 5 ft = tap:0 ⌫ lbs'),
        verify: (bloc) {
          expect(bloc.state.tape.editing!.index, 0);
          expect(
            bodyOf(bloc.state),
            '2lbs is a weight and 5ft is a length. Press ⌫ to change 2lbs.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'when the edit breaks a later step, the body shows where the number '
        'comes from: 6 Feet × 2 + 3 Feet =, 6ft edited into 6lbs, reads "6lbs '
        '× 2 is 12lbs, a weight. 3ft is a length. Press ⌫ to change 6lbs." '
        '(row 598, updated 2026-12-11, K12)',
        build: () => bloc,
        act: (bloc) => type(bloc, '6 ft × 2 + 3 ft = tap:0 ⌫ lbs'),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            const CalculatorIncompatibleKindsToast(
              left: Weight(1200, unit: Unit.pound),
              leftText: '12lbs',
              right: Length(3 * Length.ticksPerFoot, unit: Unit.foot),
              rightText: '3ft',
              insideABracket: false,
              editedText: '6lbs',
              leftSource: '6lbs × 2',
            ),
          );
          expect(
            bodyOf(bloc.state),
            '6lbs × 2 is 12lbs, a weight. 3ft is a length. Press ⌫ to change '
            '6lbs.',
          );
        },
      );

      for (final (keys, body) in const [
        (
          '6 ft × 2 + 3 ft = tap:1 ⌫ 2 ft',
          '6ft × 2ft is 12ft², an area. 3ft is a length. Press ⌫ to change '
              '2ft.',
        ),
        (
          '6 ft × 2 + 3 ft = tap:2 ⌫ lbs',
          '12ft is a length and 3lbs is a weight. Press ⌫ to change 3lbs.',
        ),
        (
          '6 ft + 2 ft + 3 ft = tap:1 ⌫ lbs',
          '6ft is a length and 2lbs is a weight. Press ⌫ to change 2lbs.',
        ),
        (
          '( 1 ft + 2 ft ( × 2 + 3 ft = tap:1 ⌫ 2 ft',
          '(1ft+2ft) × 2ft is 6ft², an area. 3ft is a length. Press ⌫ to '
              'change 2ft.',
        ),
      ]) {
        blocTest<CalculatorBloc, CalculatorState>(
          '$keys reads "$body": the edited chip in the middle of {A}, the '
          'edited chip as the value joined to a worked-out {A}, the edited '
          'chip as the value joined to a typed first value, and a worked-out '
          '{A} that starts with a closed bracket',
          build: () => bloc,
          act: (bloc) => type(bloc, keys),
          verify: (bloc) => expect(bodyOf(bloc.state), body),
        );
      }

      blocTest<CalculatorBloc, CalculatorState>(
        'a worked-out {A} that starts with a carried Calc writes it without '
        'its 0in part, as every worked-out value is (Q56): 2 Feet + 3 Feet =, '
        '× 2 + 3 Feet =, ×2 edited into ×2ft reads "5ft × 2ft is 10ft², an '
        'area. 3ft is a length. Press ⌫ to change 2ft." (row 598, K12)',
        build: () => bloc,
        act: (bloc) async {
          final told = bloc.stream.firstWhere(
            (state) => state.toast is CalculatorIncompatibleKindsToast,
          );
          type(bloc, '2 ft + 3 ft = × 2 + 3 ft = tap:1 ⌫ 2 ft');
          expect(
            bodyOf(await told),
            '5ft × 2ft is 10ft², an area. 3ft is a length. Press ⌫ to change '
            '2ft.',
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '78 Lbs ÷ 12 Feet =, then tapping 78lbs, ⌫ ⌫ ⌫, 5 and closing the '
        'edit on a step that still fails: the edit lands the error chip '
        'again with no Alert, and no key of the edit raises one',
        build: () => bloc,
        act: (bloc) => type(bloc, '7 8 lbs ÷ 1 2 ft = tap:0 ⌫ ⌫ ⌫ 5 tap:0'),
        skip: 8,
        expect: () => [
          for (final keys in [
            'tap:0',
            'tap:0 ⌫',
            'tap:0 ⌫ ⌫',
            'tap:0 ⌫ ⌫ ⌫',
            'tap:0 ⌫ ⌫ ⌫ 5',
            'tap:0 ⌫ ⌫ ⌫ 5 tap:0',
          ])
            isA<CalculatorState>()
                .having((state) => state.toast, 'toast after $keys', isNull)
                .having((state) => state.toastsRaised, 'toastsRaised', 1),
        ],
        verify: (bloc) => expect(
          bloc.state.tape.chips.last,
          const ErrorChip(
            CalculationError.dimensionError,
            replacesAResult: true,
          ),
        ),
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'an edit that fixes the units removes the error chip with no Alert: '
        'tap ÷12ft, ⌫ ⌫ ⌫, 12, Lbs, and tap it again (Section 5.3, "How to '
        'recover")',
        build: () => bloc,
        act: (bloc) =>
            type(bloc, '7 8 lbs ÷ 1 2 ft = tap:1 ⌫ ⌫ ⌫ 1 2 lbs tap:1'),
        verify: (bloc) {
          expect(bloc.state.toast, isNull);
          expect(bloc.state.tape.chips.last, isA<ResultChip>());
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        'a division by zero has its own error: 5 ÷ ( 2 − 2 ) = lands its '
        'error chip with no "Calculation can\'t be processed" Alert, and '
        'neither does ( 1 ÷ 0 then = (Section 5.3, "Division by zero")',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 ÷ ( 2 − 2 ( = C ( 1 ÷ 0 ='),
        verify: (bloc) {
          expect(
            bloc.state.toast,
            isNot(isA<CalculatorIncompatibleKindsToast>()),
          );
          expect(
            bloc.state.refusal,
            isA<TapeBracketFailed>().having(
              (refused) => refused.failure.error,
              'error',
              CalculationError.divisionByZero,
            ),
          );
        },
      );

      blocTest<CalculatorBloc, CalculatorState>(
        '5 ÷ ( 2 − 2 ) = lands a Division by zero chip and no Alert of this '
        'kind',
        build: () => bloc,
        act: (bloc) => type(bloc, '5 ÷ ( 2 − 2 ( ='),
        verify: (bloc) {
          expect(bloc.state.tape.chips.last, isA<ErrorChip>());
          expect(
            bloc.state.tape.failedStep,
            isA<ChainFailed>().having(
              (failed) => failed.error,
              'error',
              CalculationError.divisionByZero,
            ),
          );
          expect(
            bloc.state.toast,
            isNot(isA<CalculatorIncompatibleKindsToast>()),
          );
        },
      );
    });
  });
}
