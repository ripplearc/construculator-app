import 'package:construculator/app/app_bootstrap.dart';
import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/domain/usecases/get_opening_detail_level_usecase.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/start_test_session.dart';

void main() {
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late LastDetailLevelRepository lastDetailLevel;
  late GetOpeningDetailLevelUseCase useCase;

  setUp(() {
    final AppBootstrap appBootstrap = FakeAppBootstrapFactory.create();
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    Modular.init(PreviewModule(appBootstrap));
    startTestSession();
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    lastDetailLevel = Modular.get<LastDetailLevelRepository>();
    useCase = Modular.get<GetOpeningDetailLevelUseCase>();
  });

  tearDown(() {
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  test('opens at the level saved on the estimate', () async {
    await lastDetailLevel.saveLastDetailLevel(EstimateDetailLevel.quantities);

    final level = await useCase.execute(EstimateDetailLevel.detailed);

    expect(level, EstimateDetailLevel.detailed);
  });

  test('opens at the level last used on this phone with none saved', () async {
    await lastDetailLevel.saveLastDetailLevel(EstimateDetailLevel.quantities);

    final level = await useCase.execute(null);

    expect(level, EstimateDetailLevel.quantities);
  });

  test('opens at Summary on a phone with no level used yet', () async {
    final level = await useCase.execute(null);

    expect(level, EstimateDetailLevel.summary);
  });

  test('opens at Summary when the phone cannot read its level', () async {
    await lastDetailLevel.saveLastDetailLevel(EstimateDetailLevel.detailed);
    fakeDeviceSpace.shouldThrowOnRead = true;

    final level = await useCase.execute(null);

    expect(level, EstimateDetailLevel.summary);
  });

  test('does not read the phone when the estimate has a level', () async {
    fakeDeviceSpace.shouldThrowOnRead = true;

    final level = await useCase.execute(EstimateDetailLevel.quantities);

    expect(level, EstimateDetailLevel.quantities);
  });
}
