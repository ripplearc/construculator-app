import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/features/preview/preview_module.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/data/models/cost_estimate_dto.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';
import 'package:construculator/libraries/storage/testing/fake_device_space_storage_service.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../utils/fake_app_bootstrap_factory.dart';
import '../../../../../utils/start_test_session.dart';

void main() {
  late FakeDeviceSpaceStorageService fakeDeviceSpace;
  late LastDetailLevelRepository repository;

  setUp(() {
    fakeDeviceSpace = FakeDeviceSpaceStorageService();
    Modular.init(PreviewModule(FakeAppBootstrapFactory.create()));
    startTestSession();
    Modular.replaceInstance<DeviceSpaceStorageService>(fakeDeviceSpace);
    repository = Modular.get<LastDetailLevelRepository>();
  });

  tearDown(() {
    Modular.destroy();
    fakeDeviceSpace.reset();
  });

  group('getLastDetailLevel', () {
    test('opens the first estimate ever on Summary', () async {
      final result = await repository.getLastDetailLevel();

      expect(result.getRightOrNull(), EstimateDetailLevel.summary);
    });

    test('returns the level saved last', () async {
      for (final level in EstimateDetailLevel.values) {
        await repository.saveLastDetailLevel(level);

        final result = await repository.getLastDetailLevel();

        expect(result.getRightOrNull(), level);
      }
    });

    test('reads a stored name no level has as Summary', () async {
      await fakeDeviceSpace.saveSetting<String>(
        DeviceSetting.lastEstimateDetailLevel,
        'everything',
      );

      final result = await repository.getLastDetailLevel();

      expect(result.getRightOrNull(), EstimateDetailLevel.summary);
    });

    test('reads a stored value that is not text as Summary', () async {
      await fakeDeviceSpace.saveSetting<int>(
        DeviceSetting.lastEstimateDetailLevel,
        2,
      );

      final result = await repository.getLastDetailLevel();

      expect(result.getRightOrNull(), EstimateDetailLevel.summary);
    });

    test('returns a failure when the phone storage cannot be read', () async {
      fakeDeviceSpace.shouldThrowOnRead = true;

      final result = await repository.getLastDetailLevel();

      expect(result.getLeftOrNull(), UnexpectedFailure());
    });
  });

  group('saveLastDetailLevel', () {
    test('stores the level under its name', () async {
      await repository.saveLastDetailLevel(EstimateDetailLevel.quantities);

      expect(
        fakeDeviceSpace.valueOf(DeviceSetting.lastEstimateDetailLevel),
        'quantities',
      );
    });

    test(
      'stores each level under its name, which is the spelling the estimate uses',
      () async {
        final stored = <String?>[];
        for (final level in EstimateDetailLevel.values) {
          await repository.saveLastDetailLevel(level);
          stored.add(
            fakeDeviceSpace.valueOf(DeviceSetting.lastEstimateDetailLevel)
                as String?,
          );
        }

        expect(stored, [
          for (final level in EstimateDetailLevel.values)
            CostEstimateDto.detailLevelName(level),
        ]);
        expect(stored, ['detailed', 'summary', 'quantities']);
      },
    );

    test('replaces the level saved before', () async {
      await repository.saveLastDetailLevel(EstimateDetailLevel.detailed);
      await repository.saveLastDetailLevel(EstimateDetailLevel.summary);

      expect(
        fakeDeviceSpace.valueOf(DeviceSetting.lastEstimateDetailLevel),
        'summary',
      );
    });

    test('returns a failure when the phone refuses the write', () async {
      fakeDeviceSpace.shouldThrowOnWrite = true;

      final result = await repository.saveLastDetailLevel(
        EstimateDetailLevel.detailed,
      );

      expect(result.getLeftOrNull(), UnexpectedFailure());
      expect(
        fakeDeviceSpace.valueOf(DeviceSetting.lastEstimateDetailLevel),
        isNull,
      );
    });
  });
}
