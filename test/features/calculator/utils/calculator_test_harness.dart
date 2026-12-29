import 'dart:async';

import 'package:construculator/features/calculator/data/data_source/powersync_local_group_order_data_source.dart';
import 'package:construculator/features/calculator/data/repositories/calculator_preferences_repository_impl.dart';
import 'package:construculator/features/calculator/data/repositories/group_order_repository_impl.dart';
import 'package:construculator/features/calculator/domain/usecases/add_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/bank_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_calculation_session_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/delete_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_cost_rate_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_material_size_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/update_waste_factor_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_history_usecase.dart';
import 'package:construculator/features/calculator/domain/usecases/watch_trade_stores_usecase.dart';
import 'package:construculator/features/calculator/presentation/bloc/calculator_bloc/calculator_bloc.dart';
import 'package:construculator/features/calculator/testing/fake_calculator_rates_repository.dart';
import 'package:construculator/features/calculator/testing/fake_trade_stores_repository.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/data/models/auth_user.dart';
import 'package:construculator/libraries/auth/domain/types/auth_types.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_manager.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_notifier.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/calculation/testing/fake_calculation_session_repository.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_trade_stores_database.dart';

/// The calculator's real chain over the auth fakes, for the page and bloc
/// tests: the settings repository reads the signed-in profile from
/// [authRepository] and [authManager], exactly as the module wires it, and
/// [createBloc] builds the bloc the page owns.
///
/// Nothing is signed in until [signIn] is called, so the repository emits
/// the defaults and a save answers with an auth failure, as it does for a
/// signed-out user.
class CalculatorTestHarness {
  /// A harness over [stores] and [history] when the test hands its own in,
  /// else over fresh fakes the harness disposes.
  CalculatorTestHarness({
    FakeTradeStoresRepository? stores,
    FakeCalculationSessionRepository? history,
    FakeCalculatorRatesRepository? rates,
  }) : _ownsStores = stores == null,
       stores = stores ?? FakeTradeStoresRepository(),
       _ownsHistory = history == null,
       history = history ?? FakeCalculationSessionRepository(),
       _ownsRates = rates == null,
       rates = rates ?? FakeCalculatorRatesRepository();

  /// A harness the current test disposes when it ends.
  factory CalculatorTestHarness.disposedAfterTest({
    FakeTradeStoresRepository? stores,
    FakeCalculationSessionRepository? history,
    FakeCalculatorRatesRepository? rates,
  }) {
    final harness = CalculatorTestHarness(
      stores: stores,
      history: history,
      rates: rates,
    );
    addTearDown(harness.dispose);
    return harness;
  }

  final FakeClockImpl clock = FakeClockImpl();
  late final FakeAuthNotifier authNotifier = FakeAuthNotifier();
  late final FakeAuthRepository authRepository = FakeAuthRepository(
    clock: clock,
  );
  late final FakeAuthManager authManager = FakeAuthManager(
    authNotifier: authNotifier,
    authRepository: authRepository,
    wrapper: FakeSupabaseWrapper(clock: clock),
    clock: clock,
  );

  /// The sign-in check, finished for whoever [authManager] has signed in,
  /// as the module's check is once the app has started.
  late final FakeActiveUserProvider activeUserProvider = FakeActiveUserProvider(
    userIdOf: () => authManager.getCurrentCredentials().data?.id,
  );

  /// The real repository over the fakes.
  // ignore: no_direct_instantiation
  late final CalculatorPreferencesRepositoryImpl repository =
      CalculatorPreferencesRepositoryImpl(
        authNotifier: authNotifier,
        authManager: authManager,
        activeUserProvider: activeUserProvider,
      );

  /// The trade stores, showing Appendix B's defaults until a test changes
  /// them, behind the sheet counts.
  final FakeTradeStoresRepository stores;

  /// History, the calculation library's fake, that a finished tape is banked
  /// to and Undo takes it out of again, and that the history stage reads
  /// back dated by the fake's write stamp, so a banked tape's card reads
  /// "Today".
  final FakeCalculationSessionRepository history;

  /// The rates a value is priced at, the calculator's fake: none, as for a
  /// new account, until a test hands in a store with prices or saves one.
  final FakeCalculatorRatesRepository rates;

