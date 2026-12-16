import 'package:construculator/app/shell/reopen_estimate_cubit/reopen_estimate_cubit.dart';
import 'package:construculator/app/shell/shell_module.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/libraries/auth/data/models/auth_credential.dart';
import 'package:construculator/libraries/auth/interfaces/auth_repository.dart';
import 'package:construculator/libraries/auth/testing/fake_auth_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/storage/interfaces/storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_storage_service.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../features/estimations/helpers/cost_line_test_items.dart';
import '../../../utils/fake_app_bootstrap_factory.dart';
import '../../../utils/fake_estimates.dart';

void main() {
  group('ReopenEstimateCubit', () {
    late FakeCostEstimationRepository estimations;
    late UnfinishedCostLineRepository unfinishedLines;
    late ReopenEstimateCubit cubit;

    setUp(() {
      final clock = FakeClockImpl(DateTime(2026, 11, 10));
      estimations = FakeCostEstimationRepository();
      Modular.init(ShellModule(FakeAppBootstrapFactory.create()));
      addTearDown(Modular.destroy);
      Modular.replaceInstance<StorageService>(FakeStorageService());
      Modular.replaceInstance<AuthRepository>(
        FakeAuthRepository(clock: clock)..setCurrentCredentials(
          UserCredential(
            id: 'account-1',
            email: 'a@example.com',
            metadata: const {},
            createdAt: DateTime(2026),
          ),
        ),
      );
      Modular.replaceInstance<Clock>(clock);
      Modular.replaceInstance<CostEstimationRepository>(estimations);
      // A fresh store, so a line one test saves is not read by the next.
      Modular.dispose<UnfinishedCostLineRepository>();
      unfinishedLines = Modular.get<UnfinishedCostLineRepository>();
      cubit = Modular.get<ReopenEstimateCubit>();
    });

    test('names no estimate before it looks', () {
      expect(cubit.state, isNull);
    });

    test('names the estimate that holds the unfinished line', () async {
      await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
      estimations.getEstimationResult = Right(fakeEstimate(id: 'e1'));

      await cubit.look();

      expect(cubit.state, 'e1');
    });

    test('names no estimate when there is no unfinished line', () async {
      await cubit.look();

      expect(cubit.state, isNull);
    });

    test('names no estimate when that estimate is gone', () async {
      await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
      estimations.getEstimationResult = Left(
        EstimationFailure(errorType: EstimationErrorType.notFoundError),
      );

      await cubit.look();

      expect(cubit.state, isNull);
    });

    test('looks only once, so Home does not open the estimate again', () async {
      await cubit.look();
      await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
      estimations.getEstimationResult = Right(fakeEstimate(id: 'e1'));

      await cubit.look();

      expect(cubit.state, isNull);
      expect(estimations.lastGetEstimationId, isNull);
    });

    test('is the same for every mount of the shell', () {
      expect(Modular.get<ReopenEstimateCubit>(), same(cubit));
    });
  });
}
