import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/usecases/save_detail_level_usecase.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';
import 'package:construculator/libraries/estimation/testing/fake_cost_estimation_repository.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/start_test_session.dart';

void main() {
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late FakeCostEstimationRepository fakeEstimates;
  late LastDetailLevelRepository lastDetailLevel;
  late SaveDetailLevelUseCase useCase;

  final unlocked = CostEstimate.defaultEstimate();
  final locked = CostEstimate.defaultEstimate(
    lockStatus: const LockStatus.locked('user-id'),
  );

  setUp(() {
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    fakeEstimates = FakeCostEstimationRepository()
      ..saveResult = Right(unlocked);
    Modular.init(PreviewModule(FakeAppBootstrapFactory.create()));
    startTestSession();
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    Modular.replaceInstance<CostEstimationRepository>(fakeEstimates);
    lastDetailLevel = Modular.get<LastDetailLevelRepository>();
    useCase = Modular.get<SaveDetailLevelUseCase>();
  });

  tearDown(() {
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  test('saves the level on the estimate and on the phone', () async {
    final result = await useCase.execute(
      estimate: unlocked,
      level: EstimateDetailLevel.quantities,
    );

    expect(result.isRight(), isTrue);
    expect(fakeEstimates.savedDetailLevels, [EstimateDetailLevel.quantities]);
    expect(fakeEstimates.savedDetailLevelEstimationIds, [unlocked.id]);
    expect(
      (await lastDetailLevel.getLastDetailLevel()).getRightOrNull(),
      EstimateDetailLevel.quantities,
    );
  });

  test('keeps a locked estimate unchanged and remembers the level', () async {
    final result = await useCase.execute(
      estimate: locked,
      level: EstimateDetailLevel.detailed,
    );

    expect(result.isRight(), isTrue);
    expect(fakeEstimates.savedDetailLevels, isEmpty);
    expect(
      (await lastDetailLevel.getLastDetailLevel()).getRightOrNull(),
      EstimateDetailLevel.detailed,
    );
  });

  test(
    'returns the failure of the estimate save, and still remembers',
    () async {
      final failure = ServerFailure();
      fakeEstimates.saveResult = Left(failure);

      final result = await useCase.execute(
        estimate: unlocked,
        level: EstimateDetailLevel.detailed,
      );

      expect(result.getLeftOrNull(), failure);
      expect(
        (await lastDetailLevel.getLastDetailLevel()).getRightOrNull(),
        EstimateDetailLevel.detailed,
      );
    },
  );

  test(
    'returns the failure of the phone save when the estimate saved',
    () async {
      fakeDeviceSpace.shouldThrowOnWrite = true;

      final result = await useCase.execute(
        estimate: unlocked,
        level: EstimateDetailLevel.detailed,
      );

      expect(result.getLeftOrNull(), isA<UnexpectedFailure>());
      expect(fakeEstimates.savedDetailLevels, [EstimateDetailLevel.detailed]);
    },
  );

  test('prefers the estimate failure when both saves fail', () async {
    final failure = ServerFailure();
    fakeEstimates.saveResult = Left(failure);
    fakeDeviceSpace.shouldThrowOnWrite = true;

    final result = await useCase.execute(
      estimate: unlocked,
      level: EstimateDetailLevel.detailed,
    );

    expect(result.getLeftOrNull(), failure);
  });
}
