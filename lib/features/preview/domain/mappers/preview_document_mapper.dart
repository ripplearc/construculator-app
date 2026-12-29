import 'package:construculator/features/preview/domain/entities/markup_charge_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_content_entity.dart';
import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/domain/entities/sent_estimate_snapshot_entity.dart';
import 'package:construculator/features/preview/domain/mappers/detailed_price_list_mapper.dart';
import 'package:construculator/features/preview/domain/mappers/summary_price_list_mapper.dart';
import 'package:construculator/libraries/estimation/domain/entities/enums.dart';

/// Builds the [PreviewDocument] for a detail level.
///
/// The reference line and "Price good until" come from the last send, not from the
/// estimate as it is now, because they describe the copy the client has.
class PreviewDocumentMapper {
  final SummaryPriceListMapper _summaryPriceList;
  final DetailedPriceListMapper _detailedPriceList;

  /// Creates a mapper.
  const PreviewDocumentMapper(this._summaryPriceList, this._detailedPriceList);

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
      // TODO: [CA-1578] Build the quantity list of the Quantities level. https://ripplearc.youtrack.cloud/issue/CA-1578
      priceList: switch (level) {
        EstimateDetailLevel.summary => _summaryPriceList.map(
          charge: charge,
          configuration: content.markupConfiguration,
          showMarkup: content.showMarkup,
        ),
        EstimateDetailLevel.detailed => _detailedPriceList.map(
          charge: charge,
          lines: content.lines,
          configuration: content.markupConfiguration,
          showMarkup: content.showMarkup,
        ),
        EstimateDetailLevel.quantities => null,
      },
    );
  }
}