  final bool _ownsHistory;

  final bool _ownsRates;

  final bool _ownsStores;

  /// The fake database behind [groupOrder], empty until the bloc saves a
  /// drag.
  final FakeTradeStoresDatabase groupOrderDatabase = FakeTradeStoresDatabase();

  /// The real repository of the order of the function-key groups this phone
  /// keeps, over [groupOrderDatabase], so the keyboard opens in Appendix B's
  /// order.
  // ignore: no_direct_instantiation
  late final GroupOrderRepositoryImpl groupOrder = GroupOrderRepositoryImpl(
    // ignore: no_direct_instantiation
    dataSource: PowerSyncLocalGroupOrderDataSource(
      database: groupOrderDatabase,
    ),
    clock: clock,
    defaultOrder: CalculatorGroupId.defaultOrder,
  );

  /// A bloc over [repository] and [stores], as the page's factory builds
  /// one.
  // ignore: no_direct_instantiation
  CalculatorBloc createBloc() => CalculatorBloc(
    preferencesRepository: repository,
    // ignore: no_direct_instantiation
    tradeStores: WatchTradeStoresUseCase(repository: stores, rates: rates),
    // ignore: no_direct_instantiation
    deleteMaterialSize: DeleteMaterialSizeUseCase(repository: stores),
    // ignore: no_direct_instantiation
    addMaterialSize: AddMaterialSizeUseCase(repository: stores),
    // ignore: no_direct_instantiation
    updateMaterialSize: UpdateMaterialSizeUseCase(repository: stores),
    // ignore: no_direct_instantiation
    updateCostRate: UpdateCostRateUseCase(repository: rates),
    // ignore: no_direct_instantiation
    updateWasteFactor: UpdateWasteFactorUseCase(repository: stores),
    // ignore: no_direct_instantiation
    bankSession: BankCalculationSessionUseCase(repository: history),
    // ignore: no_direct_instantiation
    deleteSession: DeleteCalculationSessionUseCase(repository: history),
    // ignore: no_direct_instantiation
    watchHistory: WatchHistoryUseCase(
      repository: history,
      clock: FakeClockImpl(history.now),
    ),
    groupOrder: groupOrder,
  );

  /// A signed-in profile whose calculator settings are [preferences], as
  /// the profile's `user_preferences` holds them.
  User userWith(Map<String, dynamic> preferences) => User(
    id: 'user-1',
    credentialId: 'cred-1',
    email: 'cred-1@example.com',
    firstName: 'Jane',
    lastName: 'Smith',
    professionalRole: 'Estimator',
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
    userStatus: UserProfileStatus.active,
    userPreferences: preferences,
  );

  /// Signs [user] in before the repository looks, as it is when the
  /// calculator opens after login: the notifier announces nothing.
  void signIn(User user) {
    authRepository.setUserProfile(user);
    authManager.setCurrentCredential(
      UserCredential(
        id: user.credentialId ?? '',
        email: user.email,
        metadata: {},
        createdAt: DateTime(2026, 1, 1),
      ),
    );
  }

  /// Announces a profile change, as a sync from another device arrives:
  /// the profile [user] now holds, or a sign-out for `null`.
  void announce(User? user) {
    if (user != null) authRepository.setUserProfile(user);
    authNotifier.emitUserProfileChanged(user);
  }

  /// Ends the repositories, the stores, history and the notifier.
  void dispose() {
    repository.dispose();
    groupOrder.dispose();
    unawaited(groupOrderDatabase.closeChanges());
    if (_ownsStores) stores.dispose();
    if (_ownsRates) rates.dispose();
    if (_ownsHistory) history.dispose();
    authNotifier.dispose();
  }
}

/// A bloc over a fresh harness with nothing signed in, for tests that only
/// need the calculator to render, over the test's own [stores] when it hands
/// them in. The harness is disposed when the test ends.
CalculatorBloc calculatorBlocForTests({
  FakeTradeStoresRepository? stores,
  FakeCalculationSessionRepository? history,
  FakeCalculatorRatesRepository? rates,
}) => CalculatorTestHarness.disposedAfterTest(
  stores: stores,
  history: history,
  rates: rates,
).createBloc();
