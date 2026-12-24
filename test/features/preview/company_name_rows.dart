import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/libraries/company/domain/types/company_error_type.dart';
import 'package:construculator/libraries/errors/failures.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';
import 'package:construculator/libraries/estimation/domain/entities/markup_configuration_entity.dart';

/// The read of the estimates a name can go on.
const estimatesSql =
    'SELECT id, estimate_name, prepared_for_name, company_name, updated_at '
    'FROM cost_estimates WHERE creator_user_id = ? OR id = ?';

/// The read of the company.
const companySql = 'SELECT id FROM companies LIMIT 1';

/// The write of the account's name.
const updateCompanySql =
    'UPDATE companies SET letterhead_name = ? WHERE id = ?';

/// The write of an estimate's name.
const updateEstimateSql =
    'UPDATE cost_estimates SET company_name = ? WHERE id = ?';

/// What a failed read or write returns.
const storageFailure = CompanyFailure(
  errorType: CompanyErrorType.unexpectedDatabaseError,
);

/// One estimate row on the phone.
Map<String, dynamic> row(String id, {String? companyName, int day = 1}) => {
  'id': id,
  'estimate_name': 'Estimate $id',
  'prepared_for_name': null,
  'company_name': companyName,
  'updated_at': '2026-12-0$day 10:00:00.000Z',
};

/// A send, so its estimate is not a draft.
SentEstimateSnapshot sentSnapshot() => SentEstimateSnapshot(
  referenceNumber: 1042,
  sentAt: DateTime.utc(2026, 12, 1),
  content: const PreviewContent(
    estimateName: 'Sent',
    lines: [],
    markupConfiguration: MarkupConfiguration(
      overallType: MarkupType.overall,
      overallValue: MarkupValue(type: MarkupValueType.percentage, value: 0),
    ),
    showMarkup: false,
    detailLevel: EstimateDetailLevel.summary,
  ),
);
