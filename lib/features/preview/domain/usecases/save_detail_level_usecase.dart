import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';

/// Saves a tap on the level switch: on the estimate and as the level last used
/// on this phone.
///
/// A locked estimate keeps its level, so the tap is only remembered on the
/// phone and the page still shows the level.
class SaveDetailLevelUseCase {
  final CostEstimationRepository _estimates;
  final LastDetailLevelRepository _lastDetailLevel;

  /// Creates the use case.
  const SaveDetailLevelUseCase(this._estimates, this._lastDetailLevel);

  /// Saves [level] for [estimate].
  ///
  /// The phone's save is always tried, the estimate's save is skipped for a
  /// locked estimate. Returns the failure of the estimate's save when it
  /// fails, else the failure of the phone's save, else `Right`.
  Future<Either<Failure, void>> execute({
    required CostEstimate estimate,
    required EstimateDetailLevel level,
  }) async {
    final remembered = await _lastDetailLevel.saveLastDetailLevel(level);
    if (estimate.lockStatus.isLocked) return remembered;
    final saved = await _estimates.updateDetailLevel(
      estimationId: estimate.id,
      detailLevel: level,
      projectId: estimate.projectId,
    );
    return saved.fold<Either<Failure, void>>(Left.new, (_) => remembered);
  }
}
