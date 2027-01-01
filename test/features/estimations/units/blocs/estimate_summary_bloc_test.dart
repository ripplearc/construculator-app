import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
import 'package:construculator/features/estimation/presentation/bloc/estimate_summary_bloc/estimate_summary_bloc.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/testing/testing.dart';
import 'package:construculator/libraries/powersync/interfaces/powersync_database_wrapper.dart';
import 'package:construculator/libraries/supabase/data/supabase_types.dart';
import 'package:construculator/libraries/supabase/database_constants.dart';
import 'package:construculator/libraries/supabase/interfaces/supabase_wrapper.dart';
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../libraries/estimation/helpers/estimation_test_data_map_factory.dart';
import '../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../utils/fake_cost_items_database.dart';
import '../../helpers/cost_item_test_data_map_factory.dart';

/// A phone that holds cost items and, when a test sets it, the estimate row.
///
/// With no estimate row, the summary falls back to the server for the estimate.
/// [setEstimateRow] changes the row the way a sync does, and every open watch
/// of the row sends it again.
class _PhoneWithEstimate extends FakeCostItemsDatabase {
  final _estimateChanges = StreamController<void>.broadcast(sync: true);
  Map<String, dynamic>? _estimateRow;

  void setEstimateRow(Map<String, dynamic>? row) {
    _estimateRow = row == null
        ? null
        : {...row, 'is_locked': 0, 'show_markup': 0};
    _estimateChanges.add(null);
  }

  @override
  Stream<List<Map<String, dynamic>>> watch(
    String sql, {
    List<Object?> parameters = const [],
    Duration throttle = kDefaultWatchThrottle,
  }) {
    if (!sql.contains('FROM ${DatabaseConstants.costEstimatesTable}')) {
      return super.watch(sql, parameters: parameters, throttle: throttle);
    }
    List<Map<String, dynamic>> current() => [
      if (_estimateRow != null) {..._estimateRow!},
    ];
    return Stream.multi((listener) {
      listener.add(current());
      final subscription = _estimateChanges.stream.listen(
        (_) => listener.add(current()),
      );
      listener.onCancel = subscription.cancel;
    });
  }

  @override
  void reset() {
    super.reset();
    _estimateRow = null;
  }
}

