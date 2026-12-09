// coverage:ignore-file
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';

/// The detail level this phone used last, which an estimate with no saved
/// level opens at.
///
/// The level belongs to the phone, not to the account, so a sign-out keeps it.
abstract class LastDetailLevelRepository {
  /// Reads the level used last on this phone.
  ///
  /// Returns [EstimateDetailLevel.summary] when the phone has none yet, which
  /// is how the first estimate ever opens, or a [Failure] when the phone's
  /// storage cannot be read.
  Future<Either<Failure, EstimateDetailLevel>> getLastDetailLevel();

  /// Remembers [level] as the one used last on this phone.
  ///
  /// Returns a [Failure] when the phone's storage refuses the write.
  Future<Either<Failure, void>> saveLastDetailLevel(EstimateDetailLevel level);
}
