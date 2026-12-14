// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// Reads the copy of an estimate that was last sent, which the phone keeps.
abstract class SentEstimateRepository {
  /// Reads the snapshot of the last send of [estimateId].
  ///
  /// Returns `Right(null)` when the estimate was never sent, or a [Failure]
  /// when the phone cannot read its copy.
  Future<Either<Failure, SentEstimateSnapshot?>> getLastSentSnapshot(
    String estimateId,
  );
}
