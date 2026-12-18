import 'package:construculator/features/preview/domain/repositories/last_detail_level_repository.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';

/// Picks the detail level the Preview page opens at.
///
/// The level saved on the estimate wins. An estimate with none opens at the
/// level last used on this phone, which is Summary on a phone that has none.
/// A phone that cannot read its own setting opens at Summary too, and the
/// repository has already logged the failure.
class GetOpeningDetailLevelUseCase {
  final LastDetailLevelRepository _lastDetailLevel;

  /// Creates the use case.
  const GetOpeningDetailLevelUseCase(this._lastDetailLevel);

  /// Returns the level to open at, given the one saved on the estimate.
  Future<EstimateDetailLevel> execute(EstimateDetailLevel? savedLevel) async {
    if (savedLevel != null) return savedLevel;
    final lastLevel = await _lastDetailLevel.getLastDetailLevel();
    return lastLevel.fold((_) => EstimateDetailLevel.summary, (level) => level);
  }
}
