import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/logging/app_logger.dart';
import 'package:construculator/libraries/storage/interfaces/device_space_storage_service.dart';
import 'package:construculator/libraries/storage/models/device_setting.dart';

/// Keeps the last detail level in the device space of the storage library.
///
/// The level is stored under its name, so renaming a level loses the value
/// saved on phones. A stored name that no level has, or a value that is not
/// text, reads as Summary. A storage failure is logged and returned.
class LastDetailLevelRepositoryImpl implements LastDetailLevelRepository {
  static final _logger = AppLogger().tag('LastDetailLevelRepositoryImpl');

  static const EstimateDetailLevel _firstEstimateLevel =
      EstimateDetailLevel.summary;

  final DeviceSpaceStorageService _deviceSpace;

  /// Creates a repository over the phone's [deviceSpace].
  LastDetailLevelRepositoryImpl(this._deviceSpace);

  @override
  Future<Either<Failure, EstimateDetailLevel>> getLastDetailLevel() async {
    try {
      final name = await _deviceSpace.getSetting<String>(
        DeviceSetting.lastEstimateDetailLevel,
      );
      return Right(
        EstimateDetailLevel.values.firstWhere(
          (level) => level.name == name,
          orElse: () => _firstEstimateLevel,
        ),
      );
    } catch (e, stack) {
      _logger.error('Failed to read the last detail level', e, stack);
      return Left(UnexpectedFailure());
    }
  }

  @override
  Future<Either<Failure, void>> saveLastDetailLevel(
    EstimateDetailLevel level,
  ) async {
    try {
      await _deviceSpace.saveSetting<String>(
        DeviceSetting.lastEstimateDetailLevel,
        level.name,
      );
      return const Right(null);
    } catch (e, stack) {
      _logger.error('Failed to save the last detail level', e, stack);
      return Left(UnexpectedFailure());
    }
  }
}
