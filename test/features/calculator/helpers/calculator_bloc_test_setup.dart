import 'dart:async';

import 'package:auto_injector/auto_injector.dart';
import 'package:construculator/features/calculator/calculator_module.dart';
import 'package:construculator/features/calculator/data/data_source/powersync_local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/models/trade_store_seeds.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/domain/entities/trade_store_entities.dart';
import 'package:construculator/features/calculator/domain/repositories/group_order_repository.dart';
import 'package:construculator/features/calculator/domain/repositories/trade_stores_repository.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/interfaces/auth_manager.dart';
import 'package:construculator/libraries/auth/interfaces/auth_notifier.dart';
import 'package:construculator/libraries/calculation/domain/entities/calculation_session.dart';
import 'package:construculator/libraries/calculation/domain/repositories/calculation_session_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/calculator_engine/calculator_engine.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/start_test_session.dart';
import '../utils/calculator_test_harness.dart';
import 'fake_trade_stores_database.dart';

/// The calculation library's fake history with a gate on its writes: while
/// [gate] is set, a bank waits for it, so a test can press keys, or leave
/// the calculator, before the store has answered.
class GatedHistory extends FakeCalculationSessionRepository {
  /// Holds every bank back until it completes; `null` lets banks through.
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

/// The trade stores fake with a gate on its size watches: while [gate] is
/// set, a watch opened then waits for it.
class GatedStores extends FakeTradeStoresRepository {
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

/// The auth and settings fakes behind [bloc], new for every test.
late CalculatorTestHarness harness;

/// An empty tape under the metric system.
const metric = Tape(
  preferences: CalculatorPreferences(system: MeasurementSystem.metric),
);

/// The trade stores [bloc] watches, new for every test.
late GatedStores stores;

/// The history [bloc] banks to, new for every test.
late GatedHistory history;

/// The clock the calculator reads, new for every test.
late FakeClockImpl clock;

/// The database behind [groupOrder], new for every test.
late FakeTradeStoresDatabase groupOrderDatabase;

/// The order of the function-key groups [bloc] reads and writes.
late GroupOrderRepositoryImpl groupOrder;

/// The bloc under test, built by the module over the fakes above.
late CalculatorBloc bloc;

/// Registers the set-up and the tear-down every calculator bloc test file
/// shares; call it first in `main`.
void setUpCalculatorBloc() {
  AutoInjector? modularRoot;

  // The real chain from the module: the bloc over the settings repository
  // over the auth fakes, with the harness's fakes in place of the
  // bootstrap's so a test can sign a profile in and announce changes.
  setUp(() {
    harness = CalculatorTestHarness();
    Modular.init(CalculatorModule(FakeAppBootstrapFactory.create()));
    modularRoot ??= Modular.get<AutoInjector>();
    startTestSession();
    Modular.replaceInstance<AuthNotifier>(harness.authNotifier);
    Modular.replaceInstance<AuthManager>(harness.authManager);
    Modular.replaceInstance<ActiveUserProvider>(harness.activeUserProvider);
    stores = GatedStores();
    // TODO: [CA-1536] Build the bloc over the real TradeStoresRepositoryImpl
    // and a fake database, as the use case tests do.
    // https://ripplearc.youtrack.cloud/issue/CA-1536
    Modular.replaceInstance<TradeStoresRepository>(stores);
    history = GatedHistory();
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
}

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

/// The state the bloc emits with [tape] on the display, and [notice] with it.
CalculatorState tapeState(Tape tape, {TapeNotice? notice}) =>
    CalculatorState(tape: tape, notice: notice);

/// The tape an operator opens after the result [finished] ends on (rule
/// 4.9): the result carried forward as a Calc chip, then [keys].
Tape carriedForward(String finished, String keys) => pressed(
  keys,
  tape: Tape(
    chips: [
      switch (pressed(finished).chips.last) {
        ResultChip(:final value) => ResultChip(key: Tape.calcKey, value: value),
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
    densities: [
      for (final density in TradeStoreSeeds.densities)
        NamedDensity(
          name: density.name,
          poundsPerCubicYard: density.poundsPerCubicYard,
        ),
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
