import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/mappers/quantity_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';

/// Builds the [PreviewDocument] for a detail level.
///
/// The reference line and "Price good until" come from the last send, not from the
/// estimate as it is now, because they describe the copy the client has.
class PreviewDocumentMapper {
  final SummaryPriceListMapper _summaryPriceList;
  final QuantityListMapper _quantityList;

  /// Creates a mapper.
  const PreviewDocumentMapper(this._summaryPriceList, this._quantityList);

  /// Builds the document of [content] priced by [charge].
  ///
  /// [sent] is the last send, or null for a draft.
  PreviewDocument map({
    required PreviewContent content,
    required MarkupCharge charge,
    required SentEstimateSnapshot? sent,
  }) {
    final level = content.detailLevel;
    final isQuantities = level == EstimateDetailLevel.quantities;
    return PreviewDocument(
      companyName: content.companyName,
      estimateName: content.estimateName,
      preparedForName: content.preparedForName,
      reference: sent == null
          ? null
          : PreviewReference(
              number: sent.referenceNumber,
              sentAt: sent.sentAt,
              kind: isQuantities
                  ? PreviewReferenceKind.scope
                  : PreviewReferenceKind.estimate,
            ),
      showsValidUntil: !isQuantities,
      validUntil: sent?.validUntil,
      scopeOfWork: content.scopeOfWork,
      showsTerms: !isQuantities,
      terms: content.terms,
      // TODO: [CA-1577] Build the price list of the Detailed level. https://ripplearc.youtrack.cloud/issue/CA-1577
      priceList: level == EstimateDetailLevel.summary
          ? _summaryPriceList.map(
              charge: charge,
              configuration: content.markupConfiguration,
              showMarkup: content.showMarkup,
            )
          : null,
      quantityList: level == EstimateDetailLevel.quantities
          ? _quantityList.map(content.quantityLines)
          : null,
    );
  }
}
