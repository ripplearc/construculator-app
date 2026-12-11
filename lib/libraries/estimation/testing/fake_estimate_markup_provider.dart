import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';

/// A test double for [EstimateMarkupProvider] that returns the markup a test
/// sets, without reading any cost line.
class FakeEstimateMarkupProvider implements EstimateMarkupProvider {
  /// The markup, in whole cents, for [configuration] of [estimateId].
  ///
  /// Defaults to no markup. A test replaces it to make a markup depend on the
  /// saved configuration.
  int Function(String estimateId, MarkupConfiguration configuration)
  markupCentsFor = (_, _) => 0;

  /// When set, every call returns this failure instead of a markup.
  Failure? failure;

  @override
  Future<Either<Failure, int>> getMarkupCents({
    required String estimateId,
    required MarkupConfiguration configuration,
  }) async {
    final failure = this.failure;
    if (failure != null) return Left(failure);
    return Right(markupCentsFor(estimateId, configuration));
  }
}
