import 'package:construculator/libraries/estimation/domain/entities/cost_estimate_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/lock_status_entity.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// An unlocked estimate named Bedroom 2 with a 10 % overall markup.
CostEstimate fakeEstimate({String id = 'estimate-1'}) {
  final at = DateTime(2026, 11, 1);
  return CostEstimate(
    id: id,
    projectId: 'project-1',
    estimateName: 'Bedroom 2',
    creatorUserId: 'user-1',
    markupConfiguration: MarkupConfiguration(
      overallType: MarkupType.overall,
      overallValue: const MarkupValue(
        type: MarkupValueType.percentage,
        value: 10,
      ),
    ),
    lockStatus: const UnlockedStatus(),
    createdAt: at,
    updatedAt: at,
  );
}
