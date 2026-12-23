import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/features/preview/domain/repositories/company_name_repository.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Lists the draft estimates a company name also goes on.
class GetOtherDraftEstimatesUseCase {
  final CompanyNameRepository _names;
  final SentEstimateRepository _sentEstimates;

  /// Creates the use case.
  GetOtherDraftEstimatesUseCase({
    required this._names,
    required this._sentEstimates,
  });

  /// The user's draft estimates other than [estimateId], most recently changed
  /// first. A draft is an estimate that was never sent.
  Future<Either<Failure, List<NamedEstimate>>> call(String estimateId) async {
    final read = await _names.getEstimates(estimateId);
    final failure = read.getLeftOrNull();
    if (failure != null) return Left(failure);

    final drafts = <NamedEstimate>[];
    for (final estimate in read.getRightOrNull() ?? const <NamedEstimate>[]) {
      if (estimate.id == estimateId) continue;
      final sent = await _sentEstimates.getLastSentSnapshot(estimate.id);
      final sentFailure = sent.getLeftOrNull();
      if (sentFailure != null) return Left(sentFailure);
      if (sent.getRightOrNull() == null) drafts.add(estimate);
    }
    return Right(drafts);
  }
}
