import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/estimation/data/data_source/interfaces/your_rates_data_source.dart';
import 'package:construculator/features/estimation/data/data_source/local_your_rates_data_source.dart';
import 'package:construculator/features/estimation/domain/entities/cost_item_entity.dart';
import 'package:construculator/features/estimation/domain/repositories/your_rates_repository.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/your_rates_bloc/your_rates_bloc.dart';
import 'package:construculator/libraries/auth/check/interfaces/check_finished_state.dart';
import 'package:construculator/libraries/auth/check/testing/fake_active_user_provider.dart';
import 'package:construculator/libraries/company/domain/current_company_resolver.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_user.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_your_rates_database.dart';
import '../../../../utils/start_test_session.dart';

void main() {
  group('YourRatesBloc', () {
    late YourRatesBloc bloc;
    late FakeSupabaseWrapper fakeSupabaseWrapper;
    late FakeYourRatesDatabase database;

    Map<String, dynamic> row({
      required String id,
      String category = 'equipment',
      String itemName = 'Excavator',
      String savedAt = '2026-01-01T00:00:00.000Z',
      String? entryLabel,
    }) {
      return {
        'id': id,
        'company_id': 'company-1',
        'category': category,
        'item_name': itemName,
        'rate_amount': 250.0,
        'rate_currency': 'USD',
        'unit': 'days',
        'equipment_method': 'day',
        'entry_label': entryLabel,
        'saved_at': savedAt,
        'created_at': savedAt,
        'updated_at': savedAt,
      };
    }

    YourRateEntry entry({String? entryLabel}) => YourRateEntry(
      id: '',
      companyId: 'company-1',
      itemName: 'Excavator',
      category: CostItemType.equipment,
      rate: const Money(amount: 250.0),
      savedAt: DateTime.parse('2026-01-01T00:00:00.000Z'),
      equipmentMethod: EquipmentPricingMethod.day,
      entryLabel: entryLabel,
    );

    setUpAll(() {
      database = FakeYourRatesDatabase();
      Modular.init(
        EstimationModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
          ),
        ),
      );
      Modular.replaceInstance<ActiveUserProvider>(
        FakeActiveUserProvider(
          userIdOf: () => Modular.get<SupabaseWrapper>().currentUser?.id,
        ),
      );
      startTestSession();
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(database);
      fakeSupabaseWrapper =
          Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    });

    tearDownAll(() {
      Modular.dispose();
    });

    setUp(() {
      fakeSupabaseWrapper.reset();
      database.reset();
      // CurrentCompanyResolverImpl caches its result for the resolver's own
      // lifetime, which outlives a single test here (it's a lazy singleton
      // shared across this file's setUpAll'd Modular instance) — clear it so
      // each test starts from a fresh, un-resolved session.
      Modular.get<CurrentCompanyResolver>().clearCache();
      fakeSupabaseWrapper.setRpcResponse(
        DatabaseConstants.getMyCompanyIdRpcFunction,
        'company-1',
      );
      bloc = Modular.get<YourRatesBloc>();
    });

    tearDown(() {
      bloc.close();
    });

    test('initial state is YourRatesLoading', () {
      expect(bloc.state, isA<YourRatesLoading>());
    });

    group('with no signal', () {
      final user = FakeUser(id: 'user-1', createdAt: '2026-01-01T00:00:00Z');

      Future<void> goOffline() async {
        await Modular.get<CurrentCompanyResolver>().clearCache();
        database.keepCompanyOnPhone(userId: user.id, companyId: 'company-1');
        fakeSupabaseWrapper
          ..setCurrentUser(user)
          ..shouldThrowOnRpc = true
          ..rpcExceptionType = SupabaseExceptionType.socket;
      }

      blocTest<YourRatesBloc, YourRatesState>(
        'recents still show the saved prices',
        setUp: () async {
          await goOffline();
          database.seedRows([
            row(id: 'r1', savedAt: '2026-01-01T00:00:00.000Z'),
            row(id: 'r2', savedAt: '2026-01-05T00:00:00.000Z'),
          ]);
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having(
            (s) => s.recents.map((e) => e.id).toList(),
            'recents',
            ['r2', 'r1'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'search still finds the saved prices',
        setUp: () async {
          await goOffline();
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('excav', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>()
              .having(
                (s) => s.results.map((e) => e.itemName).toList(),
                'results',
                ['Excavator'],
              )
              .having((s) => s.query, 'query', 'excav'),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a price saved now is in the next recents list at once',
        setUp: goOffline,
        build: () => bloc,
        act: (bloc) async {
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
          bloc.add(const YourRatesRefreshRecents(CostItemType.equipment));
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveSucceeded>(),
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having(
            (s) => s.recents.map((e) => e.itemName).toList(),
            'recents',
            [entry().itemName],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a second unlabeled price under a name that already has a labeled '
        'price still asks for a label',
        setUp: () async {
          await goOffline();
          database.seedRows([row(id: 'r1', entryLabel: 'Supplier A')]);
        },
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveCollision>()],
        verify: (_) {
          expect(database.insertedRows, isEmpty);
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a save that names the saved row to replace changes its price instead '
        'of asking again',
        setUp: () async {
          await goOffline();
          database.seedRows([row(id: 'r1')]);
        },
        build: () => bloc,
        act: (bloc) async {
          bloc.add(
            YourRatesSaveRequested(
              entry().copyWith(rate: const Money(amount: 300.0)),
              replacesRateId: 'r1',
            ),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
          bloc.add(const YourRatesRefreshRecents(CostItemType.equipment));
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveSucceeded>(),
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having(
            (s) => s.recents.map((e) => (e.id, e.rate.amount)).toList(),
            'recents',
            [('r1', 300.0)],
          ),
        ],
      );
    });

    group('YourRatesRefreshRecents', () {
      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Loaded with at most 4 recents, most recent first',
        setUp: () {
          database.seedRows([
            row(id: 'r1', savedAt: '2026-01-01T00:00:00.000Z'),
            row(id: 'r2', savedAt: '2026-01-05T00:00:00.000Z'),
            row(id: 'r3', savedAt: '2026-01-03T00:00:00.000Z'),
            row(id: 'r4', savedAt: '2026-01-02T00:00:00.000Z'),
            row(id: 'r5', savedAt: '2026-01-04T00:00:00.000Z'),
          ]);
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having(
            (s) => s.recents.map((e) => e.id).toList(),
            'recents',
            ['r2', 'r5', 'r3', 'r4'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Error on failure',
        setUp: () {
          database.getAllError = StateError('database locked');
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesError>().having(
            (s) => (s.failure as EstimationFailure).errorType,
            'errorType',
            EstimationErrorType.unexpectedDatabaseError,
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'never returns another company\'s rows, even though both share the '
        'same item name',
        setUp: () {
          database.seedRows([
            row(id: 'mine', savedAt: '2026-01-01T00:00:00.000Z'),
            {...row(id: 'theirs'), 'company_id': 'company-2'},
          ]);
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having(
            (s) => s.recents.map((e) => e.id).toList(),
            'recents',
            ['mine'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Loaded with no recents when the caller has no '
        'company yet, without querying the repository',
        setUp: () {
          fakeSupabaseWrapper.setRpcResponse(
            DatabaseConstants.getMyCompanyIdRpcFunction,
            null,
          );
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having((s) => s.recents, 'recents', isEmpty),
        ],
        verify: (_) {
          expect(database.getAllCalls, isEmpty);
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Error when the company id itself fails to '
        'resolve',
        setUp: () {
          fakeSupabaseWrapper.shouldThrowOnRpc = true;
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesError>()],
      );
    });

    group('YourRatesRefreshRecents after a failed read', () {
      const failure = EstimationFailure(
        errorType: EstimationErrorType.unexpectedError,
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Retrying then Loaded when the read works the second time',
        setUp: () {
          database.seedRows([row(id: 'r1')]);
        },
        build: () => bloc,
        seed: () => const YourRatesError(failure),
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [isA<YourRatesRetrying>(), isA<YourRatesLoaded>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Retrying then Error when the read fails again',
        setUp: () {
          database.getAllError = StateError('database locked');
        },
        build: () => bloc,
        seed: () => const YourRatesError(failure),
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [isA<YourRatesRetrying>(), isA<YourRatesError>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading, not Retrying, when the last read worked',
        build: () => bloc,
        seed: () => const YourRatesLoaded([]),
        act: (bloc) =>
            bloc.add(const YourRatesRefreshRecents(CostItemType.equipment)),
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesLoaded>()],
      );
    });

    group('YourRatesRecentsQueried', () {
      // ignore: no_direct_instantiation, reason: needs queryDebounce: Duration.zero, which Modular's registration can't supply per-test
      YourRatesBloc zeroDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: Duration.zero,
      );

      // ignore: no_direct_instantiation, reason: needs a debounce far longer than the test, which Modular's registration can't supply per-test
      YourRatesBloc longDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: const Duration(days: 1),
      );

      void seedRates() {
        database.seedRows([
          row(id: 'r1', itemName: 'Excavator'),
          row(id: 'r2', itemName: 'Bulldozer'),
        ]);
      }

      blocTest<YourRatesBloc, YourRatesState>(
        'a typed query emits Loading then the matching SearchResults',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Excavator'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a blank query brings the recents back',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(const YourRatesRecentsQueried('  ', CostItemType.equipment));
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesLoaded>().having((s) => s.recents.length, 'recents', 2),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'clearing the box drops a search that is still waiting out its debounce',
        setUp: seedRates,
        build: longDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          bloc.add(const YourRatesRecentsQueried('', CostItemType.equipment));
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesLoaded>()],
      );
    });

    group('YourRatesRecentsQueried against a running read', () {
      // ignore: no_direct_instantiation, reason: needs queryDebounce: Duration.zero, which Modular's registration can't supply per-test
      YourRatesBloc zeroDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: Duration.zero,
      );

      // ignore: no_direct_instantiation, reason: needs a debounce far longer than the test, which Modular's registration can't supply per-test
      YourRatesBloc longDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: const Duration(days: 1),
      );

      void seedRates() {
        database.seedRows([
          row(id: 'r1', itemName: 'Excavator'),
          row(id: 'r2', itemName: 'Bulldozer'),
        ]);
      }

      // Holds every phone read until the test completes the gate, so a read
      // is known to be running while a newer event arrives.
      Completer<void> holdReads() {
        final gate = Completer<void>();
        database.getAllGate = gate;
        return gate;
      }

      blocTest<YourRatesBloc, YourRatesState>(
        'a search that is already running is dropped when a newer query '
        'arrives',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          final gate = holdReads();
          final firstLoading = bloc.stream.first;
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await firstLoading;
          bloc.add(
            const YourRatesRecentsQueried('bull', CostItemType.equipment),
          );
          gate.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Bulldozer'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a search that is already running is dropped when the box is cleared',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          final gate = holdReads();
          final firstLoading = bloc.stream.first;
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await firstLoading;
          bloc.add(const YourRatesRecentsQueried('', CostItemType.equipment));
          gate.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesLoaded>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a recents read that is still running cannot replace a typed search',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          final gate = holdReads();
          final firstLoading = bloc.stream.first;
          bloc.add(const YourRatesRefreshRecents(CostItemType.equipment));
          await firstLoading;
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          gate.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Excavator'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a typed search that is still running is dropped when the recents are '
        'asked for again',
        setUp: seedRates,
        build: zeroDebounceBloc,
        act: (bloc) async {
          final gate = holdReads();
          final firstLoading = bloc.stream.first;
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await firstLoading;
          bloc.add(const YourRatesRefreshRecents(CostItemType.equipment));
          gate.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesLoaded>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a typed query after a failed read emits Retrying, not Loading',
        setUp: seedRates,
        build: zeroDebounceBloc,
        seed: () => const YourRatesError(
          EstimationFailure(errorType: EstimationErrorType.unexpectedError),
        ),
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesRetrying>(), isA<YourRatesSearchResults>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'an immediate typed query does not wait out the debounce',
        setUp: seedRates,
        build: longDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried(
              'exc',
              CostItemType.equipment,
              immediate: true,
            ),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesSearchResults>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a query of only spaces does not wait out the debounce',
        setUp: seedRates,
        build: longDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried('   ', CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesLoaded>()],
      );
    });

    group('YourRatesSearched', () {
      // These tests build their own bloc (bypassing the shared Modular
      // instance from setUp) with queryDebounce: Duration.zero, so they don't
      // need to wait out the real 300ms debounce — a real-time wait is
      // flaky under CI load and this codebase's convention forbids it. Each
      // act() then awaits bloc.stream.firstWhere(...) for the terminal
      // state, the same pattern ProjectSearchBloc's tests use to gate on a
      // handler's completion instead of a wall-clock wait; this is a second,
      // independent stream subscription, so it doesn't affect the list of
      // states blocTest's own `expect` collects.
      // The Modular-registered YourRatesBloc always uses the production
      // debounce; these tests need the zero-debounce constructor parameter,
      // which DI can't override per-test.
      // ignore: no_direct_instantiation, reason: needs queryDebounce: Duration.zero, which Modular's registration can't supply per-test
      YourRatesBloc zeroDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: Duration.zero,
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then SearchResults matching the query',
        setUp: () {
          database.seedRows([
            row(id: 'r1', itemName: 'Excavator'),
            row(id: 'r2', itemName: 'Bulldozer'),
          ]);
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Excavator'],
          ),
        ],
      );

      const failedRead = YourRatesError(
        EstimationFailure(errorType: EstimationErrorType.unexpectedError),
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a search after a failed read emits Retrying, not Loading, then the '
        'SearchResults',
        setUp: () {
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: zeroDebounceBloc,
        seed: () => failedRead,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesRetrying>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Excavator'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a search that fails again after a failed read emits Retrying then '
        'Error',
        setUp: () {
          database.getAllError = StateError('database locked');
        },
        build: zeroDebounceBloc,
        seed: () => failedRead,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesError);
        },
        expect: () => [isA<YourRatesRetrying>(), isA<YourRatesError>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a search that starts while a retry runs emits no Loading, only the '
        'SearchResults',
        setUp: () {
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: zeroDebounceBloc,
        seed: () => const YourRatesRetrying(),
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesSearchResults>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a typed recents query that starts while a retry runs emits no '
        'Loading, only the SearchResults',
        setUp: () {
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: zeroDebounceBloc,
        seed: () => const YourRatesRetrying(),
        act: (bloc) async {
          bloc.add(
            const YourRatesRecentsQueried('exc', CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesSearchResults>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a refresh of the recents that starts while a retry runs emits no '
        'Loading, only the Loaded',
        build: () => bloc,
        seed: () => const YourRatesRetrying(),
        act: (bloc) async {
          bloc.add(const YourRatesRefreshRecents(CostItemType.equipment));
          await bloc.stream.firstWhere((s) => s is YourRatesLoaded);
        },
        expect: () => [isA<YourRatesLoaded>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'a search after a read that worked emits Loading, not Retrying',
        setUp: () {
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: zeroDebounceBloc,
        seed: () => const YourRatesLoaded([]),
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesSearchResults>()],
      );

      // ignore: no_direct_instantiation, reason: needs a debounce far longer than the test, which Modular's registration can't supply per-test
      YourRatesBloc longDebounceBloc() => YourRatesBloc(
        repository: Modular.get<YourRatesRepository>(),
        companyResolver: Modular.get<CurrentCompanyResolver>(),
        clock: Modular.get<Clock>(),
        queryDebounce: const Duration(days: 1),
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'an immediate search skips the debounce and emits Retrying at once',
        setUp: () {
          database.seedRows([row(id: 'r1', itemName: 'Excavator')]);
        },
        build: longDebounceBloc,
        seed: () => failedRead,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched(
              'exc',
              category: CostItemType.equipment,
              immediate: true,
            ),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [isA<YourRatesRetrying>(), isA<YourRatesSearchResults>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'an empty query lists every saved rate at once, without the debounce',
        setUp: () {
          database.seedRows([
            for (var i = 0; i < 6; i++)
              row(id: 'r$i', savedAt: '2026-01-0${i + 1}T00:00:00.000Z'),
          ]);
        },
        build: longDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.length,
            'results',
            6,
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Error on failure',
        setUp: () {
          database.getAllError = StateError('database locked');
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(const YourRatesSearched('exc'));
          await bloc.stream.firstWhere((s) => s is YourRatesError);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesError>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'debounces rapid successive searches into a single result for the '
        'latest query',
        setUp: () {
          database.seedRows([
            row(id: 'r1', itemName: 'Excavator'),
            row(id: 'r2', itemName: 'Bulldozer'),
          ]);
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc
            ..add(const YourRatesSearched('exc'))
            ..add(const YourRatesSearched('bull'));
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.itemName).toList(),
            'results',
            ['Bulldozer'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'never returns another company\'s rows, even though both share the '
        'same item name',
        setUp: () {
          database.seedRows([
            row(id: 'mine', itemName: 'Excavator'),
            {
              ...row(id: 'theirs', itemName: 'Excavator'),
              'company_id': 'company-2',
            },
          ]);
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(
            const YourRatesSearched('exc', category: CostItemType.equipment),
          );
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results.map((e) => e.id).toList(),
            'results',
            ['mine'],
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then SearchResults with no results when the caller '
        'has no company yet, without querying the repository',
        setUp: () {
          fakeSupabaseWrapper.setRpcResponse(
            DatabaseConstants.getMyCompanyIdRpcFunction,
            null,
          );
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(const YourRatesSearched('exc'));
          await bloc.stream.firstWhere((s) => s is YourRatesSearchResults);
        },
        expect: () => [
          isA<YourRatesLoading>(),
          isA<YourRatesSearchResults>().having(
            (s) => s.results,
            'results',
            isEmpty,
          ),
        ],
        verify: (_) {
          expect(database.getAllCalls, isEmpty);
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits Loading then Error when the company id itself fails to '
        'resolve',
        setUp: () {
          fakeSupabaseWrapper.shouldThrowOnRpc = true;
        },
        build: zeroDebounceBloc,
        act: (bloc) async {
          bloc.add(const YourRatesSearched('exc'));
          await bloc.stream.firstWhere((s) => s is YourRatesError);
        },
        expect: () => [isA<YourRatesLoading>(), isA<YourRatesError>()],
      );
    });

    group('YourRatesSaveRequested', () {
      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveSucceeded when there is no collision',
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveSucceeded>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits a SaveSucceeded for each of two saves in a row',
        build: () => bloc,
        act: (bloc) async {
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);

          bloc.add(YourRatesSaveRequested(entry(entryLabel: 'Supplier A')));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveSucceeded>(),
          isA<YourRatesSaving>(),
          isA<YourRatesSaveSucceeded>(),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'stays Saving while the phone holds the write, then ends in '
        'SaveSucceeded',
        build: () => bloc,
        act: (bloc) async {
          final gate = database.insertGate = Completer();
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaving);
          gate.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
        },
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveSucceeded>()],
      );

      test('ends in SaveSucceeded, not a timeout, when the first sync of Your '
          'rates is still running at the tap', () async {
        await (Modular.get<YourRatesDataSource>() as LocalYourRatesDataSource)
            .dispose();
        fakeAsync((async) {
          final gate = database.firstSyncGate = Completer();
          addTearDown(() {
            if (!gate.isCompleted) gate.complete();
          });
          // ignore: no_direct_instantiation, reason: must be built inside fakeAsync so its event loop runs on the fake clock, which Modular's registration can't do
          final savingBloc = YourRatesBloc(
            repository: Modular.get<YourRatesRepository>(),
            companyResolver: Modular.get<CurrentCompanyResolver>(),
            clock: Modular.get<Clock>(),
          );
          final states = <YourRatesState>[];
          savingBloc.stream.listen(states.add);

          savingBloc.add(YourRatesSaveRequested(entry()));
          async.elapse(yourRatesSaveFirstSyncWait);
          final observed = List<YourRatesState>.of(states);
          final insertedCount = database.insertedRows.length;
          gate.complete();
          async.flushMicrotasks();
          savingBloc.close();
          async.flushMicrotasks();

          expect(observed, [
            isA<YourRatesSaving>(),
            isA<YourRatesSaveSucceeded>(),
          ]);
          expect(insertedCount, 1);
        });
      });

      blocTest<YourRatesBloc, YourRatesState>(
        'ends in SaveFailed with a timeout, and saves nothing, when the '
        'company look-up does not answer within the save limit',
        // ignore: no_direct_instantiation, reason: needs saveTimeLimit: Duration.zero, which Modular's registration can't supply per-test
        build: () => YourRatesBloc(
          repository: Modular.get<YourRatesRepository>(),
          companyResolver: Modular.get<CurrentCompanyResolver>(),
          clock: Modular.get<Clock>(),
          saveTimeLimit: Duration.zero,
        ),
        act: (bloc) async {
          final lookUp = fakeSupabaseWrapper.completer = Completer();
          fakeSupabaseWrapper.shouldDelayOperations = true;
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveFailed);
          lookUp.complete();
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveFailed>().having(
            (s) => (s.failure as EstimationFailure).errorType,
            'errorType',
            EstimationErrorType.timeoutError,
          ),
        ],
        verify: (_) {
          expect(database.insertedRows, isEmpty);
        },
      );

      const oneHour = Duration(hours: 1);
      late FakeClockImpl saveClock;
      late Completer<void> heldWrite;

      blocTest<YourRatesBloc, YourRatesState>(
        'ends in SaveFailed with a timeout when the company look-up used up '
        'the save limit and the phone is still holding the write',
        setUp: () {
          saveClock = FakeClockImpl();
          heldWrite = database.insertGate = Completer();
        },
        // ignore: no_direct_instantiation, reason: needs the FakeClockImpl the test moves forward, which Modular's registration can't supply per-test
        build: () => YourRatesBloc(
          repository: Modular.get<YourRatesRepository>(),
          companyResolver: Modular.get<CurrentCompanyResolver>(),
          clock: saveClock,
          saveTimeLimit: oneHour,
        ),
        act: (bloc) async {
          final lookUp = fakeSupabaseWrapper.completer = Completer();
          fakeSupabaseWrapper.shouldDelayOperations = true;
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaving);
          saveClock.advance(oneHour);
          lookUp.complete();
          await bloc.stream.firstWhere((s) => s is YourRatesSaveFailed);
          heldWrite.complete();
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveFailed>().having(
            (s) => (s.failure as EstimationFailure).errorType,
            'errorType',
            EstimationErrorType.timeoutError,
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveCollision carrying the submitted entry when the grouping '
        'already has a labeled row',
        setUp: () {
          database.seedRows([
            row(
              id: 'existing',
              itemName: 'Excavator',
              entryLabel: 'Supplier A',
            ),
          ]);
        },
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveCollision>().having(
            (s) => s.entry.itemName,
            'entry.itemName',
            'Excavator',
          ),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveLabelTaken carrying the submitted entry when the label is '
        'already used, and writes nothing',
        setUp: () {
          database.seedRows([
            row(
              id: 'existing',
              itemName: 'Excavator',
              entryLabel: 'Supplier A',
            ),
          ]);
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(YourRatesSaveRequested(entry(entryLabel: 'supplier  a'))),
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveLabelTaken>()
              .having(
                (s) => s.entry.entryLabel,
                'entry.entryLabel',
                'supplier  a',
              )
              .having((s) => s.takenBy!.id, 'takenBy.id', 'existing')
              .having((s) => s.takenBy!.rate.amount, 'takenBy.rate', 250.0),
        ],
        verify: (_) {
          expect(database.insertedRows, isEmpty);
          expect(database.updatedRowIds, isEmpty);
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveLabelTaken without a taken row when looking it up fails',
        setUp: () {
          database.seedRows([
            row(
              id: 'existing',
              itemName: 'Excavator',
              entryLabel: 'Supplier A',
            ),
          ]);
          database.failYourRatesReadNumber(3);
        },
        build: () => bloc,
        act: (bloc) =>
            bloc.add(YourRatesSaveRequested(entry(entryLabel: 'Supplier A'))),
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveLabelTaken>().having(
            (s) => s.takenBy,
            'takenBy',
            isNull,
          ),
        ],
        verify: (_) {
          expect(database.insertedRows, isEmpty);
          expect(database.updatedRowIds, isEmpty);
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveSucceeded when a labeled retry follows a collision',
        setUp: () {
          database.seedRows([
            row(
              id: 'existing',
              itemName: 'Excavator',
              entryLabel: 'Supplier A',
            ),
          ]);
        },
        build: () => bloc,
        act: (bloc) async {
          bloc.add(YourRatesSaveRequested(entry()));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveCollision);

          bloc.add(YourRatesSaveRequested(entry(entryLabel: 'Supplier B')));
          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
        },
        expect: () => [
          isA<YourRatesSaving>(),
          isA<YourRatesSaveCollision>(),
          isA<YourRatesSaving>(),
          isA<YourRatesSaveSucceeded>(),
        ],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveFailed for a non-collision failure',
        setUp: () {
          database.executeError = StateError('disk full');
        },
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveFailed>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'saves under the resolved company id, ignoring whatever companyId '
        'the submitted entry carried',
        build: () => bloc,
        act: (bloc) =>
            bloc.add(YourRatesSaveRequested(entry().copyWith(companyId: ''))),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveSucceeded>()],
        verify: (_) {
          expect(
            database.insertedRows.single[DatabaseConstants.companyIdColumn],
            'company-1',
          );
        },
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveNoCompany when the caller has no company to save under',
        setUp: () {
          fakeSupabaseWrapper.setRpcResponse(
            DatabaseConstants.getMyCompanyIdRpcFunction,
            null,
          );
        },
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveNoCompany>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'emits SaveFailed when the company id itself fails to resolve',
        setUp: () {
          fakeSupabaseWrapper.shouldThrowOnRpc = true;
        },
        build: () => bloc,
        act: (bloc) => bloc.add(YourRatesSaveRequested(entry())),
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveFailed>()],
      );

      blocTest<YourRatesBloc, YourRatesState>(
        'drops a second save fired while the first is still in flight, so a '
        'fast double-tap can only ever produce one save outcome',
        build: () => bloc,
        act: (bloc) async {
          database.getAllGate = Completer();

          bloc.add(YourRatesSaveRequested(entry()));
          bloc.add(YourRatesSaveRequested(entry()));

          database.getAllGate!.complete();

          await bloc.stream.firstWhere((s) => s is YourRatesSaveSucceeded);
        },
        expect: () => [isA<YourRatesSaving>(), isA<YourRatesSaveSucceeded>()],
        verify: (_) {
          expect(database.insertedRows, hasLength(1));
        },
      );
    });
  });
}
