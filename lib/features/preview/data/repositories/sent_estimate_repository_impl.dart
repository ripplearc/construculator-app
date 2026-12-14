import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the sent copy of an estimate.
///
/// Nothing in the app sends an estimate yet, so no estimate has a sent copy
/// and every one is a draft.
// TODO: [CA-1612] Read the copy of the last send that Send keeps on the phone. https://ripplearc.youtrack.cloud/issue/CA-1612
class SentEstimateRepositoryImpl implements SentEstimateRepository {
  /// Creates the repository.
  const SentEstimateRepositoryImpl();

  @override
  Future<Either<Failure, SentEstimateSnapshot?>> getLastSentSnapshot(
    String estimateId,
  ) async => const Right(null);
}
