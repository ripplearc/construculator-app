// coverage:ignore-file
import 'package:construculator/libraries/either/interfaces/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// Works out what the saved markup of an estimate adds to its cost.
///
/// Consumers in any feature depend only on this contract. The implementation
/// is meant to read the cost lines of the estimate and apply the markup maths,
/// so the estimate bar, the Markup sheet and the Preview page can agree on one
/// number. Until CA-1611 binds that implementation, `ZeroEstimateMarkupProvider`
/// reports no markup.
abstract class EstimateMarkupProvider {
  /// The markup, in whole cents, that [configuration] adds to the cost lines
  /// of [estimateId] as they are now.
  ///
  /// Returns `Right(0)` when the markup adds nothing. A failure comes back as a
  /// `Left`, never as a thrown error. A caller asks again when the saved markup
  /// changes, and the caller shows its failure state when this returns a `Left`.
  Future<Either<Failure, int>> getMarkupCents({
    required String estimateId,
    required MarkupConfiguration configuration,
  });
}