void main() {
  group('EstimateSummaryBloc', () {
    late FakeSupabaseWrapper fakeSupabaseWrapper;
    late _PhoneWithEstimate phone;
    late FakeEstimateMarkupProvider markupProvider;

    const estimateId = 'estimate-1';

    setUpAll(() {
      final bootstrap = FakeAppBootstrapFactory.create(
        supabaseWrapper: FakeSupabaseWrapper(clock: FakeClockImpl()),
      );
      Modular.init(EstimationModule(bootstrap));
      // ignore: no_direct_instantiation, reason: fake database of this test, which no module makes
      phone = _PhoneWithEstimate();
      Modular.replaceInstance<PowerSyncDatabaseWrapper>(phone);
      markupProvider = FakeEstimateMarkupProvider();
      Modular.replaceInstance<EstimateMarkupProvider>(markupProvider);
      fakeSupabaseWrapper =
          Modular.get<SupabaseWrapper>() as FakeSupabaseWrapper;
    });

    tearDownAll(() {
      Modular.destroy();
    });

    setUp(() {
      fakeSupabaseWrapper.reset();
      phone.reset();
      markupProvider
        ..markupCentsFor = ((_, _) => 0)
        ..failure = null;
    });

    void seedEstimate() {
      fakeSupabaseWrapper.addTableData(DatabaseConstants.costEstimatesTable, [
        EstimationTestDataMapFactory.createFakeEstimationData(
          id: estimateId,
          estimateName: 'Bedroom 2',
          totalCost: 1,
        ),
      ]);
      fakeSupabaseWrapper.addTableData(DatabaseConstants.costItemsTable, [
        {'id': 'line-1', 'estimate_id': estimateId, 'item_total_cost': 2000},
        {'id': 'line-2', 'estimate_id': estimateId, 'item_total_cost': 993.62},
        {
          'id': 'line-3',
          'estimate_id': 'other-estimate',
          'item_total_cost': 500,
        },
      ]);
    }

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits loading then loaded with the estimate name and total',
      setUp: seedEstimate,
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>()
            .having((s) => s.estimate.id, 'id', estimateId)
            .having((s) => s.estimate.estimateName, 'name', 'Bedroom 2')
            .having((s) => s.estimate.totalCost, 'total', 2993.62),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'sums the items of the estimate instead of the estimate\'s stored total',
      setUp: seedEstimate,
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      verify: (bloc) {
        final state = bloc.state as EstimateSummaryLoaded;
        expect(state.estimate.totalCost, 2993.62);
      },
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'carries the cost, the markup and the total of the estimate',
      setUp: () {
        seedEstimate();
        markupProvider.markupCentsFor = (_, _) => 44900;
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      verify: (bloc) {
        final charge = (bloc.state as EstimateSummaryLoaded).charge;
        expect(charge.costCents, 299362);
        expect(charge.markupCents, 44900);
        expect(charge.totalCents, 344262);
      },
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'carries no markup when the provider reports none',
      setUp: seedEstimate,
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      verify: (bloc) {
        final charge = (bloc.state as EstimateSummaryLoaded).charge;
        expect(charge.hasMarkup, isFalse);
        expect(charge.totalCents, 299362);
      },
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'asks for the markup of this estimate with its saved markup',
      setUp: () {
        fakeSupabaseWrapper.addTableData(DatabaseConstants.costEstimatesTable, [
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
            overallMarkupValue: 15,
          ),
        ]);
        markupProvider.markupCentsFor = (id, configuration) => id == estimateId
            ? (configuration.overallValue.value * 100).round()
            : -1;
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      verify: (bloc) {
        expect((bloc.state as EstimateSummaryLoaded).charge.markupCents, 1500);
      },
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'asks for the markup again when the saved markup changes',
      setUp: () {
        seedEstimate();
        markupProvider.markupCentsFor = (_, configuration) =>
            (configuration.overallValue.value * 100).round();
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
            overallMarkupValue: 15,
          ),
        );
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) async {
        bloc.add(const EstimateSummaryRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is EstimateSummaryLoaded);
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
            overallMarkupValue: 20,
          ),
        );
      },
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>().having(
          (s) => s.charge.markupCents,
          'markup',
          1500,
        ),
        isA<EstimateSummaryLoaded>().having(
          (s) => s.charge.markupCents,
          'markup',
          2000,
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits the failure when the markup cannot be worked out',
      setUp: () {
        seedEstimate();
        markupProvider.failure = EstimationFailure(
          errorType: EstimationErrorType.unexpectedError,
        );
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.unexpectedError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'is zero for an estimate with no items',
      setUp: () {
        fakeSupabaseWrapper.addTableData(DatabaseConstants.costEstimatesTable, [
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
          ),
        ]);
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      verify: (bloc) {
        expect((bloc.state as EstimateSummaryLoaded).estimate.totalCost, 0);
      },
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits the connection failure, not a total of the phone lines, when the '
      'estimate is read but the lines cannot be read from the server',
      setUp: () {
        seedEstimate();
        phone.seedRow({
          ...CostItemTestDataMapFactory.createMaterialItemData(
            id: 'phone-line',
            estimateId: estimateId,
            itemTotalCost: 156.0,
          ),
          'calculation': '{}',
        });
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        fakeSupabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.socket;
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.connectionError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits a failure when the items cannot be summed',
      setUp: () {
        seedEstimate();
        fakeSupabaseWrapper.shouldThrowOnSelectMatch = true;
        fakeSupabaseWrapper.selectMatchExceptionType =
            SupabaseExceptionType.postgrest;
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.unexpectedError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits a not-found failure when the estimate does not exist',
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.notFoundError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits a connection failure when the lookup cannot reach the server',
      setUp: () {
        fakeSupabaseWrapper.shouldThrowOnSelect = true;
        fakeSupabaseWrapper.selectExceptionType = SupabaseExceptionType.socket;
        fakeSupabaseWrapper.selectErrorMessage = 'Connection failed';
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.connectionError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'loads again after a failure',
      setUp: seedEstimate,
      build: () => Modular.get<EstimateSummaryBloc>(),
      seed: () => EstimateSummaryFailure(UnexpectedFailure()),
      act: (bloc) => bloc.add(const EstimateSummaryRequested(estimateId)),
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>(),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits only the newest request when two different estimates are requested',
      setUp: () {
        fakeSupabaseWrapper.addTableData(DatabaseConstants.costEstimatesTable, [
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: 'estimate-1',
            estimateName: 'Bedroom 2',
            totalCost: 1,
          ),
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: 'estimate-2',
            estimateName: 'Kitchen',
            totalCost: 1,
          ),
        ]);
      },
      build: () {
        fakeSupabaseWrapper.shouldDelayOperations = true;
        fakeSupabaseWrapper.completer = Completer();
        return Modular.get<EstimateSummaryBloc>();
      },
      act: (bloc) async {
        bloc.add(const EstimateSummaryRequested('estimate-1'));
        bloc.add(const EstimateSummaryRequested('estimate-2'));
        await bloc.stream.firstWhere((s) => s is EstimateSummaryLoading);
        fakeSupabaseWrapper.completer!.complete();
      },
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>().having(
          (s) => s.estimate.estimateName,
          'name',
          'Kitchen',
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits the new name when sync renames the estimate, with the same total',
      setUp: () {
        seedEstimate();
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
          ),
        );
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) async {
        bloc.add(const EstimateSummaryRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is EstimateSummaryLoaded);
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Master bedroom',
            totalCost: 1,
          ),
        );
      },
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>().having(
          (s) => s.estimate.estimateName,
          'name',
          'Bedroom 2',
        ),
        isA<EstimateSummaryLoaded>()
            .having((s) => s.estimate.estimateName, 'name', 'Master bedroom')
            .having((s) => s.estimate.totalCost, 'total', 2993.62),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'emits a not-found failure when the estimate is deleted on another phone',
      setUp: () {
        seedEstimate();
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
          ),
        );
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) async {
        bloc.add(const EstimateSummaryRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is EstimateSummaryLoaded);
        phone.setEstimateRow(null);
      },
      expect: () => [
        isA<EstimateSummaryLoading>(),
        isA<EstimateSummaryLoaded>(),
        isA<EstimateSummaryFailure>().having(
          (s) => s.failure,
          'failure',
          EstimationFailure(errorType: EstimationErrorType.notFoundError),
        ),
      ],
    );

    blocTest<EstimateSummaryBloc, EstimateSummaryState>(
      'reads the item total once, not again for each change to the estimate',
      setUp: () {
        seedEstimate();
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Bedroom 2',
            totalCost: 1,
          ),
        );
      },
      build: () => Modular.get<EstimateSummaryBloc>(),
      act: (bloc) async {
        bloc.add(const EstimateSummaryRequested(estimateId));
        await bloc.stream.firstWhere((s) => s is EstimateSummaryLoaded);
        expect(fakeSupabaseWrapper.getMethodCalls(), isNotEmpty);
        fakeSupabaseWrapper.clearMethodCalls();
        phone.setEstimateRow(
          EstimationTestDataMapFactory.createFakeEstimationData(
            id: estimateId,
            estimateName: 'Master bedroom',
            totalCost: 1,
          ),
        );
        await bloc.stream.firstWhere(
          (s) =>
              s is EstimateSummaryLoaded &&
              s.estimate.estimateName == 'Master bedroom',
        );
      },
      verify: (_) {
        expect(fakeSupabaseWrapper.getMethodCalls(), isEmpty);
      },
    );
  });
}
