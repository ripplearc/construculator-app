import 'package:construculator/libraries/either/either.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';
import 'package:construculator/libraries/estimation/domain/estimate_markup_provider.dart';

/// Reports no markup for every estimate, so the estimate bar shows the cost as
/// its Total until the cost lines can be read by the markup maths.
// TODO: [CA-1611] [Cost Estimation] Replace with the provider that turns the cost items into markup lines https://ripplearc.youtrack.cloud/issue/CA-1611
class ZeroEstimateMarkupProvider implements EstimateMarkupProvider {
  /// Creates the provider.
  const ZeroEstimateMarkupProvider();

  @override
  Future<Either<Failure, int>> getMarkupCents({
    required String estimateId,
    required MarkupConfiguration configuration,
  }) async => const Right(0);
}
