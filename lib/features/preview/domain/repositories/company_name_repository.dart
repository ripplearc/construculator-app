// coverage:ignore-file
import 'package:construculator/features/preview/domain/entities/named_estimate_entity.dart';
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';

/// The company name on the account and on the user's estimates, as the phone
/// keeps them. Reads and writes need no signal. A failure is a
/// [CompanyFailure].
abstract class CompanyNameRepository {
  /// Reads the estimate [estimateId] and every estimate the signed-in user
  /// created, most recently changed first.
  Future<Either<Failure, List<NamedEstimate>>> getEstimates(String estimateId);

  /// Writes [estimateNames], by estimate id, and the account's name when
  /// [writeAccountName] is true. A null name removes it. Everything is written
  /// or nothing is.
  Future<Either<Failure, void>> saveNames({
    required Map<String, String?> estimateNames,
    required bool writeAccountName,
    String? accountName,
  });
}
