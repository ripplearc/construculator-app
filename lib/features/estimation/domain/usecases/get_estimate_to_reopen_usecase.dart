import 'package:construculator/features/estimation/domain/repositories/unfinished_cost_line_repository.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/estimation_error_type.dart';
import 'package:construculator/libraries/estimation/domain/repositories/cost_estimation_repository.dart';

/// Finds the estimate the app shows when it opens again: the one that holds
/// the line the phone closed the app on before it was added or saved.
///
/// When that estimate is gone, or the user can no longer open it, the
/// unfinished line is removed with no message, since it can never be finished.
/// Any other failure, such as no signal, keeps the line for later.
class GetEstimateToReopenUseCase {
  final UnfinishedCostLineRepository _unfinishedLines;
  final CostEstimationRepository _estimations;

  GetEstimateToReopenUseCase({
    required this._unfinishedLines,
    required this._estimations,
  });

  /// The id of the estimate to show, or null when there is none to show.
  ///
  /// It is not only a read: when the estimate is gone or the user can no
  /// longer open it, it also removes the unfinished line.
  Future<String?> call() async {
    final line = await _unfinishedLines.read();
    if (line == null) return null;
    final estimate = await _estimations.getEstimation(line.estimateId);
    final failure = estimate.fold((failure) => failure, (_) => null);
    if (failure == null) return line.estimateId;
    if (_cannotBeOpened(failure)) await _unfinishedLines.remove();
    return null;
  }

  bool _cannotBeOpened(Failure failure) =>
      failure is EstimationFailure &&
      (failure.errorType == EstimationErrorType.notFoundError ||
          failure.errorType == EstimationErrorType.permissionDenied);
}
