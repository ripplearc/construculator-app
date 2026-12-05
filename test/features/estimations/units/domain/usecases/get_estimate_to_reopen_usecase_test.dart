import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/features/estimation/domain/usecases/get_estimate_to_reopen_usecase.dart';
import 'package:construculator/features/estimation/estimation_module.dart';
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
import 'package:construculator/libraries/supabase/testing/fake_supabase_wrapper.dart';
import 'package:construculator/libraries/time/interfaces/clock.dart';
import 'package:construculator/libraries/time/testing/fake_clock_impl.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/fake_estimates.dart';
import '../../../helpers/cost_line_test_items.dart';

class _ImportsEstimationModule extends Module {
  final AppBootstrap appBootstrap;

  _ImportsEstimationModule(this.appBootstrap);

  @override
  List<Module> get imports => [EstimationModule(appBootstrap)];
}

void main() {
  group('GetEstimateToReopenUseCase', () {
    late FakeCostEstimationRepository estimations;
    late UnfinishedCostLineRepository unfinishedLines;
    late GetEstimateToReopenUseCase getEstimateToReopen;

    void estimateFails(EstimationErrorType errorType) =>
        estimations.getEstimationResult = Left(
          EstimationFailure(errorType: errorType),
        );

    setUp(() {
      final clock = FakeClockImpl(DateTime(2026, 11, 10));
      estimations = FakeCostEstimationRepository();
      Modular.init(
        _ImportsEstimationModule(
          FakeAppBootstrapFactory.create(
            supabaseWrapper: FakeSupabaseWrapper(clock: clock),
          ),
        ),
      );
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
      unfinishedLines = Modular.get<UnfinishedCostLineRepository>();
      getEstimateToReopen = Modular.get<GetEstimateToReopenUseCase>();
    });

    test('names no estimate when no line is kept', () async {
      expect(await getEstimateToReopen(), isNull);
      expect(estimations.lastGetEstimationId, isNull);
    });

    test('names the estimate that holds the kept line', () async {
      await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
      estimations.getEstimationResult = Right(fakeEstimate(id: 'e1'));

      expect(await getEstimateToReopen(), 'e1');
      expect(estimations.lastGetEstimationId, 'e1');
      expect(await unfinishedLines.read(), unfinishedLine(estimateId: 'e1'));
    });

    for (final errorType in [
      EstimationErrorType.notFoundError,
      EstimationErrorType.permissionDenied,
    ]) {
      test('drops the line and names no estimate when the estimate fails '
          'with ${errorType.name}', () async {
        await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
        estimateFails(errorType);

        expect(await getEstimateToReopen(), isNull);
        expect(await unfinishedLines.read(), isNull);
      });
    }

    for (final errorType in [
      EstimationErrorType.connectionError,
      EstimationErrorType.timeoutError,
      EstimationErrorType.unexpectedError,
    ]) {
      test('keeps the line but names no estimate when the estimate fails '
          'with ${errorType.name}', () async {
        await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
        estimateFails(errorType);

        expect(await getEstimateToReopen(), isNull);
        expect(await unfinishedLines.read(), unfinishedLine(estimateId: 'e1'));
      });
    }

    test('keeps the line when a failure is not about the estimate', () async {
      await unfinishedLines.save(unfinishedLine(estimateId: 'e1'));
      estimations.getEstimationResult = Left(UnexpectedFailure());

      expect(await getEstimateToReopen(), isNull);
      expect(await unfinishedLines.read(), unfinishedLine(estimateId: 'e1'));
    });
  });
}
