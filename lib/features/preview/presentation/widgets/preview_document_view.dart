import 'package:construculator/features/preview/domain/entities/preview_document_entity.dart';
import 'package:construculator/features/preview/presentation/widgets/document_letterhead.dart';
import 'package:construculator/features/preview/presentation/widgets/document_price_list.dart';
import 'package:construculator/features/preview/presentation/widgets/document_text_block.dart';
import 'package:construculator/libraries/extensions/build_context_extensions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ripplearc_coreui/ripplearc_coreui.dart';

/// The scrolling document: the letterhead, the client band, the scope of work,
/// the price list, the terms and the mark of the app.
///
/// It opens at the top and scrolls freely, with no fade at either edge.
// TODO: [CA-1504] Keep the document window at least 300 px tall while the Markup sheet is expanded. https://ripplearc.youtrack.cloud/issue/CA-1504
// TODO: [CA-1504] Leave extra room at the bottom while the Markup sheet shows its blue note. https://ripplearc.youtrack.cloud/issue/CA-1504
class PreviewDocumentView extends StatelessWidget {
  /// Key of the scrolling document.
  static const documentKey = Key('preview_document');

  /// Key of the document sheet, which holds the white page and its border.
  static const sheetKey = Key('preview_document_sheet');

  /// Key of the scope of work block.
  static const scopeKey = Key('preview_scope_block');

  /// Key of the terms block.
  static const termsKey = Key('preview_terms_block');

  /// Key of the mark at the end of the document.
  static const markKey = Key('preview_made_with_mark');

  /// The document to show.
  final PreviewDocument document;

  /// Creates the view.
  const PreviewDocumentView({
    super.key,
    required this.document,
    this.onEditCompanyName,
    this.onEditPreparedFor,
    this.scrollController,
    this.companyLineFocus,
    this.bottomRoom = 0,
  });

  /// Scrolls the document.
  final ScrollController? scrollController;

  /// See [DocumentLetterhead.companyLineFocus].
  final FocusNode? companyLineFocus;

  /// Extra room after the end of the document, so it can scroll above what lies
  /// over it.
  final double bottomRoom;

  /// Opens the company name sheet. See [DocumentLetterhead.onEditCompanyName].
  final AsyncCallback? onEditCompanyName;

  /// Opens the Prepared for sheet. See [DocumentLetterhead.onEditPreparedFor].
  final AsyncCallback? onEditPreparedFor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.colorTheme;
    final priceList = document.priceList;
    return SingleChildScrollView(
      key: documentKey,
      controller: scrollController,
      padding: const EdgeInsets.all(
        CoreSpacing.space3,
      ).copyWith(bottom: CoreSpacing.space3 + bottomRoom),
      child: DecoratedBox(
        key: sheetKey,
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: Border.all(color: colors.lineLight)),
        child: ColoredBox(
          color: colors.pageBackground,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DocumentLetterhead(
                document: document,
                onEditCompanyName: onEditCompanyName,
                onEditPreparedFor: onEditPreparedFor,
                companyLineFocus: companyLineFocus,
              ),
              DocumentTextBlock(
                key: scopeKey,
                heading: l10n.previewScopeHeading,
                placeholder: l10n.previewScopePlaceholder,
                text: document.scopeOfWork,
              ),
              if (priceList != null) DocumentPriceList(priceList: priceList),
              if (document.showsTerms)
                DocumentTextBlock(
                  key: termsKey,
                  heading: l10n.previewTermsHeading,
                  placeholder: l10n.previewTermsPlaceholder,
                  text: document.terms,
                  shaded: true,
                  smallBody: true,
                ),
              Padding(
                padding: const EdgeInsets.all(CoreSpacing.space4),
                child: Text(
                  l10n.previewMadeWithMark,
                  key: markKey,
                  textAlign: TextAlign.center,
                  style: context.textTheme.bodySmallRegular.copyWith(
                    color: colors.textGrayMid,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
