import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/repositories/sent_estimate_repository.dart';
import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// A [SentEstimateRepository] for tests, which holds one snapshot per estimate.
class FakeSentEstimateRepository implements SentEstimateRepository {
  final Map<String, SentEstimateSnapshot> _snapshots = {};

  /// The failure every read returns, or null to read normally.
  Failure? failure;

  /// Makes [snapshot] the last send of [estimateId].
  void setSnapshot(String estimateId, SentEstimateSnapshot snapshot) =>
      _snapshots[estimateId] = snapshot;

  /// Forgets every snapshot and the failure.
  void reset() {
    _snapshots.clear();
    failure = null;
  }

  @override
  Future<Either<Failure, SentEstimateSnapshot?>> getLastSentSnapshot(
    String estimateId,
  ) async {
    final failure = this.failure;
    return failure != null ? Left(failure) : Right(_snapshots[estimateId]);
  }
}
