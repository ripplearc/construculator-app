import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';

/// Reports no markup for every estimate, so the estimate bar shows the cost as
/// its Total until a provider applies the markup maths to the cost lines.
// TODO: [CA-1725] Replace with the provider that reads the markup from the cost lines
// https://ripplearc.youtrack.cloud/issue/CA-1725
class ZeroEstimateMarkupProvider implements EstimateMarkupProvider {
  /// Creates the provider.
  const ZeroEstimateMarkupProvider();

  @override
  Future<Either<Failure, int>> getMarkupCents({
    required String estimateId,
    required MarkupConfiguration configuration,
  }) async => const Right(0);
}
